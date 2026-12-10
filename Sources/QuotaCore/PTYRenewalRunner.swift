import Foundation
import Darwin

/// 対話CLIを起動するが、プロンプト入力・確認操作は送信しない。
public enum PTYRenewalRunner {
    public static func run(executable: String, arguments: [String], timeout: TimeInterval = 35,
                           isReady: () throws -> Bool) throws {
        var master: Int32 = -1, slave: Int32 = -1
        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&master, &slave, nil, nil, &size) == 0 else {
            throw QuotaError.message("Claude認証更新の端末を作成できませんでした")
        }
        defer { close(master); close(slave) }
        guard fcntl(master, F_SETFL, O_NONBLOCK) != -1 else { throw QuotaError.invalidResponse }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment
        // 別のAPIキー・推論サービスや親セッションへ接続せず、既存の標準ログインを更新する。
        for key in ["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_OAUTH_TOKEN", "CLAUDECODE",
                    "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CONFIG_DIR"] {
            environment.removeValue(forKey: key)
        }
        environment["TERM"] = "xterm-256color"
        environment["DISABLE_AUTOUPDATER"] = "1"
        let terminal = FileHandle(fileDescriptor: slave, closeOnDealloc: false)
        process.standardInput = terminal; process.standardOutput = terminal; process.standardError = terminal
        process.environment = environment
        try process.run()
        let pid = process.processIdentifier
        let ownsGroup = getpgid(pid) == pid
        defer {
            if process.isRunning {
                process.terminate()
                let deadline = ProcessInfo.processInfo.systemUptime + 0.5
                while process.isRunning && ProcessInfo.processInfo.systemUptime < deadline { Thread.sleep(forTimeInterval: 0.01) }
                if process.isRunning { kill(pid, SIGKILL) }
            }
            process.waitUntilExit()
            if ownsGroup { kill(-pid, SIGKILL) }
        }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var nextCheck = 0.0
        var readFailure: Error?
        func hasRenewed() -> Bool {
            do {
                let ready = try isReady()
                readFailure = nil
                return ready
            } catch {
                // CLIによる保存中の短い不在で、更新処理そのものを中断しない。
                readFailure = error
                return false
            }
        }
        var buffer = [UInt8](repeating: 0, count: 8192)
        while ProcessInfo.processInfo.systemUptime < deadline {
            // 画面にはアカウント情報が含まれるため、保存・解析せず捨てる。
            for _ in 0..<32 {
                if read(master, &buffer, buffer.count) <= 0 { break }
            }
            if ProcessInfo.processInfo.systemUptime >= nextCheck {
                if hasRenewed() { return }
                nextCheck = ProcessInfo.processInfo.systemUptime + 0.5
            }
            if !process.isRunning { break }
            Thread.sleep(forTimeInterval: 0.025)
        }
        if hasRenewed() { return }
        if readFailure != nil {
            throw QuotaError.message("Claudeの認証情報を再読込できませんでした。KeychainとClaude Codeのログインを確認してください")
        }
        throw QuotaError.message("Claudeの認証を自動更新できませんでした。Claude Codeを開いてログイン・信頼確認を完了してください")
    }
}
