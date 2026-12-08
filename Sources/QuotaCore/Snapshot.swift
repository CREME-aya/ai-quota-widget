import Foundation

public struct ProviderSnapshot: Codable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var windows: [QuotaWindow]
    public var updatedAt: Date?
    public var message: String?

    public init(id: String, name: String, subtitle: String, windows: [QuotaWindow] = [], updatedAt: Date? = nil, message: String? = nil) {
        self.id = id; self.name = name; self.subtitle = subtitle
        self.windows = windows; self.updatedAt = updatedAt; self.message = message
    }

    public var primary: QuotaWindow? { windows.min { $0.remainingPercent < $1.remainingPercent } }
    public var isStale: Bool { updatedAt.map { Date().timeIntervalSince($0) > 900 } ?? false }
}

public struct QuotaSnapshot: Codable, Sendable {
    public var providers: [ProviderSnapshot]
    public var generatedAt: Date
    public init(providers: [ProviderSnapshot] = QuotaSnapshot.emptyProviders, generatedAt: Date = Date()) {
        self.providers = providers; self.generatedAt = generatedAt
    }
    public static var emptyProviders: [ProviderSnapshot] { [
        .init(id: "agy", name: "Gemini", subtitle: "Antigravity / agy", message: "取得待ち"),
        .init(id: "codex", name: "Codex", subtitle: "ChatGPT", message: "取得待ち"),
        .init(id: "claude", name: "Claude Code", subtitle: "Claude", message: "設定からClaude Codeを連携してください")
    ] }
}

public struct APIProject: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var projectID: String
    public var model: String
    public var name: String
    public var tier: String
    public init(projectID: String, model: String, name: String, tier: String = "free") {
        self.id = "\(projectID):\(model)"; self.projectID = projectID; self.model = model
        self.name = name; self.tier = tier
    }
    public static func isValidProjectID(_ text: String) -> Bool {
        text.range(of: #"^[a-z][a-z0-9-]{4,61}[a-z0-9]$"#, options: .regularExpression) != nil
    }
    public static func isValidModel(_ text: String) -> Bool {
        text.range(of: #"^gemini-[a-zA-Z0-9._-]{1,100}$"#, options: .regularExpression) != nil
    }
}

public enum LocalEndpoint {
    public static let port: UInt16 = 19487
    public static let baseURL = URL(string: "http://127.0.0.1:19487")!
}
