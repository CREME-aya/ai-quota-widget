import Foundation
import QuotaCore

enum ClaudeBridge {
    static func receive() async -> Int32 {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard input.count <= 2_097_152 else { return 1 }
        var windows: [QuotaWindow] = []
        do {
            let root = try QuotaParser.object(input)
            if let limits = root["rate_limits"] as? [String: Any] {
                // 会話内容・トークン・ファイルパスをローカルサーバーへ渡さない。
                let sanitized = limits.filter { ["five_hour", "seven_day"].contains($0.key) }.mapValues { value -> [String: Any] in
                    let bucket = value as? [String: Any] ?? [:]
                    return bucket.filter { ["used_percentage", "resets_at"].contains($0.key) }
                }
                let body = try JSONSerialization.data(withJSONObject: ["rate_limits": sanitized])
                windows = try QuotaParser.claude(body)
                if !windows.isEmpty {
                    var request = URLRequest(url: LocalEndpoint.baseURL.appendingPathComponent("claude"), timeoutInterval: 1)
                    request.httpMethod = "POST"; request.httpBody = body
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("claude-status", forHTTPHeaderField: "X-AIQuota-Client")
                    do {
                        let (_, response) = try await URLSession.shared.data(for: request)
                        if (response as? HTTPURLResponse)?.statusCode != 200 {
                            FileHandle.standardError.write(Data("AI残量: 受信できませんでした\n".utf8))
                        }
                    } catch {
                        FileHandle.standardError.write(Data("AI残量: アプリを起動するとウィジェットへ同期します\n".utf8))
                    }
                }
            }
        } catch { FileHandle.standardError.write(Data("AI残量: 入力を解析できませんでした\n".utf8)) }
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--forward"), args.indices.contains(index + 1) {
            do {
                let result = try ProcessRunner.run(executable: "/bin/sh", arguments: ["-c", args[index + 1]], input: input, timeout: 3)
                FileHandle.standardOutput.write(result.stdout)
                return result.status
            } catch { FileHandle.standardError.write(Data("既存ステータスラインの実行に失敗しました\n".utf8)); return 1 }
        }
        if !windows.isEmpty {
            print(windows.map { "\($0.label) 残り\(Int($0.remainingPercent.rounded()))%" }.joined(separator: " · "))
        }
        return 0
    }
}

enum ClaudeSetup {
    private static var settingsURL: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json") }
    private static var backupURL: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AIQuotaWidget/claude-statusline-backup.json") }

    static func install() throws -> String {
        let url = settingsURL
        var settings: [String: Any] = [:]
        if FileManager.default.fileExists(atPath: url.path) { settings = try QuotaParser.object(Data(contentsOf: url)) }
        var entry = settings["statusLine"] as? [String: Any] ?? [:]
        var original: Any = settings["statusLine"] ?? NSNull()
        var oldInstalled: String?
        if let current = entry["command"] as? String, current.contains("--claude-status") {
            guard FileManager.default.fileExists(atPath: backupURL.path) else {
                throw QuotaError.message("連携設定のバックアップがありません。既存設定を保護するため変更を中止しました")
            }
            let backup = try QuotaParser.object(Data(contentsOf: backupURL))
            guard [backup["installedCommand"] as? String, backup["pendingCommand"] as? String].compactMap({ $0 }).contains(current) else {
                throw QuotaError.message("連携後に設定が変更されています。既存設定を保護するため自動変更しません")
            }
            original = backup["previous"] ?? NSNull()
            oldInstalled = current
        }
        let previous = (original as? [String: Any])?["command"] as? String
        guard Bundle.main.bundleURL.pathExtension == "app" else { throw QuotaError.message("完成した.appから連携してください") }
        let executable = Bundle.main.executableURL!.path
        var command = quote(executable) + " --claude-status"
        if let previous, !previous.isEmpty { command += " --forward " + quote(previous) }
        // 設定変更の前後どちらで中断しても、元の設定と有効なcommandを識別できるようにする。
        var backup: [String: Any] = ["previous": original, "pendingCommand": command]
        if let oldInstalled { backup["installedCommand"] = oldInstalled }
        try saveBackup(backup)
        entry["type"] = "command"; entry["command"] = command
        settings["statusLine"] = entry
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        backup["installedCommand"] = command
        backup.removeValue(forKey: "pendingCommand")
        try saveBackup(backup)
        return "連携しました。Claude Codeを再起動し、次の応答後に残量が同期されます"
    }

    static func uninstall() throws -> String {
        guard FileManager.default.fileExists(atPath: backupURL.path) else { return "このアプリで設定した連携はありません" }
        let backup = try QuotaParser.object(Data(contentsOf: backupURL))
        var settings = try QuotaParser.object(Data(contentsOf: settingsURL))
        let current = settings["statusLine"] as? [String: Any]
        guard let command = current?["command"] as? String,
              [backup["installedCommand"] as? String, backup["pendingCommand"] as? String].compactMap({ $0 }).contains(command) else {
            throw QuotaError.message("連携後に設定が変更されています。既存設定を保護するため自動解除しません")
        }
        if backup["previous"] is NSNull { settings.removeValue(forKey: "statusLine") }
        else { settings["statusLine"] = backup["previous"] }
        try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys]).write(to: settingsURL, options: .atomic)
        return "元のステータスライン設定に戻しました"
    }
    private static func saveBackup(_ backup: [String: Any]) throws {
        try JSONSerialization.data(withJSONObject: backup, options: [.prettyPrinted, .sortedKeys]).write(to: backupURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)
    }
    private static func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
