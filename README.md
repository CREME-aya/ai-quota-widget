# AI残量

Gemini（Antigravity / agy）、Codex（ChatGPT）、Claude Codeの契約残量をMacアプリ・メニューバー・標準ウィジェットに表示します。Google AI StudioのGemini APIプロジェクトも登録できます。

## 使い方

1. **AI残量.appをアプリケーションフォルダへコピー**してから開きます。作業フォルダに置いたままでは、ウィジェットの認識に使わないでください。
2. agyとCodexは既存CLIのログインを使用します。未ログインの場合は各CLIでログインしてください。
3. Claude Codeは「連携設定」→「Claude Codeを連携する」で有効にし、Claude Codeを再起動してください。次の応答から5時間・週間の残量が届きます。既存のステータスライン表示は引き継ぎます。
   - 残量はターミナルの `claude`（CLI）から届きます。Claudeデスクトップアプリ（Codeタブ）ではステータスラインが実行されないため更新されません。Pro / Max / Ultraプランのみ、各セッションの最初の応答後から届きます。
4. デスクトップを右クリック→「ウィジェットを編集」→「AI残量」で、中・大サイズを追加します。

ウィンドウを閉じてもメニューバーで動作を続けます。アプリを終了すると取得は止まります。ウィジェットへの反映時刻はmacOSが調整します。

## 更新間隔と負荷

既定は **15分**。連携設定から5・15・30・60分を選べます。「今すぐ更新」またはCommand+Rでも更新できます。更新処理を重ねず、スリープ中にMacを起こしません。

このMacでの単発計測（2026-12-08）: `agy usage --json` は約5.46秒、CPU時間はuser 0.56秒＋system 0.65秒、最大RSSは248,233,984 bytes（約237MiB）。全子プロセスの同時使用量を合計した測定ではありません。残量確認のためのAI生成リクエストは使用しません。

## Gemini API

「APIプロジェクト」で表示名・Google CloudプロジェクトID・モデルID・利用Tierを登録します。APIキーは不要です。

自動取得には[Google Cloud CLI](https://cloud.google.com/sdk/docs/install)を導入し、`gcloud auth login` で、対象プロジェクトのCloud Monitoring指標を読めるアカウントへログインしてください。認証・権限・API有効化・課金設定は自動変更しません。

初版は、対応する上限と使用量の指標がある場合の日次リクエスト枠（RPD）に対応します。モデル・枠・リソースが一致する値だけを使用し、集計には数分遅延があります。指標や権限がなければ未取得表示です。RPM・TPM・料金・請求残高には未対応です。

## データと設定

- 残量・登録内容: `~/Library/Application Support/AIQuotaWidget/`
- ウィジェット通信: loopback `127.0.0.1:19487`。残量のみ。トークンや会話は送信しません。
- Claude連携はユーザー操作時だけ `~/.claude/settings.json` のstatusLineを変更します。アプリから解除できます。アプリを移動する場合は解除してから移動後に再連携してください。
- 既存認証情報をコピーしません。Googleアクセストークンはメモリ内だけで扱います。

## 開発

Xcode / Swift、macOS 14以降、外部依存なし。同梱appはApple Silicon向け。

```sh
bash build.sh
bash install.sh
swift test --scratch-path /Volumes/suneast/CodexBuild/AIQuotaWidget --cache-path /Volumes/suneast/CodexBuild/AIQuotaWidget/Cache --disable-swift-testing
```

ビルド領域はSSD `/Volumes/suneast/CodexBuild/AIQuotaWidget`。`AIQUOTA_BUILD_DIR` で変更可。SSDがない場合は一時領域を使用。ローカル署名（ad-hoc）で、App Store配布用の署名・公証は含みません。

## 検証

- テスト22件成功（不正値・0%・欠落・HTTP制限・日付境界・CLI失敗・子プロセス保持時のタイムアウトを含む）。
- アプリ/拡張のリリースビルド、ローカル署名検証成功。
- macOSのpluginkit登録一覧で拡張を確認。
- agy/Codexとも実データの取得・保存・画面上の残量とリセット時刻の更新を確認。デスクトップへのウィジェット配置と表示は未検証。
- Claude Code：ターミナルCLI（v2.1.337）で1回応答させ、5時間・週間の残量が届くことを確認（2026-12-08）。デスクトップアプリからは届かないことを確認。
- Gemini APIの実プロジェクトは登録前のため未検証。人工データで変換・計算をテスト。

根拠（一次資料）: [Codex app-server](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md)、[Claude Code statusline](https://code.claude.com/docs/en/statusline)、[Gemini API rate limits](https://ai.google.dev/gemini-api/docs/rate-limits)、[Google Cloud指標](https://docs.cloud.google.com/monitoring/api/metrics_gcp_d_h)。
