import Foundation

public struct ClaudeUsageClient: Sendable {
    private let authentication: ClaudeAuthentication
    private let request: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    public init(authentication: ClaudeAuthentication,
                request: @escaping @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) {
        self.authentication = authentication; self.request = request
    }

    public func fetch() async throws -> [QuotaWindow] {
        let token = try await authentication.token()
        let first = try await usage(token: token)
        guard first.1.statusCode == 401 else { return try parse(first) }
        let renewed = try await authentication.token(rejecting: token)
        let second = try await usage(token: renewed)
        if second.1.statusCode == 401 { await authentication.reject(renewed) }
        return try parse(second)
    }

    private func usage(token: String) async throws -> (Data, HTTPURLResponse) {
        var query = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 15)
        query.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        query.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        return try await request(query)
    }

    private func parse(_ response: (Data, HTTPURLResponse)) throws -> [QuotaWindow] {
        guard response.1.statusCode == 200 else {
            throw QuotaError.message(response.1.statusCode == 401
                ? "Claudeの認証を更新しても取得できません。Claude Codeでログインし直してください"
                : "Claude使用量APIから取得できませんでした（HTTP \(response.1.statusCode)）。ステータスライン連携も使用できます")
        }
        guard response.0.count < 262_144 else { throw QuotaError.invalidResponse }
        return try QuotaParser.claudeAccount(response.0)
    }
}
