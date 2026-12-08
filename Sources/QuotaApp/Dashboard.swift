import SwiftUI
import QuotaCore

struct DashboardView: View {
    @ObservedObject var store: QuotaStore
    @State private var selection = "overview"

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("概要", systemImage: "square.grid.2x2").tag("overview")
                Label("APIプロジェクト", systemImage: "curlybraces").tag("api")
                Label("連携設定", systemImage: "slider.horizontal.3").tag("settings")
            }
            .navigationTitle("AI残量")
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
            VStack(alignment: .leading, spacing: 6) {
                Label("このMacだけで動作", systemImage: "desktopcomputer")
                Text("データは端末内で保管します")
            }.font(.caption).foregroundStyle(.secondary).padding(16)
        } detail: {
            Group {
                switch selection {
                case "api": APIProjectsView(store: store)
                case "settings": IntegrationSettingsView(store: store)
                default: overview
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .toolbar {
            ToolbarItem {
                Button { Task { await store.refresh() } } label: {
                    Label(store.isRefreshing ? "更新中" : "今すぐ更新", systemImage: "arrow.clockwise")
                }.disabled(store.isRefreshing).keyboardShortcut("r", modifiers: .command)
            }
        }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("次に使えるAIが、ひと目で。").font(.title2).fontWeight(.semibold)
                        Text("契約ごとの残量とリセット時刻").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if store.isRefreshing { ProgressView().controlSize(.small).accessibilityLabel("残量を更新中") }
                }
                if let notice = store.notice {
                    Label(notice, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
                VStack(spacing: 12) {
                    ForEach(store.snapshot.providers) { provider in ProviderCard(provider: provider) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("デスクトップにも、同じ残量を。", systemImage: "rectangle.on.rectangle")
                        .font(.subheadline).fontWeight(.medium)
                    Text("デスクトップを右クリック →「ウィジェットを編集」→「AI残量」を追加。アプリ起動中は\(store.refreshMinutes)分ごとに取得します。ウィジェットへの反映時刻はmacOSが調整します。")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
            }.padding(28).frame(maxWidth: 900)
        }.navigationTitle("概要")
    }
}

private struct ProviderCard: View {
    let provider: ProviderSnapshot
    var color: Color { QuotaStyle.color(provider.id) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: QuotaStyle.icon(provider.id)).font(.title3).foregroundStyle(color)
                    .frame(width: 36, height: 36).background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.name).font(.headline)
                    Text(provider.subtitle).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                if let date = provider.updatedAt {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(provider.isStale ? "古い情報" : "最終取得").foregroundStyle(provider.isStale ? Color.orange : .secondary)
                        Text(date, style: .time).monospacedDigit().foregroundStyle(.secondary)
                    }.font(.caption)
                } else { Text("未取得").font(.caption).foregroundStyle(.secondary) }
            }
            ForEach(provider.windows) { window in QuotaWindowRow(window: window, color: color) }
            if let message = provider.message {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.06)))
    }
}
