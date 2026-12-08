import Foundation
import QuotaCore

enum ClaudeAccountProvider {
    static func fetch() async throws -> [QuotaWindow] {
        let token = try await Task.detached(priority: .utility) {
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/.credentials.json")
            if FileManager.default.fileExists(atPath: file.path) {
                do {
                    if let token = try accessToken(in: Data(contentsOf: file)) { return token }
                } catch {
                    // 別の保存先を確認する。両方読めない場合は下のエラーを呼び出し元へ返す。
                    let keychain = try ProcessRunner.run(executable: "/usr/bin/security", arguments: ["find-generic-password", "-s", "Claude Code-credentials", "-w"], timeout: 10).stdout
                    guard let token = try accessToken(in: keychain) else { throw QuotaError.message("Claudeの認証ファイルとKeychainに有効なログインがありません") }
                    return token
                }
            }
            let keychain = try ProcessRunner.run(executable: "/usr/bin/security", arguments: ["find-generic-password", "-s", "Claude Code-credentials", "-w"], timeout: 10).stdout
            guard let token = try accessToken(in: keychain) else { throw QuotaError.message("Claudeの認証期限が切れています。Claude Codeでログインし直してください") }
            return token
        }.value
        // Claudeクライアント用の非公開API。失敗時に推論や認証更新で代用しない。
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 15)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw QuotaError.invalidResponse }
        guard response.statusCode == 200 else {
            throw QuotaError.message(response.statusCode == 401
                ? "Claudeの認証期限が切れています。Claude Codeでログインし直してください"
                : "Claude使用量APIから取得できませんでした（HTTP \(response.statusCode)）。ステータスライン連携も使用できます")
        }
        guard data.count < 262144 else { throw QuotaError.invalidResponse }
        return try QuotaParser.claudeAccount(data)
    }
    private static func accessToken(in data: Data) throws -> String? {
        guard data.count < 262144 else { throw QuotaError.invalidResponse }
        let root = try QuotaParser.object(data)
        guard let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty, !token.contains("\n") else { return nil }
        if let expiry = QuotaParser.number(oauth["expiresAt"]), expiry / 1000 <= Date().timeIntervalSince1970 + 15 { return nil }
        return token
    }
}
