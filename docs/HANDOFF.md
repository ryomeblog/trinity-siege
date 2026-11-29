# 引き継ぎ・残タスク（2026-11-29 時点）

仕様の正は `docs/` の各設計書、作業手順は `CLAUDE.md` と `docs/IMPLEMENTATION_PLAN.md`。

## 完了（main に push 済み）
- M1 戦闘コア（`core/`）・テスト・自動対戦（`tools/autobattle.gd`、複数プロセス並列）
- M1b バランス調整：1 万試合で全ユニット 45.6〜53.0%（`docs/BALANCE.md`）
- M2 試合進行・ランク・相手選択・セーブ・リプレイ
- M3 戦闘描画（`view/battle/`）。設計書 §5 は実装に合わせて更新済み
- M4 全画面 S01〜S12、初回ガイド、称号、パッド操作。1280×800 で全 11 画面を撮影し、切れ・重なりなし
- M5 週次チャレンジのクライアント。S12 からの自動検証報告も接続済み
- サーバー公開済み：`https://trinity-siege-api.arcana-battle-server.workers.dev`（Workers 無料プラン＋D1 `trinity-siege`）
  - `/v1/challenge/current` が初代チャンピオン（master_01）を返すことを確認
  - Cron は `0 15 * * SUN`（Cloudflare は曜日 0 を受け付けないため英字表記）
  - 管理用トークン `ADMIN_TOKEN` は作業 PC の `%USERPROFILE%\.trinity-siege\ADMIN_TOKEN.txt` に保管（リポジトリには入れない）
  - `data/net.json` の `baseUrl` 設定済み
- M6：Windows 書き出し（`build/windows/`）、別フォルダからの起動、設定の保存・再読込、画質 3 段階の粒子倍率（1.0／0.4／0.15）を確認
- テスト：Godot 479 件・サーバー 34 件、失敗 0（テスト時に出ていた「Parse JSON failed」のログも解消）

## 残タスク（人の目と手で確認するもの）
- [ ] `build\windows\TrinitySiege.exe` を起動し、ホーム → デッキ → 5 ラウンド → 最終結果まで実際に 1 試合遊ぶ
- [ ] パッド（Xbox 系）でホームから 1 試合を操作できる
- [ ] チャレンジ（S11）で表示名を登録 → 挑戦 → 勝利時に送信 → ランキングに載る、を本番サーバーで 1 回通す
- [ ] 翌週月曜 0:00（JST）の週替わりで、1 位が新チャンピオンになることを確認

## 運用メモ（Cloudflare）
- 同じアカウントにアルカナ系（arcana-web / arcana-battle / arcana-ranking）が並んでいるが、Workers・D1 は無料枠内で並行稼働できるので残している
- 課金の可能性があるのは R2（`arcana-web` バケット約 9.3GB、無料枠 10GB）。超えそうなら中身を整理するか削除する（削除すると元に戻せない）

## 便利なコマンド
- Godot は必ず `tools/godot_run.ps1` 経由で実行（スクリプトエラー時に止まらないよう時間制限付き）
- 書き出し：`powershell -NoProfile -File tools\godot_run.ps1 -Timeout 400 -ExportRelease "Windows Desktop" -ExportPath build/windows/TrinitySiege.exe`
- 画面の撮影：`powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 90 -Script res://tools/capture_screen.gd -UserArgs "--screen s01 --out .cache/shots/s01.png --wait 90 --size 1280x800"`（S05〜S09 は `--setup normal_match` を付ける）
- データ再生成（CSV 変更後）：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/build_data.gd -Timeout 60`
- 自動対戦：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/autobattle.gd -Timeout 5400 -UserArgs "--n 10000 --seed 2 --workers 6 --out .cache/ab_final"`
- サーバー：テスト `cd server; npm test`、公開 `cd server; npm run deploy`（ルールを変えたら必ず再公開）
