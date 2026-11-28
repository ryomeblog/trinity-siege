# Trinity Siege — 技術設計 v0.1

前提：Godot 4.7 / GDScript（型ヒント必須）/ Mobile レンダラー / Windows PC 先行。仕様は `DESIGN.md` v0.2。

## 1. 全体構成
```
┌────────────── Godot クライアント ──────────────┐
│ scenes/ (画面)  ─ 購読 ─▶ view/battle (描画・VFX) │
│      │ 呼び出し                 ▲ BattleEvent 列  │
│      ▼                          │                 │
│ core/match ──▶ core/battle (決定論シミュレーター)  │
│      │              ▲ 型付きデータ                │
│      ▼              │                             │
│ core/replay      core/data ◀── data/*.json        │
│      │                                            │
│ net/ (チャレンジのみ) ── HTTPS ──▶ CF Workers+D1   │
└───────────────────────────────────────────────────┘
```
- **core/ は Node・描画・物理エンジンに依存しない**（RefCounted のクラスだけ）。ヘッドレスのテストから直接呼べる。
- 画面は core の結果（イベント列）を描画するだけ。戦闘の判定に演出の時間を使わない。

## 2. ディレクトリ
| パス | 内容 |
|---|---|
| `core/battle/` | `BattleSimulator`, `BattleState`, `UnitState`, `TowerState`, `TargetSelector`, `DamageCalc`, `skills/*` |
| `core/match/` | `MatchController`（ラウンド進行・勝敗）, `LocalRating`, `LineupPicker` |
| `core/data/` | `GameData`（読み込み・検証・ハッシュ）, `UnitDef` などの型 |
| `core/replay/` | `BattleEvent`, `EventLog`（ハッシュ・JSON 化）, `ReplayModel` |
| `core/fixed/` | 固定小数点のヘルパー（座標、距離の二乗比較） |
| `view/battle/` | `BattleView`, `UnitView`, `TowerView`, `VfxLibrary`, `BattleCamera`, `DamageNumbers` |
| `scenes/<s01_home …>/` | 画面ごとのシーンとスクリプト |
| `ui/` | 共通 UI 部品（スラブボタン、パネル、遷移ワイプ）、Theme |
| `autoload/` | `App`（画面遷移・設定）, `SaveData`, `AudioBus`, `GameDataProvider` |
| `net/` | `ChallengeApi`（REST） |
| `data/` | `units.json`, `towers.json`, `leaders.json`（`docs/csv` から生成）, `rules.json`, `formations.json`, `lineups/*.json`, `text/ja.json` |
| `docs/csv/` | パラメータシートの正本（`characters.csv`, `cards.csv`, `schema.json`）。`csveditor/`（Electron）で編集 |
| `tests/` | ヘッドレステスト。`run_tests.gd` |
| `tools/` | 自動対戦（バランス測定）、データ検証、スプライトシート書き出し |
| `server/` | Cloudflare Workers（TypeScript）＋ D1 ＋ R2。チャレンジの受付・静的チェック・週替わり（`docs/SERVER_SPEC.md`） |

## 3. 決定論
- 座標・HP・時間はすべて整数（`int` = 64bit）。1 タイル = 1000。浮動小数点は描画側でだけ使う。
- 乱数はダメージの ±1% のみ。`core/fixed/xorshift32.gd`（独自実装、Godot の RNG に依存しない）。引く順番は「同じ Tick 内で攻撃元 ID 順 → 対象 ID 順」に固定。
- 平方根は使わず距離の二乗で比較する。
- 反復順は配列の添字順に固定（Dictionary の反復順に依存しない）。
- `rulesVersion` = `"<RULES_CODE_VERSION>-"` ＋ SHA-256（`units.json` + "\n" + `towers.json` + "\n" + `leaders.json` + "\n" + `rules.json` の**バイト列そのもの**）の先頭 16 桁。サーバーも同じ計算をする（`SERVER_SPEC.md` §9）。
- イベント列のハッシュ（SHA-256）を記録とテストに使う。同じ入力で 100 回一致、陣営入替で鏡映を確認する。

## 4. 戦闘イベント（描画・リプレイ・送信で共通）
```json
{"t":412,"k":"hit","s":"A3","tg":["B7","B8"],"v":[340,340],"p":[0,21450]}
```
| k | 意味 | 主な値 |
|---|---|---|
| spawn | 出現 | s, p |
| move | 移動（描画用に間引き：10 Tick ごと＋状態変化時） | s, p |
| atk | 攻撃開始（演出のきっかけ） | s, tg |
| hit | ダメージ適用 | s, tg, v |
| heal | 回復適用 | s, tg, v |
| tp_out / tp_in | 転移 | s, p |
| die | ユニット死亡 | s |
| tower_down | タワー破壊 | s |
| sudden | サドンデス開始 | — |
| end | 終了 | 勝者, 理由 |
- ID は「陣営 A/B ＋通し番号」。タワーは `A_T0`〜`A_T3`（左・中央・右・メイン）。

## 5. 週次チャレンジの不正チェック（サーバー、静的）
戦闘は再計算しない。送られた「入力＋イベント列」がルールと矛盾しないかを机上で確認する。

**送信内容**：`{week, championLineupId, rulesVersion, deck, rounds[5]: {placements, events[], result}, displayName}`

**チェック項目**（1 つでも失敗したら不正として拒否）
1. 形式：JSON スキーマ、`rulesVersion` が現行と一致、`championLineupId` が今週のもの、5 ラウンドそろっている。
2. 配置：デッキ 5 種がリーダーの使用可能ユニット内、各ラウンドのコスト上限、レーン・列の値域。チャンピオン側の配置がサーバー保存のものと完全一致。
3. 出現：`spawn` の数と種類が両陣営の配置と一致（スライムは 1 組 10 体）。
4. ダメージ値：各 `hit` の値が「攻撃元の ATK・属性」と「対象の耐性」から計算した基礎ダメージの **±1% の範囲内**（丸めを含めて下限 floor(基礎×0.99+0.5)、上限 floor(基礎×1.01+0.5)、最小 1）。タワーの攻撃も同様。さらに挑戦用シード（サーバー発行）が送信内容と一致すること。
5. 攻撃間隔：同じ攻撃元の `hit` の間隔が `intervalTicks` 以上（アサシンの奥義は 160 Tick 以上）。
6. 対象：攻撃元と対象が同じレーン（メインタワーは例外）。ナイトの対象は建物のみ。ヒーラーは回復のみ。
7. HP の収支：対象ごとの累積ダメージ − 回復で HP を追跡し、`die` / `tower_down` が HP ≤ 0 になった Tick と一致。HP ≤ 0 の後に行動していない。
8. 移動：連続する `move` の距離が「速度 × 経過 Tick」以下。転移は視認範囲内・クールダウン済み。
9. 勝敗：イベントから再集計した破壊数・メイン破壊・サドンデスの結果が申告の `result` と一致。チャレンジ全体の勝敗も一致。
10. 時間：各ラウンドの最終 Tick が 1800＋サドンデスの上限以内。

**限界（承知のうえで採用）**：イベントの「省略」（例：チャンピオン側の攻撃を記録から消す）は、静的チェックでは完全には検出できない。対策として、射程内に敵がいるのに攻撃しない時間が一定以上続くユニットを疑わしいと判定する「不作為チェック」を加える。それでも不正が目立つ場合は、サーバーでの再計算（Godot ヘッドレス）を後から追加できるよう、送信形式は再計算に必要な入力を含めておく。

## 6. 保存データ
- `user://save.json`：デッキ、ローカルレート、設定、チャレンジの残り回数のキャッシュ（正はサーバー）。
- `user://replays/*.json`：直近 50 試合の入力とハッシュ。
- 履歴には**自分の 5 ラウンド分の配置**を必ず残す（オーナーのプレイ履歴から防衛編成を作るため）。`tools/export_lineup.gd` で履歴の 1 試合を `data/lineups/*.json` 形式に書き出す。
- 破損時は既定値で起動し、壊れたファイルは `.bak` に退避。

## 7. ツール
- `tools/autobattle.gd`：防衛編成の総当たり・ランダム配置で N 試合を回し、ユニット別の勝率・コスト効率を CSV に出力。
- `tools/validate_data.gd`：データの整合性（参照切れ、値域、コスト）。
- `tools/bake_sprites.gd`：Skeleton2D のリグを SubViewport で描画し、スプライトシートに書き出す。

## 8. パフォーマンス予算（品質「高」：GTX 1060 程度で 60fps ／「軽量」：内蔵 GPU（Iris Xe 程度）で 30fps 以上）
- 60fps。ユニット最大 200 体（両陣営のスライム 100 体ずつ）。
- 粒子の同時発生上限：品質「高」1 万 / 「標準」4000 / 「軽量」1500。
- ユニットの描画は MultiMesh またはスプライトシート＋シェーダーでバッチ化を検討。
