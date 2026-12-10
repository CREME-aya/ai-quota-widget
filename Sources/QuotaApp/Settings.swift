import SwiftUI
import AppKit
import ServiceManagement
import QuotaCore

struct APIProjectsView: View {
    @ObservedObject var store: QuotaStore
    @State private var projectID = ""
    @State private var model = ""
    @State private var name = ""
    @State private var tier = "free"
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Text("Google AI Studioのプロジェクトを登録します。APIキーは不要です。自動取得には、そのプロジェクトを参照できるGoogle Cloud CLIのログインが必要です。")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                TextField("表示名", text: $name, prompt: Text("個人開発"))
                TextField("プロジェクトID", text: $projectID, prompt: Text("gen-lang-client-…"))
                Picker("監視するモデル", selection: $model) {
                    Text("すべてのモデル（自動検出）").tag("")
                    ForEach(knownModels, id: \.self) { model in Text(model).tag(model) }
                }
                Text("モデルIDの入力は不要です。取得した指標からモデルを検出します。検出後は一覧から選ぶこともできます。")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("利用枠", selection: $tier) {
                    Text("無料枠").tag("free")
                    Text("有料 Tier 1").tag("tier1")
                    Text("有料 Tier 2").tag("tier2")
                    Text("有料 Tier 3").tag("tier3")
                }
                if let error { Text(error).foregroundStyle(.red).accessibilityLabel("登録エラー: " + error) }
                Button("プロジェクトを登録") {
                    do {
                        try store.addProject(.init(projectID: projectID.trimmingCharacters(in: .whitespacesAndNewlines),
                                                   model: model.trimmingCharacters(in: .whitespacesAndNewlines), name: name, tier: tier))
                        error = nil; projectID = ""; model = ""; name = ""
                    } catch { self.error = error.localizedDescription }
                }.disabled(projectID.isEmpty).buttonStyle(.borderedProminent)
            } header: { Text("Gemini APIを登録") }
            Section("登録済み") {
                if store.projects.isEmpty { Text("まだ登録されていません").foregroundStyle(.secondary) }
                ForEach(store.projects) { project in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(project.name.isEmpty ? "Gemini API" : project.name).fontWeight(.medium)
                            Text(project.projectID + " / " + (project.model.isEmpty ? "全モデルを自動検出" : project.model)).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                        Spacer()
                        Button("登録解除", role: .destructive) { store.removeProject(project) }
                    }
                }
            }
            Section("取得できる情報") {
                Text("初版はモデル別の日次リクエスト枠に対応します。Google Cloudに対応する使用量と上限の指標が存在する場合のみ、残量を表示します。RPM・TPM・料金・請求残高は表示しません。集計には数分の遅延があります。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Link("Google AI Studioの使用状況を開く", destination: URL(string: "https://aistudio.google.com/usage")!)
                Link("Google Cloud CLIの導入方法", destination: URL(string: "https://cloud.google.com/sdk/docs/install")!)
                Text("導入後にターミナルで gcloud auth login を実行してください。権限・API・課金設定は自動変更しません。")
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }.formStyle(.grouped).navigationTitle("APIプロジェクト")
    }
    private var knownModels: [String] {
        Array(Set(store.snapshot.providers.filter { $0.id.hasPrefix("api:") }.flatMap(\.windows)
            .compactMap { $0.id.split(separator: ":").first.map(String.init) }.filter(APIProject.isValidModel))).sorted()
    }
}

struct IntegrationSettingsView: View {
    @ObservedObject var store: QuotaStore
    @State private var message: String?
    @State private var isLoginEnabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("自動取得") {
                connection("Antigravity / agy", executable: "agy")
                connection("Codex / ChatGPT", executable: "codex")
                Picker("自動更新の間隔", selection: Binding(get: { store.refreshMinutes }, set: { store.setRefreshMinutes($0) })) {
                    Text("5分").tag(5)
                    Text("15分（推奨）").tag(15)
                    Text("30分").tag(30)
                    Text("60分").tag(60)
                }
                Text("既存CLIのログインを使用します。認証情報のコピーや生成リクエストは行いません。更新中に次の更新を重ねません。スリープ中は起動しません。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Claude Code") {
                Text("既存のClaude Codeログインで、更新時にアカウントの残量を取得します。Claudeを使っていない間も取得できます。期限直前や認証エラー時はClaude Code CLIを一時起動して認証を更新します。失敗後は5分間再更新を待機します。ログイン自体の失効時はClaude Codeでログインし直してください。使用量はクライアント用の非公開APIのため、仕様変更で取得できなくなる場合があります。")
                    .fixedSize(horizontal: false, vertical: true)
                Text("予備としてステータスライン連携も利用できます。有効にすると ~/.claude/settings.json のstatusLineを変更します。既存表示は維持し、解除すると元へ戻せます。")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Claude Codeを連携する") { perform { try ClaudeSetup.install() } }
                    Button("連携を解除") { perform { try ClaudeSetup.uninstall() } }
                }
                Text("連携後にClaude Codeを再起動してください。次の応答で残量が届きます。利用していない間は最後の取得値を表示します。")
                    .font(.caption).foregroundStyle(.secondary)
                if let message { Text(message).font(.callout).textSelection(.enabled) }
            }
            Section("起動") {
                Toggle("ログイン時にAI残量を起動", isOn: $isLoginEnabled)
                    .onChange(of: isLoginEnabled) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            message = error.localizedDescription
                            isLoginEnabled = SMAppService.mainApp.status == .enabled
                        }
                    }
                Text("ウィンドウを閉じてもメニューバーで動作を続けます。終了すると自動取得が止まります。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("ウィジェット") {
                Text("デスクトップを右クリック →「ウィジェットを編集」→「AI残量」。中・大の2サイズを選べます。アプリを起動した状態で使用してください。")
                    .fixedSize(horizontal: false, vertical: true)
                Text("ウィジェットの表示更新はmacOSが管理します。最新値をすぐ確認したい場合はアプリで「今すぐ更新」を押してください。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped).navigationTitle("連携設定")
    }

    private func perform(_ action: () throws -> String) {
        do { message = try action() } catch { message = error.localizedDescription }
    }
    private func connection(_ name: String, executable: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            if let path = CLIPaths.find(executable) {
                Label("検出済み", systemImage: "checkmark.circle.fill").foregroundStyle(.green).help(path)
            } else { Label("CLIが見つかりません", systemImage: "exclamationmark.circle").foregroundStyle(.secondary) }
        }
    }
}
