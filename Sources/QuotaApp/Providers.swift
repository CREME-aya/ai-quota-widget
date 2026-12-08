import Foundation
import QuotaCore

enum CLIPaths {
    static func find(_ name: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let directories = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/google-cloud-sdk/bin", "/opt/homebrew/share/google-cloud-sdk/bin"]
            + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        return directories.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

enum Providers {
    static func fetch(_ id: String) async throws -> [QuotaWindow] {
        if id == "claude" { return try await ClaudeAccountProvider.fetch() }
        return try await Task.detached(priority: .utility) {
            guard let path = CLIPaths.find(id) else { throw QuotaError.message("\(id) CLIが見つかりません") }
            if id == "agy" {
                let output = try ProcessRunner.run(executable: path, arguments: ["usage", "--json"])
                return try QuotaParser.agy(output.stdout)
            }
            let messages: [[String: Any]] = [
                ["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "ai_quota_widget", "version": "0.1.0"]]],
                ["method": "initialized"],
                ["id": 2, "method": "account/rateLimits/read", "params": [:]]
            ]
            var input = Data()
            for message in messages { input.append(try JSONSerialization.data(withJSONObject: message)); input.append(10) }
            let result = try ProcessRunner.run(executable: path, arguments: ["app-server", "--stdio"], input: input, responseID: 2)
            return try QuotaParser.codex(result.stdout)
        }.value
    }
}

enum GoogleQuotaProvider {
    static func fetch(_ project: APIProject) async throws -> [QuotaWindow] {
        guard let path = CLIPaths.find("gcloud") else {
            throw QuotaError.message("プロジェクトは登録済みです。自動取得にはGoogle Cloud CLI（gcloud）と読み取り用ログインが必要です")
        }
        let token = try await Task.detached(priority: .utility) {
            let output = try ProcessRunner.run(executable: path, arguments: ["auth", "print-access-token"], timeout: 15)
            guard let token = String(data: output.stdout, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !token.isEmpty, !token.contains("\n") else { throw QuotaError.message("Google Cloudの認証を確認してください") }
            return token
        }.value
        let metrics = ["free": "generate_content_free_tier_requests", "tier1": "generate_requests_per_model", "tier2": "generate_content_paid_tier_2_requests", "tier3": "generate_content_paid_tier_3_requests"]
        guard let metric = metrics[project.tier] else { throw QuotaError.invalidResponse }
        let now = Date(), day = MonitoringQuota.pacificDay(containing: Date())
        async let usage = timeSeries(project: project, metric: metric + "/usage", token: token, start: day.start, end: now)
        async let limit = timeSeries(project: project, metric: metric + "/limit", token: token, start: now.addingTimeInterval(-1800), end: now)
        let values = try await (usage, limit)
        return try MonitoringQuota.daily(usage: values.0, limits: values.1, model: project.model, now: now)
    }

    private static func timeSeries(project: APIProject, metric: String, token: String, start: Date, end: Date) async throws -> Data {
        var all: [[String: Any]] = [], page: String?
        repeat {
            var url = URLComponents(string: "https://monitoring.googleapis.com/v3/projects/\(project.projectID)/timeSeries")!
            let formatter = ISO8601DateFormatter()
            var filter = "metric.type = \"generativelanguage.googleapis.com/quota/\(metric)\""
            if !project.model.isEmpty { filter += " AND metric.labels.model = \"\(project.model)\"" }
            var query = [
                URLQueryItem(name: "filter", value: filter),
                URLQueryItem(name: "interval.startTime", value: formatter.string(from: start)),
                URLQueryItem(name: "interval.endTime", value: formatter.string(from: end)),
                URLQueryItem(name: "pageSize", value: "1000")
            ]
            if let page { query.append(.init(name: "pageToken", value: page)) }
            url.queryItems = query
            var request = URLRequest(url: url.url!, timeoutInterval: 20)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw QuotaError.invalidResponse }
            guard response.statusCode == 200 else {
                throw QuotaError.message(response.statusCode == 403
                    ? "Google Cloudの読み取り権限・Monitoring API・課金設定を確認してください（403）"
                    : "Google Cloudから取得できませんでした（HTTP \(response.statusCode)）")
            }
            guard data.count < 8_388_608 else { throw QuotaError.message("Google Cloudの応答が大きすぎます") }
            let root = try QuotaParser.object(data)
            all += root["timeSeries"] as? [[String: Any]] ?? []
            page = root["nextPageToken"] as? String
            guard all.count < 10_000 else { throw QuotaError.message("指標が多すぎます。監視対象を絞ってください") }
        } while page?.isEmpty == false
        return try JSONSerialization.data(withJSONObject: ["timeSeries": all])
    }
}
