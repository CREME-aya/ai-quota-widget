import Foundation

public struct QuotaWindow: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let remainingPercent: Double
    public let resetsAt: Date?
    public let used: Double?
    public let limit: Double?

    public init(id: String, label: String, remainingPercent: Double, resetsAt: Date? = nil, used: Double? = nil, limit: Double? = nil) {
        self.id = id
        self.label = label
        self.remainingPercent = remainingPercent
        self.resetsAt = resetsAt
        self.used = used
        self.limit = limit
    }
}

public enum QuotaParser {
    public static func claudeAccount(_ data: Data) throws -> [QuotaWindow] {
        let root = try object(data)
        return [("five_hour", "5時間"), ("seven_day", "週間")].compactMap { key, label in
            guard let bucket = root[key] as? [String: Any],
                  let used = number(bucket["utilization_precise"]) ?? number(bucket["utilization"]),
                  (0...100).contains(used) else { return nil }
            return QuotaWindow(id: "claude-\(key)", label: label, remainingPercent: 100 - used, resetsAt: date(bucket["resets_at"]))
        }
    }
    public static func agy(_ data: Data) throws -> [QuotaWindow] {
        let root = try object(data)
        let command = root["command"] as? [String: Any]
        let payload = command?["data"] as? [String: Any]
        let groups = payload?["groups"] as? [[String: Any]] ?? []
        return groups.filter { ($0["name"] as? String)?.lowercased().contains("gemini") == true }.flatMap { group in
            (group["buckets"] as? [[String: Any]] ?? []).compactMap { bucket in
                guard let fraction = number(bucket["remaining_fraction"]), (0...1).contains(fraction),
                      let id = bucket["id"] as? String else { return nil }
                let window = bucket["window"] as? String ?? ""
                return QuotaWindow(id: id, label: window == "5h" ? "5時間" : window == "weekly" ? "週間" : window,
                                   remainingPercent: fraction * 100, resetsAt: date(bucket["reset_time"]))
            }
        }
    }

    public static func codex(_ data: Data) throws -> [QuotaWindow] {
        let raw = try object(data)
        let root = raw["result"] as? [String: Any] ?? raw
        let buckets = root["rateLimitsByLimitId"] as? [String: [String: Any]]
        let quota = buckets?["codex"] ?? root["rateLimits"] as? [String: Any] ?? [:]
        return ["primary", "secondary"].compactMap { key in
            guard let bucket = quota[key] as? [String: Any],
                  let used = number(bucket["usedPercent"]), (0...100).contains(used) else { return nil }
            let minutes = number(bucket["windowDurationMins"])
            let label = minutes == 300 ? "5時間" : minutes == 10080 ? "週間" : minutes.map { "\(Int($0))分" } ?? "\(key == "primary" ? "短期" : "長期")枠"
            return QuotaWindow(id: "codex-\(key)", label: label, remainingPercent: 100 - used, resetsAt: date(bucket["resetsAt"]))
        }
    }

    public static func claude(_ data: Data) throws -> [QuotaWindow] {
        let root = try object(data)
        let limits = root["rate_limits"] as? [String: Any] ?? [:]
        return [("five_hour", "5時間"), ("seven_day", "週間")].compactMap { key, label in
            guard let bucket = limits[key] as? [String: Any],
                  let used = number(bucket["used_percentage"]), (0...100).contains(used) else { return nil }
            return QuotaWindow(id: "claude-\(key)", label: label, remainingPercent: 100 - used, resetsAt: date(bucket["resets_at"]))
        }
    }

    public static func object(_ data: Data) throws -> [String: Any] {
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QuotaError.invalidResponse
        }
        return result
    }

    public static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite else { return nil }
        return number.doubleValue
    }

    public static func date(_ value: Any?) -> Date? {
        let parsed: Date?
        if let seconds = number(value) {
            parsed = Date(timeIntervalSince1970: seconds)
        } else if let text = value as? String {
            let formatter = ISO8601DateFormatter()
            parsed = formatter.date(from: text) ?? {
                formatter.formatOptions.insert(.withFractionalSeconds)
                return formatter.date(from: text)
            }()
        } else { parsed = nil }
        // サービスが未設定時に返すUNIX epochをリセット時刻として表示しない。
        return parsed.flatMap { $0.timeIntervalSince1970 > 946684800 ? $0 : nil }
    }
}

import CoreFoundation

public enum QuotaError: LocalizedError {
    case invalidResponse
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "取得データを読み取れませんでした"
        case .message(let text): return text
        }
    }
}
