import Foundation
import SwiftUI
import WidgetKit
import QuotaCore

@MainActor final class QuotaStore: ObservableObject {
    @Published var snapshot = QuotaSnapshot()
    @Published var projects: [APIProject] = []
    @Published var isRefreshing = false
    @Published var notice: String?
    @Published var refreshMinutes: Int = UserDefaults.standard.object(forKey: "refreshMinutes") as? Int ?? 15
    let server = LocalServer()
    private let directory: URL
    private var timer: Timer?

    init() {
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AIQuotaWidget", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let cache = directory.appendingPathComponent("snapshot.json")
            if FileManager.default.fileExists(atPath: cache.path) {
                snapshot = try JSONDecoder().decode(QuotaSnapshot.self, from: Data(contentsOf: cache))
            }
            let config = directory.appendingPathComponent("projects.json")
            if FileManager.default.fileExists(atPath: config.path) {
                projects = try JSONDecoder().decode([APIProject].self, from: Data(contentsOf: config))
            }
            snapshot.normalizeProviders()
            try server.setSnapshot(snapshot)
            server.onClaude = { [weak self] data in
                Task { @MainActor in
                    guard let self else { return }
                    do { self.apply(id: "claude", windows: try QuotaParser.claude(data), error: nil) }
                    catch { self.notice = error.localizedDescription }
                }
            }
            server.onFailure = { [weak self] message in Task { @MainActor in self?.notice = message } }
            try server.start()
        } catch { notice = error.localizedDescription }
        scheduleRefresh()
    }

    func setRefreshMinutes(_ minutes: Int) {
        guard [5, 15, 30, 60].contains(minutes) else { return }
        refreshMinutes = minutes
        UserDefaults.standard.set(minutes, forKey: "refreshMinutes")
        scheduleRefresh()
    }

    private func scheduleRefresh() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Double(refreshMinutes * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let registered = projects
        // CLIを同時起動せず、一時的なCPU・メモリ負荷を抑えつつ完了ごとに表示する。
        for id in ["agy", "codex", "claude"] {
            do { apply(id: id, windows: try await Providers.fetch(id), error: nil) }
            catch { apply(id: id, windows: nil, error: error.localizedDescription) }
        }
        for project in registered {
            do { apply(id: "api:" + project.id, windows: try await GoogleQuotaProvider.fetch(project), error: nil) }
            catch { apply(id: "api:" + project.id, windows: nil, error: error.localizedDescription) }
        }
    }

    private func apply(id: String, windows: [QuotaWindow]?, error: String?) {
        guard let index = snapshot.providers.firstIndex(where: { $0.id == id }) else { return }
        if let windows, !windows.isEmpty {
            snapshot.providers[index].windows = windows
            snapshot.providers[index].updatedAt = Date()
            snapshot.providers[index].message = id.hasPrefix("api:") ? "Google Cloudの集計には数分の遅延があります" : nil
        } else {
            snapshot.providers[index].message = error ?? "残量データがありません。ログイン・契約・監視対象を確認してください"
        }
        publish()
    }

    func addProject(_ project: APIProject) throws {
        guard project.canRegister else {
            throw QuotaError.message("プロジェクトIDまたはモデルIDの形式を確認してください")
        }
        guard !projects.contains(where: { $0.id == project.id }) else { throw QuotaError.message("このプロジェクトとモデルは登録済みです") }
        var next = projects; next.append(project)
        try save(next, to: "projects.json")
        projects = next
        snapshot.providers.append(.init(id: "api:" + project.id, name: project.name.isEmpty ? "Gemini API" : project.name,
                                        subtitle: "\(project.projectID) / \(project.model.isEmpty ? "モデル自動検出" : project.model)", message: "取得待ち"))
        publish()
        Task { await refresh() }
    }

    func removeProject(_ project: APIProject) {
        do {
            let next = projects.filter { $0.id != project.id }
            try save(next, to: "projects.json")
            projects = next; snapshot.providers.removeAll { $0.id == "api:" + project.id }
            publish()
        } catch { notice = error.localizedDescription }
    }

    private func publish() {
        snapshot.generatedAt = Date()
        do {
            try save(snapshot, to: "snapshot.json")
            try server.setSnapshot(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        } catch { notice = "保存またはウィジェット更新に失敗しました: \(error.localizedDescription)" }
    }

    private func save<T: Encodable>(_ value: T, to name: String) throws {
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }

}
