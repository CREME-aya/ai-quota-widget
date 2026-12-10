import Foundation

public struct ClaudeCredential: Sendable, Equatable {
    public let accessToken: String
    public let expiresAt: Date?
    public init(accessToken: String, expiresAt: Date?) {
        self.accessToken = accessToken; self.expiresAt = expiresAt
    }
    public init(data: Data) throws {
        guard data.count < 262_144,
              let oauth = try QuotaParser.object(data)["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty,
              !token.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw QuotaError.message("Claudeの認証情報を読み取れません。Claude Codeでログインを確認してください")
        }
        accessToken = token
        expiresAt = QuotaParser.number(oauth["expiresAt"]).map { Date(timeIntervalSince1970: $0 / 1000) }
    }
    public func needsRenewal(at now: Date) -> Bool {
        guard let expiresAt else { return true }
        return expiresAt.timeIntervalSince(now) <= 300
    }
}

public actor ClaudeAuthentication {
    private let load: @Sendable () async throws -> ClaudeCredential
    private let renew: @Sendable () async throws -> Void
    private let now: @Sendable () -> Date
    private var inFlight: Task<ClaudeCredential, Error>?
    private var failedToken: String?
    private var retryAt = Date.distantPast

    public init(load: @escaping @Sendable () async throws -> ClaudeCredential,
                renew: @escaping @Sendable () async throws -> Void,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.load = load; self.renew = renew; self.now = now
    }

    public func token(rejecting rejected: String? = nil) async throws -> String {
        // actorはawait中に再入可能なので、読込の前後で進行中Taskを確認する。
        if let inFlight { return try await inFlight.value.accessToken }
        let current = try await load()
        if let inFlight { return try await inFlight.value.accessToken }
        if failedToken == current.accessToken && now() < retryAt {
            throw QuotaError.message("Claudeの認証更新を待機中です。5分後に再試行します。続く場合はClaude Codeでログインし直してください")
        }
        guard current.needsRenewal(at: now()) || current.accessToken == rejected else { return current.accessToken }
        let task = Task { [load, renew, now] in
            // 読込後に別プロセスが更新済みなら、CLIを追加起動しない。
            let latest = try await load()
            if !latest.needsRenewal(at: now()), latest.accessToken != rejected { return latest }
            do { try await renew() }
            catch {
                // CLI起動との競合で他プロセスが先に更新した場合も成功とみなす。
                let external = try await load()
                guard external.accessToken != latest.accessToken,
                      external.accessToken != rejected, !external.needsRenewal(at: now()) else { throw error }
                return external
            }
            let renewed = try await load()
            guard !renewed.needsRenewal(at: now()), renewed.accessToken != rejected else {
                throw QuotaError.message("Claudeの認証を自動更新できませんでした。Claude Codeでログインし直してください")
            }
            return renewed
        }
        inFlight = task
        do {
            let credential = try await task.value
            inFlight = nil; failedToken = nil
            return credential.accessToken
        } catch {
            inFlight = nil; failedToken = current.accessToken; retryAt = now().addingTimeInterval(300)
            throw error
        }
    }

    public func reject(_ token: String) {
        failedToken = token; retryAt = now().addingTimeInterval(300)
    }
}
