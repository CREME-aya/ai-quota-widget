import Foundation
import SwiftUI
import WidgetKit
import QuotaCore

struct QuotaEntry: TimelineEntry {
    let date: Date
    let snapshot: QuotaSnapshot
    var isConnected = true
}

struct QuotaTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuotaEntry { preview }
    func getSnapshot(in context: Context, completion: @escaping (QuotaEntry) -> Void) {
        if context.isPreview { completion(preview) }
        else { fetch(completion) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaEntry>) -> Void) {
        fetch { entry in
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(900))))
        }
    }
    private var preview: QuotaEntry {
        let providers = QuotaSnapshot.emptyProviders.enumerated().map { index, provider in
            var result = provider
            result.windows = [QuotaWindow(id: "preview", label: "5時間", remainingPercent: [65.0, 80.0, 42.0][index], resetsAt: Date().addingTimeInterval(7200))]
            result.updatedAt = Date(); result.message = nil
            return result
        }
        return QuotaEntry(date: Date(), snapshot: .init(providers: providers))
    }
    private func fetch(_ completion: @escaping (QuotaEntry) -> Void) {
        var request = URLRequest(url: LocalEndpoint.baseURL.appendingPathComponent("snapshot"), timeoutInterval: 2)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { data, response, _ in
            if let data, data.count < 1_048_576, (response as? HTTPURLResponse)?.statusCode == 200,
               let snapshot = try? JSONDecoder().decode(QuotaSnapshot.self, from: data) {
                UserDefaults.standard.set(data, forKey: "lastSnapshot")
                completion(QuotaEntry(date: Date(), snapshot: snapshot))
            } else {
                let cached = UserDefaults.standard.data(forKey: "lastSnapshot").flatMap { try? JSONDecoder().decode(QuotaSnapshot.self, from: $0) }
                completion(QuotaEntry(date: Date(), snapshot: cached ?? QuotaSnapshot(), isConnected: false))
            }
        }.resume()
    }
}

struct QuotaWidgetView: View {
    let entry: QuotaEntry
    @Environment(\.widgetFamily) private var family
    var isLarge: Bool { family == .systemLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: isLarge ? 10 : 8) {
            HStack {
                Label("AI残量", systemImage: "chart.bar.xaxis").font(.subheadline).fontWeight(.semibold)
                Spacer()
                Text(entry.isConnected ? "残り" : "アプリを開いて更新").font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(Array(entry.snapshot.providers.prefix(isLarge ? 4 : 3))) { provider in
                providerRow(provider)
            }
            Spacer(minLength: 0)
            HStack {
                if entry.snapshot.providers.contains(where: \.isStale) {
                    Label("古い情報を含みます", systemImage: "clock").foregroundStyle(.orange)
                } else { Text("最終取得") }
                Spacer()
                if let date = entry.snapshot.providers.compactMap(\.updatedAt).min() {
                    Text(date, style: .time).monospacedDigit()
                } else { Text("未取得") }
            }.font(.caption2).foregroundStyle(.secondary)
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "aiquota://dashboard")!)
    }

    private func providerRow(_ provider: ProviderSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: QuotaStyle.icon(provider.id)).foregroundStyle(QuotaStyle.color(provider.id)).accessibilityHidden(true)
                Text(provider.name).fontWeight(.medium).lineLimit(1)
                Spacer(minLength: 4)
                if let quota = provider.primary {
                    if !isLarge {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(quota.label)
                            if let reset = quota.resetsAt {
                                Text(reset.formatted(.dateTime.month().day().hour().minute()))
                            }
                        }.foregroundStyle(.secondary).font(.system(size: 9))
                    }
                    Text(QuotaStyle.percent(quota.remainingPercent)).fontWeight(.semibold).monospacedDigit()
                } else { Text("未取得").foregroundStyle(.secondary) }
            }.font(.caption)
            if isLarge, !provider.windows.isEmpty {
                ForEach(Array(provider.windows.prefix(provider.id.hasPrefix("api:") ? 1 : 2))) { quota in
                    QuotaWindowRow(window: quota, color: QuotaStyle.color(provider.id), compact: true)
                }
            } else if let quota = provider.primary {
                RemainingBar(value: quota.remainingPercent, color: QuotaStyle.color(provider.id))
            }
            if isLarge, provider.windows.isEmpty {
                Text(provider.message ?? "アプリで連携を確認").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
        }.accessibilityElement(children: .combine)
    }
}

@main struct AIQuotaWidget: Widget {
    let kind = "AIQuotaWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuotaTimelineProvider()) { QuotaWidgetView(entry: $0) }
            .configurationDisplayName("AI残量")
            .description("Gemini、Codex、Claude CodeとGemini APIの残量を確認します。")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}
