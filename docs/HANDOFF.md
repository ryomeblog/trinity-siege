# 引き継ぎ・残タスク（2026-11-29 時点）

仕様の正は `docs/` の各設計書、作業手順は `CLAUDE.md` と `docs/IMPLEMENTATION_PLAN.md`。

## 完了（main に push 済み）
- M1 戦闘コア（`core/`）・テスト・自動対戦（`tools/autobattle.gd`、複数プロセス並列）
- M1b バランス調整：1 万試合で全ユニット 45.6〜53.0%（`docs/BALANCE.md`）
- M2 試合進行・ランク・相手選択・セーブ・リプレイ
- M3 戦闘描画（`view/battle/`）。設計書 §5 は実装に合わせて更新済み
- M4 全画面 S01〜S12、初回ガイド、称号、パッド操作。1280×800 で S01/S03/S06/S10/S12 を確認済み（切れ・重なりなし）
- M5 週次チャレンジのクライアント（`net/`、`scenes/common/challenge_*.gd`、S11）。S12 からの自動検証報告も接続済み
- サーバー実装（`server/`、Cloudflare Workers 無料プラン＋D1、テスト 34 件）。**未公開**
- M6 の一部：Windows 書き出し（`build/windows/TrinitySiege.exe` ＋ `.pck`）、別フォルダからの起動（20 秒以上動作）を確認
- テスト：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tests/run_tests.gd -Timeout 800` → 479 件・失敗 0

## 残タスク

### 1. サーバーの公開（別端末で実施）
Cloudflare にログインできる端末で、リポジトリを clone して `server/` で行う。詳細は `docs/SERVER_SPEC.md` §15。
- [ ] `npm install`
- [ ] `npx wrangler login`（ブラウザで許可）→ `npx wrangler whoami` で確認
- [ ] `npx wrangler d1 create trinity-siege` → 表示された `database_id` を `server/wrangler.toml` に記入
- [ ] `npm run db:migrate:remote`
- [ ] `npx wrangler secret put ADMIN_TOKEN`（長い乱数。控えておく）
- [ ] `npm run deploy`
- [ ] 表示された URL を `data/net.json` の `baseUrl` に設定
- [ ] 確認：ブラウザで `<URL>/v1/challenge/current` を開き、チャンピオン（master_01）が返ること
- [ ] `server/wrangler.toml` と `data/net.json` の変更をコミット・push
- 注意：既存のアルカナ系の Worker・DB には触れない。無料プランの上限に当たった場合だけ、どれを止めるか確認してから作業する

### 2. 実機での確認（M6 チェックリスト、`docs/IMPLEMENTATION_PLAN.md` §10）
画面ロック中で目視できなかった項目。
- [ ] Windows 版を書き出し直す：`powershell -NoProfile -File tools\godot_run.ps1 -Timeout 400 -ExportRelease "Windows Desktop" -ExportPath build/windows/TrinitySiege.exe`
- [ ] `build\windows\` を別フォルダにコピーして起動し、ホーム → デッキ → 対戦 5 ラウンド → 最終結果まで 1 試合遊べる
- [ ] 設定（音量・画面モード・VSync・FPS 上限・画質など）が即時に反映され、再起動後も残る
- [ ] 画質 3 段階（高・標準・低）で演出の粒子量が変わる
- [ ] `--resolution 1280x800` で S02・S05・S07・S08・S09・S11 も切れ・重なりがない（S01/S03/S06/S10/S12 は確認済み）
- [ ] パッド（Xbox 系）でホームから 1 試合を操作できる
- [ ] サーバー公開後：チャレンジ画面（S11）にチャンピオンとランキングが出て、挑戦 → 送信まで通る

### 3. 細かい点
- [ ] 開発用セーブ（`%APPDATA%\Godot\app_userdata\TrinitySiege\save.json`）の RP が撮影で 20 になっている。必要なら削除して作り直す
- [ ] 全テスト実行時に「Parse JSON failed」というエラーが 1 行出る（テスト結果は全件成功）。出どころを調べて消す

## 便利なコマンド
- Godot は必ず `tools/godot_run.ps1` 経由で実行（スクリプトエラー時に止まらないよう時間制限付き）
- 画面の撮影：`powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 90 -Script res://tools/capture_screen.gd -UserArgs "--screen s01 --out .cache/shots/s01.png --wait 90 --size 1280x800"`（S05〜S09 は `--setup normal_match` を付ける）
- データ再生成（CSV 変更後）：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/build_data.gd -Timeout 60`
- 資材の確認：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/check_resources.gd`
- 自動対戦：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/autobattle.gd -Timeout 5400 -UserArgs "--n 10000 --seed 2 --workers 6 --out .cache/ab_final"`
- サーバーのテスト：`cd server; npm test`
