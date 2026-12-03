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
| `core/match/` | `MatchController`（ラウンド進行・勝敗）, `RankPoints`, `LineupPicker` |
| `core/data/` | `GameData`（読み込み・検証・ハッシュ）, `UnitDef` などの型 |
| `core/replay/` | `BattleEvent`, `EventLog`（ハッシュ・JSON 化）, `ReplayModel` |
| `core/fixed/` | `Fx`（固定小数点・距離の二乗・シード導出）, `XorShift32` |
| `view/battle/` | `BattleView`, `UnitView`, `TowerView`, `VfxLibrary`, `BattleCamera`, `DamageNumbers` |
| `scenes/<s01_home …>/` | 画面ごとのシーンとスクリプト |
| `ui/` | 共通 UI 部品（スラブボタン、パネル、遷移ワイプ）、Theme |
| `autoload/` | `GameDataProvider`, `SaveData`, `Settings`, `AudioBus`, `App`（画面遷移）, `Achievements`, `Toast`, `InputHints`（API は `IMPLEMENTATION_PLAN.md` §2.6） |
| `net/` | `ChallengeApi`（REST） |
| `data/` | `units.json`, `towers.json`, `leaders.json`（`docs/csv` から生成）, `rules.json`, `achievements.json`, `net.json`, `lineups/*.json`, `text/ja.json`（M4 で作成） |
| `docs/csv/` | パラメータシートの正本（`characters.csv`, `cards.csv`, `schema.json`）。`csveditor/`（Electron）で編集 |
| `tests/` | ヘッドレステスト。`run_tests.gd` |
| `tools/` | `build_data.gd`, `check_resources.gd`, `autobattle.gd`, `export_lineup.gd`, `export_challenge_fixture.gd`, `unit_preview.gd`, `capture_units.gd`, `art/`・`audio/`（資材生成スクリプト） |
| `server/` | Cloudflare Workers（TypeScript）＋ D1（無料プラン）。チャレンジの受付・軽量チェック・検証報告・週替わり（`docs/SERVER_SPEC.md`） |

## 3. 決定論
- 座標・HP・時間はすべて整数（`int` = 64bit）。1 タイル = 1000。浮動小数点は描画側でだけ使う。
- 乱数はダメージの ±1% のみ。`core/fixed/xorshift32.gd`（独自実装、Godot の RNG に依存しない）。引く順番は「同じ Tick 内で攻撃元 ID 順 → 対象 ID 順」に固定。
- 平方根は使わず距離の二乗で比較する。
- 反復順は配列の添字順に固定（Dictionary の反復順に依存しない）。
- `rulesVersion` = `"<RULES_CODE_VERSION>-"` ＋ SHA-256（`units.json` + "\n" + `towers.json` + "\n" + `leaders.json` + "\n" + `rules.json` の**バイト列そのもの**）の先頭 16 桁。サーバーも同じ計算をする（`SERVER_SPEC.md` §9）。
- イベント列のハッシュ（SHA-256）を記録とテストに使う。計算方法は `IMPLEMENTATION_PLAN.md` §2.5（`EventLog.hash`）。同じ入力で 100 回一致、陣営入替で鏡映を確認する。
- ラウンドのシード = `Fx.hash_seed(試合シード, ラウンド番号)`（式は `IMPLEMENTATION_PLAN.md` §2.1）。

## 4. 戦闘イベント（描画・リプレイ・ハッシュで共通。サーバーには送らない）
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
| end | 終了 | `v:[勝者 0/1/-1]`, `r:理由`（main/towers/sudden/draw） |
- 奥義の hit には `"sk":1` を付ける。
- ID は「陣営 A/B ＋通し番号」（A = side 0 = 自分・挑戦者、B = side 1）。スライムは 1 配置で連続 10 個。タワーは `A_T0`〜`A_T3`（左・中央・右・メイン）。

## 5. 週次チャレンジの不正対策（無料プラン版）
サーバーは Cloudflare Workers の無料プラン（1 リクエスト CPU 10ms）で動かすため、戦闘の再計算やイベント列の検査はしない。詳細は `SERVER_SPEC.md` §6。
- **送信内容**：各ラウンドの自分の配置と結果要約（`winner, reason, destroyed, towerHp, ticks, eventsHash`）をラウンドごとに報告し、5R 後に確定する。イベント列は送らない。
- **軽量チェック**（サーバー）：形式、ルール版・デッキ、配置（デッキ内・コスト上限・値域）、結果要約の妥当性（HP の値域、破壊数と HP の整合、勝敗理由と破壊数の関係）、5R の勝敗。
- **再計算による報告**：試合シードはサーバーが発行し、チャンピオンの配置はサーバーが持つので、記録の入力は改ざんできない。S11 を開いたクライアントはランキング上位 3 件を裏で再計算し、S12 で再生したときも再計算して、要約の一致・不一致を報告する。別々の 2 人が不一致を報告した記録は除外（`suspect`）。
- **前提**：決定論（§3）が崩れると誤検出になる。`tests` で「サーバーのフィクスチャの入力を再計算すると要約が一致する」ことを常に確認する。

## 6. 保存データ
- `user://save.json` 1 ファイル：デッキ、RP、設定、称号、チャレンジ（セーブ ID・トークン・残り回数のキャッシュ）、履歴（直近 50 試合の入力・要約・ハッシュ。お気に入りは `favorite: true` で別枠）。形は `IMPLEMENTATION_PLAN.md` §6.2。書き込みは一時ファイル→リネーム。
- 履歴には**自分の 5 ラウンド分の配置**を必ず残す（オーナーのプレイ履歴から防衛編成を作るため）。`tools/export_lineup.gd` で履歴の 1 試合を `data/lineups/*.json` 形式に書き出す。
- 破損時は既定値で起動し、壊れたファイルは `.bak` に退避。

## 7. ツール
- `tools/autobattle.gd`：防衛編成の総当たり・ランダム配置で N 試合を回し、ユニット別の勝率・コスト効率を CSV に出力。
- `tools/validate_data.gd`：データの整合性（参照切れ、値域、コスト）。
- ユニットの 3D 化（`tools/bake_sprites.gd` は作らない方針に変更）：`tools/art/extract_parts.py`（パーツ切り出し）・`tools/art/inflate_parts.py`（膨らませたメッシュとアトラス）・`tools/unit_preview.gd`＋`tools/art/rig_preview.py`（確認用 GIF）・`tools/capture_units.gd`（戦闘の確認）。描画は `view/battle/unit3d/`。

## 8. パフォーマンス予算（品質「高」：GTX 1060 程度で 60fps ／「軽量」：内蔵 GPU（Iris Xe 程度）で 30fps 以上）
- 60fps。ユニット最大 200 体（両陣営のスライム 100 体ずつ）。
- 粒子の同時発生上限：品質「高」1 万 / 「標準」4000 / 「軽量」1500。
- ユニットの描画は Sprite3D のプール（240 体）＋スプライトシート（`IMPLEMENTATION_PLAN.md` §5）。M3 の性能確認で目標を満たすこと。
