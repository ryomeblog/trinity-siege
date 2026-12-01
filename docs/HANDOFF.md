# 引き継ぎ・残タスク（2026-11-30）

仕様は `docs/DESIGN.md`、画面は `docs/UI_SPEC.md`、作業手順は `CLAUDE.md`。
デザイン方針は `docs/DESIGN_REVIEW_CR.md`・`docs/BATTLE_REVIEW_CR_2.md`・`docs/BATTLE_REVIEW_CR_3.md`・`docs/MOTION_REVIEW_CR.md`。
引き継ぎ時点のベースは `94034c9`（3D ユニット・占有マス・押し合い）。

## 未着手タスク（2026-12-01）

- [x] 配置画面（S06）の「LAST ROUND」に、第1ラウンドから敵の公開デッキ5枚を赤枠で表示。クリック・パッドの A で「敵のデッキ」と明記したキャラ情報を開く。第2ラウンド以降は下段に前ラウンドの勝敗・配置図・要約・リプレイリンクを表示。
  - インポート成功。全テスト 526 checks、0 failures。S06 のフォーカス検査は警告なし。パッド入力を再現し、敵札の選択で配置数・残りコストが変わらないことを確認。
  - R1・R2 を 1920×1080 と 1280×800 で撮影・目視確認（`.cache/shots/enemy_deck_r{1,2}_{1920x1080,1280x800}.png`）。敵の詳細は `.cache/shots/enemy_deck_detail.png`。

## 2026-12-01 の追加（Claude）

- 称号：紋章 7 種（codex、`assets/ui/titles/`）・獲得バナー（`autoload/toast.gd` の `title_banner`、板は codex の `assets/ui/title_banner.png`）。称号タブは獲得日をやめ、未獲得も名前と「獲得条件」を表示。
- 表記：塔→タワーに統一（S02・S08・S09・S12・決着理由）。「相手」→「敵」（S05・S06・S09・S12）。S05 の「敵の編成」→「敵のデッキ」。カード・集計・ランキングの名前は略称をやめて正式名（長い名前は略称の手前で 2 行）。
- カード詳細（S03・S06・S05 モーダル共通 `ui/unit_detail.gd`）：対象・射程・範囲の図と文字、得意・苦手・相性を削除。使い方リプレイ（`ui/unit_demo.gd`、布陣は `data/unit_demos.json`、シミュレータの `demo` モード）・範囲タイル（codex の `stat_area.png`）・相性の良いユニットのミニカード（`cards.csv` の `synergy_units`）。説明文は RichTextLabel（Label の折り返しの最小幅でパネルが押し広げられ、枠が欠けていた原因）。
- UI 崩れのテスト：`tests/layout_audit.gd`（はみ出し・押しつぶし・重なり・アンカーより押し広げ）と `tests/test_layout.gd`（全ユニットの詳細欄・モーダル・VS・バナー・主な画面）。
- S05：上のモード表記を削除、自分のデッキを左に追加、カードでキャラ情報のモーダル。
- S06：選択中のカードをもう一度クリック（同じ数字キー）で選択解除。カード名札の役割アイコンは削除（codex の検討：枠と重なり読めない）。役割アイコン 6 種は codex が作り直し。
- 戦闘ルール 4：射程内の対象を攻撃・回復中は進まず、対象が射程外へ出るか倒れるまで続ける。押し合いはルール 5 で敵・味方とも「止まっている相手は横へよけて抜ける」（交戦中の重さは廃止）。ヒーラーは回復相手が射程内でほかに負傷者がいなければ待機。押し合いの最悪めり込みは 66%（基準 70%、橋の出口で止まった味方の後ろの群れ）。押し合いと対象探索を軽くして最悪ケース 2.3 秒。

- トレーニング（S13、`scenes/s13_training/`）：VS 画面の構図。リーダー → S02、デッキ → S03（`training_side` で陣営だけ編集）。S06 は左のタブで自分／敵を切り替え（カメラ反転、コスト制限なし）、S07 で戦闘、S08 から S13 へ戻る。`MatchFlow.start_training`／`training_state()`、`MatchController.budget()` はトレーニングで 999。テスト `match_training`・`layout_training_s06`。
- クラス（cards.csv `unit_class`）とクラスアイコン（codex）。ルール 4 改：敵の押し抜け（片方だけ動いていれば横へよけて抜ける）。

## Claude からの引き継ぎ分

1. 占有マスの変更：ナイト・ヒーラー・ウィザード・アーチャー 2×2、スライム 4×2（10 体を 5×2 の格子で均等配置）、アサシン 1×1（`docs/csv/characters.csv` → `tools/build_data.gd`）。同梱ラインナップも調整済み。
2. 押し合い：1 Tick 1 回・25% 過緩和（`core/battle/battle_simulator.gd` の `_separate`）。めり込みテストの基準は 60%。
3. バランス：アーチャー ATK 82。全ユニット 46.2〜54.3%（`docs/BALANCE.md` 末尾）。チャレンジ用フィクスチャ再生成済み（`server/test/fixtures/valid_win.json`）。
4. 戦闘中のユニット一覧（S07・S12）：DPS／被ダメージ／撃破／回復のタブ、HP バー、全滅でドクロ（`assets/ui/icons/state_dead_skull.png`）と退場時刻、退場フィード。集計は `view/battle/live_stats.gd`、表示は `ui/live_stats_panel.gd`、テスト `view_live_stats`。
5. 配置画面 S06 の右パネルを LAST ROUND／キャラ情報のタブに（手札クリックでキャラ情報へ）。
6. デッキ編成 S03：上をデッキ（大）、下を手持ちカード（8 枚表示・横スクロール）。「保存済みのデッキです」削除。

## Codex で完了した UI 作業（A）

- S03 と S06 のカード右下に、真鍮と濃紺のタイル画像だけで占有形状を表示。アサシンは 1×1、スライムは 4×2、ほかの 4 種は 2×2。タイルは image_gen で制作（`assets/ui/icons/footprint_cell.png`）。
- キャラ情報のステータスタイルは、同じ占有形状を拡大表示。S03 と S06 で右パネルの幅・高さと、射程図や 3 列のステータスを含む詳細欄を共通化。S06 の手札列を細くして盤面を左右パネルの間に配置。
- `docs/UI_SPEC.md` と `data/text/ja_s03.json`・`data/text/ja_s06.json` を更新。
- 1920×1080・1280×800 で S03 と S06 の両タブを撮影し目視確認。S06 はタブの切り替え、スライム選択、盤面クリックでの配置も両解像度で確認。確認画像は `.cache/shots/handoff_*.png`。

## 検証・ローカルコミット（B1・B3）

- Godot のインポートは終了コード 0。全テストは 522 checks、0 failures。`perf_worst` は 2411 ms（基準 2500 ms 未満）。
- `server` の `npm test` は 5 ファイル・34 件すべて成功。ローカルのルール版は `af501c500a66feb7`。
- 実行ログには Godot の証明書ストアの読み取りエラー、終了時のリソース警告、S11 のフォーカス警告が出た。
- ローカルコミットは保留。Codex の実行環境では `.git` が読み取り専用で、`git add` が `.git/index.lock` の作成時に `Permission denied` で終了した。変更は作業ツリーにあり、HEAD は `94034c9`。

## 残作業（オーナーまたは Claude）

1. Git に書き込める環境で確認済みの変更をローカルコミット。メッセージ末尾に `Co-Authored-By: Codex <noreply@openai.com>` を付ける。
2. サーバー更新（ルール版が変わったため必須）：`cd server; npm run deploy`。その後、今週のチャンピオン配置を新しい `data/lineups/master_01.json` に合わせる：
   `node -e "const d=require('../data/lineups/master_01.json');process.stdout.write(JSON.stringify({leaderId:d.leaderId,deck:d.deck,rounds:d.rounds}))"` の出力で `UPDATE weeks SET champion_lineup='...' WHERE status='open' AND champion_name='Trinity Siege';` を `npx wrangler d1 execute trinity-siege --remote --file <sql>` で実行。`/v1/challenge/current` の `rulesVersion` が `data` から計算した版と一致することを確認（`tools/autobattle.gd` の出力 `rulesVersion=` と同じ）。
3. 確認済みのコミットを `git push`。

## 未解決・弱いところ（次の候補）
- 退場時刻は「開始からの経過時間」。HUD のタイマーは残り時間なので表記を合わせるかはオーナー未回答。
- 使い方リプレイの布陣・カメラ距離は `data/unit_demos.json` で調整（オーナーの確認待ち）。相性の良いユニットの組み合わせは `cards.csv` の `synergy_units`（Claude の仮決め）。
- 敵スライムの色が暗い赤寄り。ダメージ数字が重なる場面がある。
- 3D ユニット（`assets/characters/<id>/model3d/*.glb`、codex が Blender で制作。`tools/blender/build_<id>.py`）を 100 体以上出したときの負荷は未計測。S06 のドラッグ中のゴーストは旧 2D 絵のまま。
- サドンデスまでもつれるラウンドが約 54%。

## 便利なコマンド
- Godot は必ず `tools/godot_run.ps1` 経由（直接起動しない）。
- 画面撮影：`powershell -NoProfile -File tools\godot_run.ps1 -Window -Timeout 120 -Script res://tools/capture_screen.gd -UserArgs "--screen s03 --out .cache/shots/x.png --wait 120 --size 1280x800"`（S05〜S09 は `--setup normal_match`）。戦闘のユニット指定は `tools/capture_units.gd --units guardian,wizard --out ... --wait 300`。
- データ再生成：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/build_data.gd -Timeout 60`
- 自動対戦：`powershell -NoProfile -File tools\godot_run.ps1 -Script res://tools/autobattle.gd -Timeout 3000 -UserArgs "--n 2000 --seed 19 --workers 6 --out .cache/ab_x"`
