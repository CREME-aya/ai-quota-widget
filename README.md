# AI残量

Antigravity（agy）、Codex（ChatGPT）、Claude Codeの残量を、Macアプリ・メニューバー・標準ウィジェットに表示します。Google AI StudioのGemini APIは、プロジェクト単位の別枠です。Gemini本体（Web・Macアプリ）の読み取りとブラウザ拡張は含みません。

## 使い方

1. AI残量.appをアプリケーションフォルダへコピーしてから開きます。このMacには修正版をインストール済みです。
2. AntigravityとCodexは、既存CLIのログインを利用します。
3. Claudeは既存のClaude Codeログインからアカウント使用量を読み取ります。Claudeで会話していない間も取得します。認証期限の5分前からはClaude Code CLIを一時起動し、認証の更新と保存をCLI自身に任せます。使用量APIが401を返した場合も一度だけ認証更新を試し、使用量を再取得します。CLIは安全モードで`/usage`を開くだけで、AIへの質問や確認画面への入力は送りません。更新に失敗したら同じ認証で5分間は再更新せず、ログイン自体が失効した場合はClaude Codeで再ログインを案内します。
4. デスクトップを右クリック→「ウィジェットを編集」→「AI残量」で追加します。APIは「Gemini API残量」を追加してください。

ウィンドウを閉じてもメニューバーで動作を続けます。アプリを終了すると取得が止まります。ウィジェットの反映時刻はmacOSが管理します。

## 更新と負荷

既定15分。連携設定で5・15・30・60分を選べます。Command+Rまたは「今すぐ更新」でも取得できます。CLIは順番に起動し、更新処理を重ねず、スリープ中のMacを起こしません。残量確認のためのAI生成リクエストは行いません。

2026-12-08の単発計測では、agyの残量取得は約5.46秒、CPU時間user 0.56秒＋system 0.65秒、最大RSS約237MiBでした。全子プロセスの同時メモリ合計を測定した値ではありません。

## Google AI Studio / Gemini API

「APIプロジェクト」に表示名・Google CloudプロジェクトID・利用Tierを登録します。モデル名の手入力は不要です。「すべてのモデル（自動検出）」で登録し、使用量指標からモデルを検出します。検出後はモデルを選んで登録することもできます。APIキーは入力しません。

自動取得には[Google Cloud CLI](https://cloud.google.com/sdk/docs/install)が必要です。`gcloud auth login` で、対象プロジェクトのCloud Monitoring指標を読めるアカウントにログインしてください。権限・API有効化・課金設定を自動変更しません。

現在は対応する日次リクエスト枠（RPD）の指標がある場合に取得します。モデル・時間枠・リソースが一致する使用量と上限だけを使用します。指標や権限がない場合は未取得です。集計には数分の遅延があり、RPM・TPM・料金・請求残高には未対応です。

NeonとCarbonの正式なAPIモデルIDは `gemini-4-neon` と `gemini-4-carbon` です。[Google公式モデル一覧](https://ai.google.dev/gemini-api/docs/models)

## Claude

既存の認証ファイルまたはmacOS Keychainの認証をメモリ上で読み、Claudeクライアント用の使用量APIを呼びます。認証情報をアプリ独自の保存先へコピーしません。認証の自動更新と保存はClaude Code CLI自身に任せます（安全モードを備えたバージョンが必要です）。非公開APIなので、サービスの変更で取得できなくなる場合があります。

予備として公式statusLine連携も使えます。連携設定のボタンを押したときだけ `~/.claude/settings.json` を変更し、既存の表示は引き継ぎます。アプリから解除可能です。旧パスからの修復も元の設定を保持します。

## データと開発

残量と登録情報は `~/Library/Application Support/AIQuotaWidget/`、設定はUserDefaultsへ保管します。ウィジェットとの通信は `127.0.0.1:19487` 限定で、残量と状態のみを渡します。トークンや会話内容は渡しません。

Xcode / Swift、macOS 14以降、外部パッケージ依存なし。同梱appはApple Silicon用です。

```sh
bash build.sh
bash install.sh
swift test --scratch-path /private/tmp/AIQuotaWidget-build --disable-swift-testing
```

ビルドは、書き込み可能なSSDがあれば `/Volumes/suneast/CodexBuild/AIQuotaWidget`、接続されていない場合は一時領域を使います。`AIQUOTA_BUILD_DIR` で変更できます。appとappexはローカル署名（ad-hoc）です。

## 確認状況

- Antigravity・Codex・Claudeの実アカウント残量の取得を確認。
- 使用率変換・HTTP制限・APIモデル自動検出・日付境界・CLIタイムアウトなどのテストを同梱。
- ウィジェットの起動時クラッシュを修正し、macOSのログで大サイズのタイムライン生成成功を確認。
- Gemini APIの実プロジェクト取得は、読み取り認証と登録前のため未確認。人工データで計算を検証。

一次資料: [Codex app-server](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md)、[Claude statusline](https://code.claude.com/docs/en/statusline)、[Gemini API上限](https://ai.google.dev/gemini-api/docs/rate-limits)、[Google Cloud指標](https://docs.cloud.google.com/monitoring/api/metrics_gcp_d_h)。
