import Foundation

public enum MonitoringQuota {
    public static func pacificDay(containing now: Date) -> DateInterval {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar.dateInterval(of: .day, for: now)!
    }

    public static func daily(usage: Data, limits: Data, model: String, now: Date = Date()) throws -> [QuotaWindow] {
        if model.isEmpty {
            let series = try QuotaParser.object(limits)["timeSeries"] as? [[String: Any]] ?? []
            let models = Set(series.compactMap { item -> String? in
                let metric = item["metric"] as? [String: Any]
                return (metric?["labels"] as? [String: String])?["model"]
            }).filter(APIProject.isValidModel).sorted()
            return try models.flatMap { selected in
                try daily(usage: usage, limits: limits, model: selected, now: now).map { window in
                    QuotaWindow(id: window.id, label: selected + " · 日次", remainingPercent: window.remainingPercent,
                                resetsAt: window.resetsAt, used: window.used, limit: window.limit)
                }
            }
        }
        let day = pacificDay(containing: now)
        let usageSeries = try QuotaParser.object(usage)["timeSeries"] as? [[String: Any]] ?? []
        let limitSeries = try QuotaParser.object(limits)["timeSeries"] as? [[String: Any]] ?? []
        var counts: [String: Double] = [:]
        var ambiguous = Set<String>()
        for series in usageSeries {
            guard let key = matchingKey(series, model: model) else { continue }
            for point in series["points"] as? [[String: Any]] ?? [] {
                let interval = point["interval"] as? [String: Any] ?? [:]
                if let start = QuotaParser.date(interval["startTime"]), let end = QuotaParser.date(interval["endTime"]),
                   start < day.start, end > day.start, (metricValue(point) ?? 0) > 0 {
                    ambiguous.insert(key)
                }
                guard let start = QuotaParser.date(interval["startTime"]), start >= day.start,
                      let end = QuotaParser.date(interval["endTime"]), end <= now,
                      let value = metricValue(point), value >= 0 else { continue }
                counts[key, default: 0] += value
            }
        }
        var windows: [QuotaWindow] = []
        for series in limitSeries {
            guard let key = matchingKey(series, model: model), !ambiguous.contains(key), let used = counts[key],
                  let point = (series["points"] as? [[String: Any]])?.first,
                  let limit = metricValue(point), limit > 0,
                  !windows.contains(where: { $0.id == key }) else { continue }
            windows.append(.init(id: key, label: "本日のリクエスト", remainingPercent: max(0, 100 * (1 - used / limit)),
                                 resetsAt: day.end, used: used, limit: limit))
        }
        return windows
    }

    private static func matchingKey(_ series: [String: Any], model: String) -> String? {
        let metric = series["metric"] as? [String: Any] ?? [:]
        let labels = metric["labels"] as? [String: String] ?? [:]
        guard labels["model"] == model, let name = labels["limit_name"], name.lowercased().contains("perday") else { return nil }
        let resource = series["resource"] as? [String: Any] ?? [:]
        let resourceLabels = resource["labels"] as? [String: String] ?? [:]
        let resourceKey = resourceLabels.keys.sorted().map { "\($0)=\(resourceLabels[$0]!)" }.joined(separator: ";")
        return "\(model):\(name):\(resourceKey)"
    }

    private static func metricValue(_ point: [String: Any]) -> Double? {
        guard let value = point["value"] as? [String: Any] else { return nil }
        if let text = value["int64Value"] as? String { return Double(text).flatMap { $0.isFinite ? $0 : nil } }
        return QuotaParser.number(value["doubleValue"])
    }
}
