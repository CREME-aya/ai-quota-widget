import Foundation
import QuotaCore

enum ClaudeCLIRenewal {
    static func renew() async throws {
        try await Task.detached(priority: .utility) {
            guard let executable = CLIPaths.find("claude") else {
                throw QuotaError.message("Claude Code CLIが見つかりません。自動認証更新にはCLIが必要です")
            }
            let previous = try ClaudeCredentialStore.load()
            // refresh tokenのローテーションと保存はCLI自身のロックで行う。
            // /usageは組み込み表示のみ。質問や信頼確認への入力は送らない。
            try PTYRenewalRunner.run(executable: executable, arguments: [
                "--safe-mode", "--setting-sources", "", "--settings", "{\"disableAllHooks\":true}",
                "--strict-mcp-config", "--tools", "", "/usage"
            ]) {
                let current = try ClaudeCredentialStore.load()
                return current.accessToken != previous.accessToken && !current.needsRenewal(at: Date())
            }
        }.value
    }
}
