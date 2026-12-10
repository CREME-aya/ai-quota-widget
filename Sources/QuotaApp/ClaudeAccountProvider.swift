import Foundation
import QuotaCore

enum ClaudeAccountProvider {
    private static let authentication = ClaudeAuthentication(load: {
        try await Task.detached(priority: .utility) { try ClaudeCredentialStore.load() }.value
    }, renew: { try await ClaudeCLIRenewal.renew() })

    private static let client = ClaudeUsageClient(authentication: authentication) { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw QuotaError.invalidResponse }
        return (data, response)
    }

    static func fetch() async throws -> [QuotaWindow] { try await client.fetch() }
}
