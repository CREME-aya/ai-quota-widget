import Foundation
import QuotaCore

enum ClaudeCredentialStore {
    static func load() throws -> ClaudeCredential {
        do {
            let data = try ProcessRunner.run(executable: "/usr/bin/security",
                arguments: ["find-generic-password", "-s", "Claude Code-credentials", "-w"], timeout: 10).stdout
            return try ClaudeCredential(data: data)
        } catch {
            // macOSではKeychainを優先する。期限の長さで別ログインを選ばない。
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/.credentials.json")
            guard FileManager.default.fileExists(atPath: file.path) else { throw error }
            return try ClaudeCredential(data: Data(contentsOf: file))
        }
    }
}
