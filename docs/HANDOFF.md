# 引き継ぎ（2026-11-29 時点）

Claude Code からの引き継ぎ。仕様の正は `docs/` の各設計書、作業手順は `CLAUDE.md` と `docs/IMPLEMENTATION_PLAN.md`。

## 完了（main に push 済み）
- M1 戦闘コア（`core/`）・テスト・自動対戦（`tools/autobattle.gd`、複数プロセス並列）
- M1b バランス調整（全ユニット 45〜55%、`docs/BALANCE.md`）
- M2 試合進行・ランク・相手選択・セーブ・リプレイ
- M3 戦闘描画（`view/battle/`）
- M4 全画面 S01〜S12（`scenes/`）、初回ガイド、称号、パッド操作
- M5 週次チャレンジのクライアント（`net/`、`scenes/common/challenge_*.gd`、S11）
- サーバー（`server/`、Cloudflare Workers 無料プラン＋D1。テスト 34 件。**未デプロイ**）
- テスト：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tests/run_tests.gd -Timeout 800` → 479 件・失敗 0

## 残りの作業
1. **M6 仕上げ・書き出し**（IMPLEMENTATION_PLAN §10 のチェックリスト）
   - `export_presets.cfg` の Windows Desktop で `build/windows/` に書き出し、別フォルダから起動して 1 試合完走
   - 設定の全項目が即時反映・再起動後も保持されること、品質 3 段階で粒子量が変わること
   - 1280×800（`--resolution 1280x800`）で全画面を確認（16:10 の切れ・重なりがないこと。まだ未確認）
2. ~~バランスの最終確認~~ **完了**：1 万試合で全ユニット 45〜55%（`docs/BALANCE.md`）
3. ~~設計書への追記~~ **完了**（`docs/IMPLEMENTATION_PLAN.md` §5.1/5.2/5.6 に反映済み）
   - カメラ fov 43 / pitch −49、ユニットのセル 4.4m・タワー約 1.35 倍（`view/battle/unit_view.gd`, `tower_view.gd` の定数）
   - 遠景はカメラの後ろの 2D レイヤー、VFX は `vfx_library.gd` のコード定義
   - これらを `docs/IMPLEMENTATION_PLAN.md` §5 に反映する
4. **小さな不具合**
   - ~~左上の「<」~~ **完了**（ワイプを開け終えた後の描画を修正）
   - ~~S12 からの自動検証報告~~ **完了**（`ChallengeVerifier.report_replay`、二重送信防止つき）
   - `user://save.json` の RP がスクリーンショット撮影で 20 になっている（開発用データ。必要なら 0 に戻す）
5. **サーバーの公開**（オーナーの判断で実施）：`docs/SERVER_SPEC.md` §15 の手順。`npx wrangler login` の再ログインが必要。公開後に `data/net.json` の `baseUrl` を設定

## 便利なコマンド
- Godot は必ず `tools/godot_run.ps1` 経由で実行（スクリプトエラー時に止まらないよう時間制限付き）
- 画面の撮影：`powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 90 -Script res://tools/capture_screen.gd -UserArgs "--screen s01 --out .cache/shots/s01.png --wait 90"`（S05〜S09 は `--setup normal_match` を付ける）
- データ再生成：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/build_data.gd -Timeout 60`
- 資材の確認：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/check_resources.gd`
