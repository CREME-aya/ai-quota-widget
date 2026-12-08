import Foundation
import SwiftUI
import AppKit
import QuotaCore

@main struct Entry {
    @MainActor static func main() async {
        if CommandLine.arguments.contains("--claude-status") { exit(await ClaudeBridge.receive()) }
        if CommandLine.arguments.contains("--fetch") {
            var providers: [ProviderSnapshot] = []
            for id in ["agy", "codex", "claude"] {
                do {
                    let windows = try await Providers.fetch(id)
                    providers.append(.init(id: id, name: id, subtitle: "実測", windows: windows, updatedAt: Date()))
                } catch { providers.append(.init(id: id, name: id, subtitle: "実測", message: error.localizedDescription)) }
            }
            do { FileHandle.standardOutput.write(try JSONEncoder().encode(QuotaSnapshot(providers: providers))) }
            catch { FileHandle.standardError.write(Data(error.localizedDescription.utf8)); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--check-store") {
            let store = QuotaStore()
            await store.refresh()
            do { FileHandle.standardOutput.write(try JSONEncoder().encode(store.snapshot)) }
            catch { FileHandle.standardError.write(Data(error.localizedDescription.utf8)); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--repair-claude") {
            do { print(try ClaudeSetup.install()) }
            catch { FileHandle.standardError.write(Data(error.localizedDescription.utf8)); exit(1) }
            return
        }
        QuotaApplication.main()
    }
}

struct QuotaApplication: App {
    @StateObject private var store = QuotaStore()
    var body: some Scene {
        WindowGroup("AI残量", id: "main") {
            DashboardView(store: store)
                .frame(minWidth: 760, minHeight: 580)
                .task { await store.refresh() }
                .onOpenURL { _ in NSApplication.shared.activate(ignoringOtherApps: true) }
        }
        .defaultSize(width: 920, height: 700)
        .commands { CommandGroup(replacing: .newItem) {} }
        MenuBarExtra("AI残量", systemImage: "chart.bar.xaxis") {
            ForEach(store.snapshot.providers.filter { !$0.id.hasPrefix("api:") }) { provider in
                Text(menuLabel(provider))
            }
            Divider()
            Button("アプリを開く") {
                NSApplication.shared.activate(ignoringOtherApps: true)
                if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) { window.makeKeyAndOrderFront(nil) }
                else { NSWorkspace.shared.open(URL(string: "aiquota://dashboard")!) }
            }
            Button("今すぐ更新") { Task { await store.refresh() } }.disabled(store.isRefreshing)
            Divider()
            Button("終了") { NSApplication.shared.terminate(nil) }
        }
    }

    private func menuLabel(_ provider: ProviderSnapshot) -> String {
        let quota = provider.primary.map { "残り \(Int($0.remainingPercent.rounded()))%" } ?? "未取得"
        let status = provider.isStale ? "・古い情報" : provider.message != nil && !provider.windows.isEmpty ? "・取得状態を確認" : ""
        let time = provider.updatedAt.map { "（\($0.formatted(.dateTime.hour().minute()))）" } ?? ""
        return "\(provider.name)  \(quota)\(status)\(time)"
    }
}
