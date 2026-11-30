# Trinity Siege — 実装計画 v1.0

実装者がこの文書だけを見て、判断せずに手を動かせることを目的とする。
仕様の正は `DESIGN.md`（ルール）・`TECH_ARCH.md`（技術）・`UI_SPEC.md`（画面の状態と操作）・`docs/wireframes.html`（見た目）・`ART_DIRECTION.md`（演出）・`docs/csv/*`（数値）。本書と食い違う場合は上記が優先し、本書を直す。
サーバーは `SERVER_SPEC.md`（別紙）。本書ではエンドポイント名だけを参照する。

---

## 0. 決定済み前提（実装者が迷わないための既定値）

| 項目 | 決定 |
|---|---|
| エンジン | Godot 4.7 / GDScript（型ヒント必須）/ Mobile レンダラー / Windows x86_64 |
| 解像度 | 基準 1920×1080、`canvas_items` + `expand`。起動時はフルスクリーン、F11 でウィンドウ（1600×900、リサイズ・最大化可）と切替 |
| 戦闘の計算 | ラウンド開始時に **全 Tick を一括計算**（ヘッドレス、数 ms〜数十 ms）し、`BattleView` はイベント列を再生するだけ。リプレイも同じ再生器を使う |
| 陣営 | `side 0` = 自分（攻撃側・挑戦者）、`side 1` = 相手（同梱編成・チャンピオン）。自陣は画面手前 |
| 座標 | 論理：整数 1 タイル = 1000。world：1 タイル = 1.0 m。world.x = 論理 x / 1000、world.z = 16 − 論理 y / 1000（自陣メイン z=+16、敵メイン z=−16） |
| 乱数 | 戦闘は `core/fixed/xorshift32.gd` のみ（ダメージ ±1%）。試合シード＝通常：`Time.get_ticks_usec()` 由来の 32bit、チャレンジ：サーバー発行（`POST /v1/challenge/attempts` の `matchSeed`）。ラウンドのシード＝`Fx.hash_seed(試合シード, ラウンド番号 1〜5)` |
| 文字列 | すべて `data/text/ja.json`（キー→文字列）。日本語のみ |
| クライアント版 | `project.godot` の `application/config/version = "1.0.0"`（M5 で設定）。サーバーへ `X-TS-Client` で送る |
| 接続先 | `data/net.json`（`baseUrl` が空ならチャレンジはオフライン表示。デプロイ後に URL を記入） |
| 保存 | `user://save.json` 1 ファイル（§6.2 の形）。書き込みは一時ファイル→リネーム |
| 降参の詳細 | チャレンジには降参ボタンなし（途中終了しても回数は消費済み） |
| 敵ユニットの見た目 | 自軍と同じスプライト。敵は **手前向きシート（_front）**、自軍は **奥向きシート（_back）**。縁取り色で区別（自軍シアン #5FD3FF、敵クリムゾン #FF3D5E） |
| 敵タワーの見た目 | 同じ画像に `enemy_tint.gdshader`（色相 +160°、彩度 ×1.5、明度 ×0.92） |
| 配布 | Windows exe（1st は **Steam 連携なし**：GodotSteam・Steam 認証・Steam 実績は使わない）。Steam Deck で動くことは保証する（§7.3） |
| プレイヤー識別 | 初回起動時に UUID v4 を作り `user://save.json` の `challenge.saveId` に保存。チャレンジでは `SERVER_SPEC.md` の登録（`POST /v1/players`）でトークンを受け取り `challenge.token` に保存 |
| 称号（実績） | ゲーム内のみ（Steam とは連携しない）。12 種（§6.3）。獲得時にトースト、一覧は S12 履歴の「称号」タブ |
| 操作 | マウス＋キーボードとゲームパッド（Steam Deck 含む）の両対応。全画面をパッドだけで操作できる（§7.2） |
| 言語 | 日本語のみ |
| 初回ガイド | 最初の通常対戦だけ、S06 配置と S07 戦闘でツールチップ型のガイド（スキップ可）。`flags.guideDone` |
| 降参・RP | 降参は通常対戦のみ、敗北扱い（RP −80）。RP：勝 +150／引分 +20／負 −80（ビギナー帯は減らない） |
| ルミアの衣装 | スカートは **ミニ**（全身立ち絵は再生成で差し替え。ファイルパスは不変） |
| バランス調整 | Claude が自動対戦で数値を調整してよい。目標：各ユニットの採用時勝率 45〜55%。`docs/csv` を編集し、理由を `docs/BALANCE.md` に記録（§2.9・M1b） |
| スプライトシート | 現状は仮（`assets/characters/<id>/<id>_<front|back>.png` と同名 `.json`）。差し替え時もメタデータ形式は不変 |

---

## 1. マイルストーン

| # | 内容 | 完了条件（すべて満たす） | 証明するテスト |
|---|---|---|---|
| M1 | データ読み込み・戦闘コア（ヘッドレス） | §9 の T-DATA, T-BATTLE, T-DET が全て通る。`tools/autobattle.gd` が 1,000 試合を回し CSV を出す（実測：複数プロセス並列で 1,000 試合 約 3 分。GDScript はスレッドではロック競合で速くならないため、子プロセスに分割する） | `run_tests.gd` |
| M1b | バランス調整 | `tools/autobattle.gd` で 10,000 試合。各ユニットの採用時勝率が 45〜55%、どのラウンドでも 1 種だけの配置が勝率 70% を超えない。変更した数値と理由・前後の勝率を `docs/BALANCE.md` に記録し、`tools/build_data.gd` で JSON を再生成 | `autobattle` の集計 CSV ＋ `run_tests.gd`（同期テスト） |
| M2 | 試合進行・ランク・相手選択・セーブ | T-MATCH, T-RANK, T-LINEUP, T-SAVE が通る。ヘッドレスで「通常 1 試合」「チャレンジ 1 試合」を最後まで進められる | 同上 |
| M3 | 戦闘描画・VFX・音 | S07 で R5 スライム 100 体×2 陣営が「高」品質 60fps（GTX1060 相当）／「軽量」30fps（内蔵 GPU）。全イベントに演出・SE が対応（§5.6 表）。T-VIEW が通る | `run_tests.gd` + `tests/perf_battle.tscn` 計測 |
| M4 | 全画面 S01〜S12 | 各画面が `docs/wireframes.html` と同じ配置・素材・文言（スクリーンショット比較で目視一致）。UI_SPEC の状態・キー操作をすべて実装。ホーム→通常対戦→最終結果→ホームが通しで遊べる。パッド操作（§7.2）・初回ガイド（§7.1）・称号（§6.3）・1280×800 表示（§7.3）を満たす | `tests/smoke_ui.gd`（全画面遷移）＋スクショ |
| M5 | 週次チャレンジ（クライアント） | `SERVER_SPEC.md` の players / current / attempts / rounds complete / submit / ranking / replay / verify を呼び、S11 表示・挑戦（再開を含む）・ラウンド報告・勝利時確定・ランキング再生・自動検証ができる。オフライン時の表示（UI_SPEC S01/S11） | `tests/test_challenge_client.gd`（モックサーバー）＋ T-CHAL |
| M6 | 仕上げ・書き出し | Windows 書き出し（`build/windows/`）が起動〜1 試合完走。設定がすべて反映・保存される。品質 3 段階が効く | 手動チェックリスト §10 |

---

## 2. ディレクトリとファイル一覧

`class_name` はすべて PascalCase。`core/` は `RefCounted` のみ（Node を継承しない）。

### 2.1 core/fixed
| ファイル | class_name | 公開 API |
|---|---|---|
| `xorshift32.gd` | `XorShift32` | `func _init(seed: int)`、`func next_u32() -> int`、`func range_int(lo: int, hi: int) -> int`（両端含む） |
| `fx.gd` | `Fx` | `const ONE := 1000`、`static func from_tiles(t: float) -> int`（`roundi(t*1000)`）、`static func sec_to_ticks(s: float) -> int`（`roundi(s*20)`）、`static func speed_per_tick(tiles_per_sec: float) -> int`（`roundi(v*1000/20)`）、`static func dist2(ax: int, ay: int, bx: int, by: int) -> int`、`static func in_range(ax, ay, ar, bx, by, br, range) -> bool`（`dist2 <= (range+ar+br)^2`）、`static func hash_seed(match_seed: int, round_index: int) -> int`（`h = (match_seed ^ (round_index * 0x9E3779B9)) & 0xFFFFFFFF` に xorshift32 の 1 段（下記）を 3 回かけた値。0 なら 0x9E3779B9） |

xorshift32：`x ^= x << 13; x ^= x >> 17; x ^= x << 5;`（各段で `& 0xFFFFFFFF`）。seed 0 は 0x9E3779B9 に置換。

### 2.2 core/data
| ファイル | class_name | 責務・API |
|---|---|---|
| `unit_def.gd` | `UnitDef` | 型付き定義。フィールド（すべて int、距離は 1/1000 タイル、時間は Tick）：`id, cost, hp, atk, heal, damage_type(StringName &"phys"/&"magic"/&"none"), interval_ticks, speed, range, sight, radius, phys_resist, magic_resist, count, target_count, target_mode, skill_id, skill_atk, skill_cooldown_ticks, splash_radius, arrows, teleport_ticks, behind_offset, name, name_en` |
| `tower_def.gd` | `TowerDef` | `id, kind(&"side"/&"center"/&"main"), hp, atk, damage_type, interval_ticks, range, radius, target_count, splash_radius, name` |
| `leader_def.gd` | `LeaderDef` | `id, name, enabled, allowed_unit_ids: Array[StringName], side_tower_id, center_tower_id, main_tower_id` |
| `lineup_def.gd` | `LineupDef` | `id, name, band, leader_id, deck: Array[StringName], rounds: Array[Array]`（各要素 `Placement`） |
| `placement.gd` | `Placement` | `unit_id: StringName, lane: int(0..2), row: int(0=前,1=中,2=後)`。`func to_dict() -> Dictionary`、`static func from_dict(d) -> Placement` |
| `game_data.gd` | `GameData` | `static func load_default() -> GameData`（`res://data/units.json, towers.json, leaders.json, rules.json, lineups/*.json, text/ja.json`）、`func unit(id) -> UnitDef`、`func tower(id) -> TowerDef`、`func leader(id) -> LeaderDef`、`func lineups_in_band(band: StringName) -> Array[LineupDef]`、`func round_cost(i: int) -> int`、`func band_of(rp: int) -> StringName`、`func text(key: String) -> String`、`func validate() -> PackedStringArray`（参照切れ・コスト超過・値域）、`func rules_version() -> String`（TECH_ARCH §3・SERVER_SPEC §9：`"<RULES_CODE_VERSION>-"` ＋ `units.json` `towers.json` `leaders.json` `rules.json` のバイト列を `\n` で連結した SHA-256 の先頭 16 桁。`RULES_CODE_VERSION` は `core/battle/battle_simulator.gd` の定数、初期 1） |

`data/*.json` は `tools/build_data.gd` が `docs/csv` から生成済み。`data/text/ja.json` は M4 で作成（画面文言の全キー。§7 の各画面の文言をそのまま入れる）。

### 2.3 core/battle
| ファイル | class_name | 責務・API |
|---|---|---|
| `battle_input.gd` | `BattleInput` | `seed: int, round_index: int, leader_ids: Array[StringName](2), placements: Array[Array](2)`（各 `Placement`） |
| `unit_state.gd` | `UnitState` | `uid: String`（"A3" 等）, `side, def: UnitDef, lane, x, y`（絶対座標）, `hp, max_hp, target_uid, cd, skill_cd, tp_left, spawn_index, alive` |
| `tower_state.gd` | `TowerState` | `uid`（"A_T0".."A_T3"：左・中央・右・メイン）, `side, def, lane(-1=メイン), x, y, hp, cd, alive` |
| `battle_event.gd` | `BattleEvent` | TECH_ARCH §4 の `{t,k,s,tg,v,p}` と同形。`func to_dict() -> Dictionary` |
| `battle_result.gd` | `BattleResult` | `winner(0/1/-1), reason(&"main"/&"towers"/&"sudden"/&"draw"), destroyed: Array[int](2)`（`destroyed[s]` = 陣営 s が壊した相手タワー数）`, tower_hp: Array(2×4)`（`tower_hp[s]` = 陣営 s 自身の残 HP、T0..T3）`, ticks, events: Array[BattleEvent], events_hash: String, stats`（ダメージ・回復・撃破のユニット別集計、MVP 算出用） |
| `geometry.gd` | `BattleGeometry` | 配置座標と経路：`static func spawn_pos(side, lane, row, index_in_slot, sub_index) -> Vector2i`、`static func path(side, lane) -> Array[Vector2i]`、`static func clamp_to_corridor(side, lane, pos) -> Vector2i`、`static func mirror(pos) -> Vector2i`（y' = 32000 − y） |
| `target_selector.gd` | `TargetSelector` | `static func pick(sim, u: UnitState) -> String`（§3.3 の規則）、`static func tie_break(a, b, viewer_side) -> bool` |
| `damage_calc.gd` | `DamageCalc` | `static func base(atk, resist) -> int`、`static func roll(base: int, rng: XorShift32) -> int`（DESIGN §4.1） |
| `skills.gd` | `Skills` | `heal_lowest / splash / shadow_strike / triple_shot` の予約処理（§3.5） |
| `battle_simulator.gd` | `BattleSimulator` | `func _init(data: GameData)`、`func setup(input: BattleInput) -> void`、`func run() -> BattleResult`（終了まで）、`func step() -> bool`（1 Tick、終了で false。デバッグ用）、`var tick: int` |

### 2.4 core/match
| ファイル | class_name | API |
|---|---|---|
| `match_controller.gd` | `MatchController` | `func _init(data: GameData, mode: StringName, lineup: LineupDef, deck: Array[StringName], seed: int)`、`func current_round() -> int`、`func budget() -> int`、`func validate_placements(p: Array) -> PackedStringArray`（デッキ外・コスト超過・値域）、`func play_round(p: Array) -> BattleResult`、`func wins() -> Array[int]`、`func is_over() -> bool`（通常：どちらか 3 勝 or 5R、チャレンジ：5R 固定）、`func final_result() -> int`（0 勝ち／1 負け／-1 引分）、`func record() -> Dictionary`（§6.2 の history 要素）、`signal round_finished(result)` |
| `rank_points.gd` | `RankPoints` | `static func delta(rules: Dictionary, band: StringName, result: int) -> int`、`static func apply(rp: int, delta: int) -> int`（下限 0） |
| `lineup_picker.gd` | `LineupPicker` | `static func pick(data: GameData, rp: int, recent: Array[StringName], rng: RandomNumberGenerator) -> LineupDef`（自帯→1 つ下→1 つ上→全体、直近 3 戦を除外。除外で 0 件なら除外を無視） |

### 2.5 core/replay
| ファイル | class_name | API |
|---|---|---|
| `event_log.gd` | `EventLog` | `static func hash(events: Array[BattleEvent]) -> String`（各イベントを `JSON.stringify(to_dict(), "", true)` で連結した SHA-256 の hex）、`static func to_json(events) -> Array`、`static func from_json(a: Array) -> Array[BattleEvent]` |
| `replay_model.gd` | `ReplayModel` | イベント列から任意 Tick の状態（位置・HP・生存）を復元：`func _init(events, input)`、`func state_at(tick: int) -> Dictionary`、`func markers() -> Array`（tower_down の Tick と陣営）。ステップ＝10 Tick 単位 |

### 2.6 autoload（project.godot に登録。順序どおり）
| 名前 | ファイル | 責務・API |
|---|---|---|
| `GameDataProvider` | `autoload/game_data_provider.gd` | `var data: GameData`（起動時に `load_default()`。`validate()` が空でなければエラーダイアログを出して終了） |
| `SaveData` | `autoload/save_data.gd` | §6.2 の読み書き。`func load_or_default()`、`func save()`、`func add_history(rec: Dictionary)`（50 件超は古い順に削除）、`var d: Dictionary` |
| `Settings` | `autoload/settings.gd` | `SaveData.d.settings` を実機に反映：`func apply_all()`、`func set_value(key, v)`（即時反映＋保存） |
| `AudioBus` | `autoload/audio_bus.gd` | `func play_bgm(id: StringName, fade: float = 0.6)`、`func play_jingle(id)`（BGM を −12 dB ダック、終了で復帰）、`func play_se(id: StringName)`（id は `assets/audio/se/<id>.wav` のファイル名。同一 id 同時 4 まで。超過は最古を停止）。BGM の id は `assets/audio/bgm/<id>.ogg` のファイル名、`func set_layer(id, on: bool)`（`bgm_battle_sd` を `bgm_battle` に重ねる） |
| `App` | `autoload/app.gd` | 画面遷移：`func goto(screen: StringName, params: Dictionary = {})`（§4.3 のワイプ）、`func back()`、`var params: Dictionary`。画面 ID→シーン：`&"s01"` → `res://scenes/s01_home/s01_home.tscn` …（§7 の表） |
| `Achievements` | `autoload/achievements.gd` | `data/achievements.json` を読み、`func on_round_end(ctx: Dictionary)`、`func on_match_end(ctx: Dictionary)`、`func on_rank_changed(rp: int)`、`func on_challenge_champion()` で判定。新規獲得で `SaveData.d.achievements[id] = 日時` を保存し `signal unlocked(id)` → `Toast` を表示 |
| `Toast` | `autoload/toast.tscn` | 画面右上に 3.0s のトースト（称号アイコン＋「称号獲得：<名前>」、SE `result_stamp`）。複数は縦に積む |
| `InputHints` | `autoload/input_hints.gd` | 最後に使った入力（マウス／パッド）を記録し `signal device_changed(is_pad)`。各画面のボタンヒント（A/B/X/Y 表示）の出し分けに使う |
| `MCPGameBridge` | 既存 | 変更しない |

### 2.7 view/battle
| ファイル | 責務 |
|---|---|
| `battle_view.tscn/.gd`（`BattleView`） | `func play(result: BattleResult, input: BattleInput, speed: int)`、`func set_speed(s: int)`（1/2/4）、`func pause(on: bool)`、`signal finished`。イベントを Tick 時刻に合わせて各 View に配る |
| `arena.tscn` | 地面・レーン・川・橋・遠景・カメラ・ライト（§5.1） |
| `unit_view.tscn/.gd`（`UnitView`） | Sprite3D ＋ HP バー ＋ 縁取りシェーダー。`func apply(ev: BattleEvent)` |
| `tower_view.tscn/.gd`（`TowerView`） | Sprite3D（intact/damaged/ruin 切替：HP>50% / ≤50% / 破壊）＋ HP バー |
| `vfx/*.tscn` | §5.6 の表どおり。`VfxLibrary.spawn(id: StringName, pos: Vector3, params := {})` |
| `damage_numbers.gd`（`DamageNumbers`） | Label3D のプール（最大 24、超過は最古を再利用） |
| `battle_camera.gd` | §5.1 の固定カメラ＋画面揺れ（表示のみ） |
| `shaders/enemy_tint.gdshader`, `outline.gdshader`, `water.gdshader`, `hit_flash.gdshader` | §5.3 |

### 2.8 ui（共通部品、`ui/`）
| ファイル | 内容 |
|---|---|
| `theme/ts_theme.tres` | フォント 4 種（§4.1）、既定色、ボタン・パネル StyleBox |
| `slab_button.tscn/.gd`（`SlabButton`） | 平行四辺形ボタン。`@export var variant: StringName`（&"gold" / &"dark" / &"red"）、`@export var title_en, title_jp`。シェーダーで斜辺 26px を切る。押下で scale 0.96 + 金の閃光 0.12s |
| `panel.tscn`（`TsPanel`） | 対角 2 か所を 34px 切るパネル（シェーダー） |
| `card_view.tscn/.gd`（`CardView`） | カード（カード絵・コスト菱形・役割タグ・英字名・和名・HP/ATK・選択番号）。`func bind(card_id: StringName, state: StringName)` |
| `wipe.tscn/.gd`（`Wipe`） | 三角ワイプ：`func cover(dur := 0.15)` → 画面切替 → `func reveal(dur := 0.15)`（合計 0.30s、ease-out） |
| `magic_circle.tscn` | `assets/ui/magic_circle.svg` を回転（1 周 90s、逆回転版 140s） |
| `rank_badge.tscn` | `assets/ui/ranks/<band>.png` |

### 2.9 tools
| ファイル | 内容 |
|---|---|
| `tools/build_data.gd` | 既存（CSV → data/*.json） |
| `tools/check_resources.gd` | 既存（資材の有無） |
| `tools/autobattle.gd` | `-- --n 10000 --seed 1 --out .cache/autobattle`。対戦の作り方：各ラウンドで、両陣営ともデッキ 5 種（6 種からランダム）・コスト満額まで `[ユニット, レーン, 列]` をランダムに置く（シード固定の `RandomNumberGenerator`）。加えて同梱編成どうしの総当たり。出力：① `rounds.csv`（`id, round, deck_a, deck_b, placements_a, placements_b, winner, reason, ticks`）② `units.csv`（ユニットごと：採用ラウンド数・採用時勝率・コストあたり与ダメ・生存率）③ `summary.txt`（勝率表と 45〜55% の外にあるユニット） |
| バランス調整の手順（M1b） | 1. autobattle 10,000 試合 → 2. `units.csv` で 45〜55% の外にあるユニットを 1 種ずつ選ぶ → 3. `docs/csv/characters.csv` の HP・攻撃・間隔・射程のどれか 1 つを ±5〜15% 変更（タワーは全ユニットへの影響が大きいので最後） → 4. `tools/build_data.gd` → 5. 再実行。全ユニットが範囲内になるまで繰り返す。変更ごとに `docs/BALANCE.md` に「日付・対象・変更前→後・理由・前後の勝率」を 1 行追加。テスト（T-BATTLE 等）が数値に依存する場合はテスト側を定義データから計算するように書く |
| `tools/export_challenge_fixture.gd` | `SERVER_SPEC.md` §14 のフィクスチャ出力（固定シードで master_01 と 5R 対戦し、勝つ配置の要約と replay JSON を `server/test/fixtures/valid_win.json` に書く）。M5 で作成 |
| `tools/export_lineup.gd` | `-- --history-index 0 --id silver_01 --band silver --name "<名前>"` で `user://save.json` の履歴 1 件を `data/lineups/<id>.json` に書き出す（自分の 5 ラウンド配置。チャレンジ以外で 3 勝決着の場合、未実施ラウンドは最後の配置を複製） |
| 3D ユニット（旧 `tools/bake_sprites.gd` の代わり） | ① codex で戦闘用パーツ画（表 `<id>_parts_battle_front.png`・裏 `_back.png`、同じ並び）② `python -I tools/art/extract_parts.py --import <id>` で透過化 → rig.json の `images`（シート座標の 1 点で成分を指定）を書いて `extract_parts.py <id>` で 1 パーツずつ切り出す（`rig/`、.gdignore）③ rig.json の `model`（関節 `bones`・脚の `ik`・揺れもの `springs`・パーツの `pivot/at/rot/scale/z/thick`）を書き、`inflate_parts.py <id>` で膨らませたメッシュとアトラスを作る ④ モーションは `view/battle/unit3d/unit_motions.gd`（キー＋補間、impact＝打撃のコマ）⑤ 確認：`tools/unit_preview.gd`（-Window、連番 PNG）→ `tools/art/rig_preview.py <id>`（GIF とコマ並べを `.cache/rig_preview/`）、戦闘の確認は `tools/capture_units.gd` |

---

## 3. 戦闘コアの実装詳細（DESIGN §3〜§4 の実装手順）

### 3.1 座標と配置
- 自陣（side 0）：メイン (0, 0)、レーン塔 (−6000, 5000) / (0, 5000) / (6000, 5000)。side 1 は y を鏡映。
- 配置行 y：前 12000、中 10000、後 8000（side 0）。x はレーン中心。
- 同じ枠に複数の召喚組：枠内 n 番目の組は x を `[0, −1200, +1200, −600, +600]`（6 組目以降は繰り返し）、y を `−400 × floor(n/5)` ずらす。
- スライム 10 体：5×2 の格子。体ごとの相対位置 x = `(i%5 − 2) × 500`、y = `(i/5) × −500`。
- 出現は全員 Tick 0。`spawn` イベントを配置順（side 0 の配置配列順 → side 1）で出す。

### 3.2 Tick の処理（DESIGN §4.2 の順）
1. スナップショット：全ユニット・タワーの位置と HP をコピー（以降の判断はコピーを見る）。
2. 対象：生存ユニットごとに `TargetSelector.pick`（現在の対象が生存・視認内なら維持）。
3. 移動・転移：§3.4。
4. 予約：クールダウン 0 かつ射程内なら攻撃／回復／スキルを予約（`cd = interval_ticks` をセット）。タワーも同様。
5. 適用：予約を「攻撃元 uid 昇順 → 対象 uid 昇順」に並べ、乱数を引いてダメージを確定し、対象ごとに合算して同時に減算／回復（上限 max_hp）。
6. 死亡・破壊：hp ≤ 0 → `die` / `tower_down`。
7. 勝敗判定（§3.6）。
8. イベント：`atk`（予約時）、`hit`/`heal`（適用時）、`move`（10 Tick ごと＋移動開始・停止時）を記録。

### 3.3 対象の選び方
- 優先順位は DESIGN §4.3 の表。距離比較は `Fx.dist2`。
- 同距離のタイブレーク：比較する側（viewer_side）基準で鏡映した座標の x が小さい方 → 召喚内番号 → uid 文字列。
- レーン塔生存中は、そのレーンのユニットはメインを対象にできない。メインタワーは全レーンのユニットを対象にできる。
- タワーの対象：射程内（半径込み）で最寄りの敵ユニット。建物は狙わない。

### 3.4 移動・衝突
- 経路：side 0 の左レーンなら `[(−6000, y), (−6000, 27000), (0, 32000)]`。中央は `[(0,y),(0,27000),(0,32000)]`。side 1 は鏡映。
- 対象が建物：経路に沿って前進。対象がユニット：対象へ直進（経路回廊＝経路から半幅 2000 の内側にクランプ）。
- 1 Tick の移動量 = `speed`（ナイトが敵ユニットと接触中は `speed / 2`）。
- 敵ユニット同士：中心間距離が `r1 + r2` 未満にならない位置で停止（ナイトを除く）。味方同士は重なってよい。
- 建物：中心間距離が `r_unit + r_tower` 未満に入らない。

### 3.5 スキル
- **heal_lowest**：同レーン・射程内の負傷した味方のうち、HP 割合（`hp*1000/max_hp`）最小 → 距離 → uid。対象なし：同レーンで最も前（自陣基準 y 最大）の味方の 1500 後方へ移動。味方がいなければ停止。
- **splash**：主対象中心・半径 `splash_radius` 内の同レーンの敵ユニット全員に `atk`。主対象が建物ならその建物にも `atk`。
- **shadow_strike**：`skill_cd == 0` かつ視認内に敵ユニット → 対象の背後（対象から見て自陣と反対側）`behind_offset` に、回廊内にクランプして転移。`teleport_ticks` の間は対象外（`tp_left`）。転移完了 Tick に `skill_atk` を予約、`skill_cd = skill_cooldown_ticks`。`tp_out`（開始）・`tp_in`（完了）を記録。
- **triple_shot**：射程内の敵ユニットを距離順に最大 3 体：3 体→1/1/1、2 体→2/1、1 体→3。0 体なら建物に 3 本。矢ごとに乱数を引く。

### 3.6 終了
DESIGN §4.6 どおり。サドンデス中は 20 Tick ごとに残存全タワーへ 100（乱数なし）。サドンデスは開始から 1000 Tick 以内に終わり、1 ラウンドは最長 2800 Tick（サーバーの C3 と同じ上限）。

---

## 4. 見た目の共通規約

### 4.1 フォント（`assets/fonts/`）
| 用途 | ファイル | 既定サイズ |
|---|---|---|
| ロゴ・VICTORY | Cinzel-Variable.ttf（weight 800） | 46 / 190 |
| 英字見出し・数値 | Oswald-Variable.ttf（700、斜体は `FontVariation` で `embolden 0`, `transform` skew −0.2） | 20〜132 |
| 和文見出し | DelaGothicOne-Regular.ttf | 18〜48 |
| 本文 | ZenKakuGothicNew-Regular / Bold | 18〜22（最小 18、§7.3） |

### 4.2 色（`ui/theme/colors.gd` に定数）
Ink #05080F／Navy #0B1222／Gold #E8C77A／Light #FFF1C9／Ally #5FD3FF／Enemy #FF3D5E／Magic #9B7BFF／Heal #6FE3A8／Text #F4F1EA。

### 4.3 動き（ART_DIRECTION §6）
| 対象 | 値 |
|---|---|
| 画面遷移 | 三角ワイプ 0.30s（覆う 0.15s + 開く 0.15s、ease-out） |
| ボタン押下 | scale 0.96（0.06s）→ 1.0、金の閃光 0.12s |
| ラウンド開始 | 斜めの帯 0.35s → 「ROUND n」0.55s → 角笛（`round_horn`） |
| カットイン | 0.6s（設定でオフ可）。アサシン奥義・ラウンド勝利のみ |
| 塔の破壊 | ヒットストップ 0.08s → 0.3s のスロー（再生速度 ×0.4） |
| メイン破壊 | 閃光 0.2s → 放射光 1.0s → 結果へ（決着演出 合計 1.5s） |
| 魔法陣（背景） | 1 周 90s（逆回転版 140s） |

---

## 5. 戦闘描画（view/battle）

### 5.1 シーン構成と定数（2026-11-29 戦闘ビジュアル刷新。方針は `DESIGN_REVIEW_CR.md` §3）
```
BattleView (Node3D)
 ├ WorldEnvironment   glow: on（intensity 0.9 / strength 1.05 / bloom 0.04 / hdr_threshold 1.0 / screen）、背景色 #05080F
 │                    環境光：色 #7E8DAA × 0.55（BattleArena.apply_ambient）
 ├ Camera3D           BattleCamera：水平から 55° 見下ろし、縦 FOV 26°（keep_height）。距離と注視点は計算で決める（fit）：
 │                    手前の外壁の下端〜奥のメイン塔の HP バーが画面高の 約 92%（BATTLE_REVIEW_CR_3 #8）。
 │                    1934×1119 の実測：川付近の盤面幅（外壁込み）31.3%、奥の HP バーは上端から 50px。
 │                    S06・S07・S12 で同じ投影・位置（S07 の横ずらし・S12 の fov 変更は廃止。HUD は盤面の外に置く。
 │                    S06 は手札を盤面の左に 2 列、前ラウンドの情報・配置一覧・残りコスト・確定を右に置き、自陣の塔まで見せる）
 ├ Arena（BattleArena。見た目はすべて codex 画像、コードは配置だけ）
 │  ├ KeyLight  DirectionalLight3D：象牙白 #FFF1DC × 0.95、(−58°, −32°)、影あり（品質で解像度と柔らかさを切替）
 │  ├ Outer     一段低い外周（y = −1.4）、outer_ground.gdshader（奥 z −22〜−40 で透明になり遠景へ溶ける）
 │  ├ Ground    20×36、arena_ground.gdshader（ground_soil を 2 スケールで重ね noise_tile でムラ。光を受ける）
 │  ├ Wall×4    外壁の上面（border_stone を辺に沿って繰り返し）＋側面（y −1.4〜0.35）
 │  ├ Path      path_strip の帯：塔→橋 3 本（幅 2.6）＋メイン→左右の塔（幅 1.5）。陣営で鏡映
 │  ├ River     20×4（z −2〜+2）、water.gdshader（water_deep を 2 層逆向きに流す）、両岸に riverbank
 │  ├ Bridge×3  x = −6 / 0 / +6、bridge_1/2/3（一条・二条・三条の刻印＝左・中央・右）、5.6×7.9 の平面（床は幅約 3m）、
 │  │           アルファ切り抜きの不透明パス（ユニットの足元を隠さない）
 │  ├ Props     外壁の外に旗（陣営色に染める）・石灯籠・欠けた欄干（少なめ）
 │  └ Motes     漂う光の粒（品質倍率）。サドンデスで火の粉の色
 ├ Towers  TowerView×8（台座 tower_base＋本体＋可動部品＋光輪＋HP バー＋損傷時の火の粉と煙）
 ├ Units   UnitView（ユニットの描画は 3D 化の担当が所有。ここでは位置・イベントの受け口だけを使う）
 ├ Vfx     VfxLibrary
 └ HUD (CanvasLayer) … S07 の 2D 部分
```
- 遠景は `BattleViewport.make_backdrop()` の 2D レイヤー（`assets/arena/field/backdrop.png`、霞で後退させた夕暮れの城）。
- 光：床・道・橋・外壁は光を受ける（3D のユニットの影が落ちる）。川・塔・VFX は unshaded。影は品質 high 4096 / soft low、standard 2048 / soft very low、low 1024 / hard（`BattleArena.configure`）。
- 色（BATTLE_REVIEW_CR_3 #9）：床の中間調 #505766 前後（実測 #565863 → 明るさ 5.4・青灰へ 90% 寄せ）、橋の主要面 #75818A 前後（実測 #748182）、外周の岩肌の細部コントラスト −30%。
- 明るさの目標（BATTLE_REVIEW_CR_2、グレースケール 0–255。`tools/art/lum_probe.py` で静止画を測る）：外周 20–32、川 36–48、地面 55–68（青灰、模様のコントラストは半分）、道 85–105（目地のコントラスト 0.5）、橋 110–125、塔の主要面 105–145。`BattleArena.LUM` で合わせた実測値：外周 24–27、川 約 38、地面 63、道 96、橋 121、塔 103–122。
- 橋は道幅の 1.12 倍（床 約 2.9m）、両端に敷居（`bridge_sill`）、両脇の水面に影（`bridge_shadow`）。漂う光の粒は 18 個（品質倍率）。
- 塔・小物の Y 軸ビルボードは、見下ろし角で縦に縮む分を `0.85 / cos(65°)` 倍に伸ばす。
- 描画順：外周 < 床 < 道 < 川・岸 < 橋（不透明）< 塔の台座 < 塔・ユニット < VFX（加算）< ダメージ数字（`no_depth_test`）< HUD。

### 5.2 タワー（TowerView）
- 画像は `assets/towers/lumia/`。黒いシルエットで種類が分かる 3 種（DESIGN_REVIEW_CR §3「タワー3種と破壊」）：

| 種別 | 本体（高さ m、Y 補正 1.3） | 可動部品（`CORE`） | 攻撃のリズム |
|---|---|---|---|
| サイド | 細い石柱 5.0 | 片持ちの照準器 `side_sight`（標的の左右へ向き直り、撃つと反動で引く） | 溜め 3 Tick → 単発の光弾（3 Tick 飛ぶ） |
| 中央 | 低い二重環（外壁と一段高い内壁の太鼓形）3.0 | 大きな三連アームの回転機構 `center_rotor`（1 発ごとに 120° 送る） | 溜め 2 Tick → 短い間隔の光弾 |
| メイン | 低く広い城塞 4.6 | 浮遊する三角炉心 `core_main`（3 段階で点灯し、浮遊） | 溜め 5 Tick → 炉心から標的への光線＋天からの光柱＋足元の陣 |
- 敵味方は同じ絵。`tower_sprite.gdshader` の `enemy` で結晶（シアン系）だけを薔薇朱 #FA7891 に、紺のエナメルを赤紫に寄せる。可動部品の光輪は陣営色（味方 #64D8F5／敵 #FA7891）。
- 状態：intact（HP > 50%）/ damaged（≤ 50%、炉心が明滅し火の粉と煙）/ ruin（低い瓦礫。ユニットを隠さない）。
- 崩壊（`collapse()`、1.15s）：亀裂から光（0〜0.3s、揺れ・炉心が膨らむ）→ 炉心が消え、本体が地面へ沈む（地面より下は描かない、0.3〜1.0s）→ 瓦礫が少し沈んだ所から現れる。破壊数は `tower_down` の瞬間（崩落の最初の衝撃）に更新。シーク時は `destroy()` で即座に瓦礫。

### 5.2b ユニット（UnitView）
- 3D モデル化の担当が所有（2026-11-29〜）。BattleView は `setup / clear_track / add_point / pos_at / moving_at / velocity_at / in_teleport / set_hp / hit_react / queue_attack / drop_in / die / set_dead_silent / set_tp_hidden / spawn_ghost / animate / tick / reset_fx / jitter / on_land / cam_sign` を使う。
- 位置は軌跡を Tick で補間した world 座標（1m = 1 タイル）。足元原点。
- 3D 表示（2026-11-30）：rig.json に `model` があるユニット（6 種すべて）は `view/battle/unit3d/` で描く。UnitRig＝ユニット種ごとの共有データ（パーツを 1 枚にまとめたスキンメッシュ・Skin・骨・`unit_motions.gd` を 30fps でサンプリングしたモーション。IK と揺れものは焼き込み済み）、UnitModel＝Skeleton3D＋MeshInstance3D（1 体 1 描画）。シェーダーは `unit_toon`（アルファで輪郭を切る・2 段陰影・陣営色リム・白飛び・分解）。
- 向きは移動・攻撃の方向へ体ごと回す（カメラ軸から ±0.7rad に制限）。カメラの俯角から縦の伸ばし（1/cos^0.7）と斜投影のずらし（0.75·tan）を求め、実寸の 1.35 倍で表示（`UnitModel.place`）。
- 攻撃：`UnitView.attack_lead(unit, special)` Tick 前に attack モーションを始め、モーションの `impact` のコマが hit の Tick に来る。歩きは `foot`（足の速さ px/s）と移動の速さから再生速度を決めて足を滑らせない。被弾で hit モーション、死亡は倒れるモーションの後に短く分解。
- rig.json が無いユニットは従来の Sprite3D＋シート（下の旧仕様）で描く。
- モーションの数値は `docs/MOTION_REVIEW_CR.md`（60fps 基準のコマ）に合わせる（2026-11-30）：ナイト攻撃 30F・命中 F12、ナイト歩き 36F／2 歩（骨盤の横移動・ねじり、遊脚 0.07H）、アーチャー 1 射 F13 発射（引き手が頬まで→2F で後ろへ跳ね、弓先 7°）、アサシン 22F・命中 F8（胸 28° ねじり→主腕 115°・踏み込み 0.12H、反対の短刀は 2〜3F 遅れ）、ウィザード詠唱 38F・放出 F20、スライム跳ね 32F（F4 離地・F11 頂点 0.14H・F21 着地、前進の 7 割を空中）。
- 被弾は軽（8F）・重（12F、威力 1.8 以上）の 2 段で、UnitRig の重ねがけ（root と脚を除く上半身に静止姿勢からの差分を足す）で再生し、歩き・攻撃の足と発射の姿勢を保つ。後ろから当たったら前へのける。死亡は 300ms（最初の 150ms で輪郭を崩す）、分解は 120〜280ms で消える。出現は着地で spawn（15F：0.85→1.05→1）、同時出現のピークを 0・2・4F ずらす。歩きの位相は個体ごとに 0〜25% ずらす。
- BATTLE_REVIEW_CR_3（2026-11-30）：`UnitView.view_pass()`（BattleView が毎フレーム 1 回呼ぶ）が、同じ陣営のモデルが前列の味方の胴を 35% 以上隠すとき隠している側を 70ms で不透明度 65% にし（`UnitModel.set_fade`、半透明版マテリアル）、重なった HP バーは前列（敵陣に近い方）を残す。HP バーは被弾後 600ms か残り 35% 以下。足元に陣営色の輪（常時）と接地影（不透明度 0.36）。陣営色の面：rig.json `model.team_hue`（色相・幅）と `parts[].team` のパーツで、その色相の画素を陣営色（#64D8F5 / #FA7891）に置き換える。兵種パーツ：`parts[].width_scale`（ナイトの盾 1.18・ウィザードの帽子 1.15）、ヒーラーの杖頭は `images` の `crop` で別パーツにして 1.2 倍、胴の金縁は `parts[].trim_dim` 0.25。スライムは `px_m` 0.0028（人型の約 55%）。陰影は影:日向 ≒ 1:1.6（`unit_toon` の shade_dark 0.3）。被弾：通常 4°・70ms、重（威力 1.3 以上）10°・125ms。
- 表示倍率は rig.json `model.display_scale`（ナイト・ウィザード 0.9、アーチャー・アサシン・ヒーラー 0.94）× `UnitModel.MODEL_SCALE`。HP バー（3D）は残り 50% 未満か被弾後 1.6 秒だけ出す。真横の頭＋胴の厚みは `python -I tools/art/side_ratio.py` で確認（目標：正面幅の 55〜65%）。

### 5.3 シェーダー（view/battle/shaders）
| ファイル | 用途 |
|---|---|
| `arena_ground` | 床（土のタイルを 2 スケールで重ねる、陣地の端を陣営色に、サドンデスで紅く沈む）。光を受ける |
| `outer_ground` | 外周（離れるほど暗く、奥は透明） |
| `water` | 川（水面テクスチャを 2 層逆向きに流し、明るい所を >1 にしてグロー） |
| `tower_sprite` | 塔・可動部品・小物：Y ビルボード、結晶だけの敵色化、`glow`（チャージ）、`crack`（崩壊の亀裂光）、`clip_y`（沈み込み）、`flip`・`spin`、布の陣営色（旗） |
| `vfx` / `vfx_dark` | 加算／通常合成のエフェクト。`energy`（>1 でグロー）、`core`（明るい所を白へ＝白熱した芯）。ビルボードは大きさを掛けてから回す |
| `unit_sprite` / `blob_shadow` | 2D シート時代のユニット用（rig.json が無いときの予備）／足元の丸影 |
| `unit_toon` | 3D ユニット：アトラスのアルファで輪郭を切る、2 段トゥーン陰影（主光源）、陣営色リム、`flash`・`dissolve`・`tint`（インスタンス値） |
| `hp_bar` | HP バー |

### 5.4 HP バー
ユニット：幅 = セル幅の 0.55、満タンのときは非表示。タワー：常時表示（サイド・中央 2.9m、メイン 4.3m）。色は自軍 #5FD3FF／敵 #FF6B86。数字より HP バーを主にする（DESIGN_REVIEW_CR「ダメージ表示」）。

### 5.5 ダメージ数字（Label3D、Oswald Bold Italic、輪郭 9px #080A17）
| 種類 | 色 | サイズ |
|---|---|---|
| 物理（象牙） | #FFF4E0 | 46 |
| 魔法 | #D3C2FF | 46 |
| 塔への物理 | #FFF4E0 | 54 |
| 回復（"+" 付き） | #8BF0BE | 44 |
| 奥義（shadow_strike） | #FFD36E | 74 |
| 大きな一撃（400 以上） | 金寄りに 55% 混ぜる | ×1.3 |
- （2026-11-29 改定、BATTLE_REVIEW_CR_2）通常の単発ヒットは数字を出さず、HP バーの減少と局所の明滅で伝える。
  出すのは 大きな一撃（1×・2× 250 以上、3× 300、4× 400）・回復・決定打（その Tick に倒れた／壊れた。金 #FFC861）・奥義。
- 大きさ（画面高 800px）：通常 約 19–22px（font 36）、決定打 約 28–30px（font 46）、奥義 font 50。対象の右斜め上に出す。
- 動き：0→1.55 倍（0.06s）→ 0.92 → 1.0（0.24s まで）、0.85s で 0.9m 弧を描いて上昇、最後 0.25s でフェード。大きな一撃は最初の 0.18s 小さく震える。
- 合算：同じ対象・同じ種類は 130ms 以内なら 1 つにまとめる（MOTION_REVIEW_CR：100〜150ms）。位置はユニットの頭の横（高さ 0.88H、横へ 0.2H＋0.45m）。近くにまだ出ている数字があれば 0.65m ずつ上へずらす（最大 3 段）。表示時間 0.7s。サドンデスの定量ダメージは数字を出さない（塔の紅の明滅と HP バーのみ）。
- HP バー（塔）：太さ 0.3m（800px で約 4.5px）、塔の最上部（可動部品を含む）の 0.35m 上、暗いトラック＋暗い枠。

### 5.6 VFX とイベントの対応（テクスチャは codex 生成の `assets/vfx/fx/`、色と明るさはシェーダー）
演出は `view/battle/vfx_library.gd`。（BATTLE_REVIEW_CR_3 対応）回復は #69DCA8 の足元パルス 1 回・150ms・最大径は画面上の全高の 0.55 倍・ピーク不透明度 35% と緑の上昇粒子、数字は同じ対象への 250ms 分をまとめ最大 HP の 10% 以上のときだけ。近接の着弾は暖色の火花。矢とサイド塔の弾は発射元から着弾先までの軌跡を実時間で残し（サイドは単発の長い軌跡、中央は短い 3 連）、着弾の芯は実時間 65ms。塔は発射の 2.4 Tick（1× で 120ms）前から砲口・結晶が光り、発射で 6° 反動。崩壊は 80ms の閃光 → 300ms で上部が落ちる → 落ち切った瞬間にリング・主要な破片 6〜7 個・煙、瓦礫はラウンド終了まで残る。破壊数は上部が落ち切った瞬間に更新。（MOTION_REVIEW_CR 対応）先読みは 14 Tick。遠隔は弓弦・杖先が離れるコマ（モーションの impact）を hit の Tick から弾の飛ぶ分（アーチャー 3 Tick、ウィザード 4 Tick）だけ前に置き、弾が hit の Tick に着く。発射と命中・着弾のコマには実時間 50ms の閃光（`release_flash` / `impact_flash`、再生速度で縮めない）。ウィザードは放出の 7F 前〜3F 前に杖先の光を直径 0.06H → 0.15H に育て、放出で消す。着地では足元に陣営色の輪（`spawn_land`）。回復の輪と柱は従来の 73%。スライムの影は跳ねの頂点で 25% 薄く（UnitView の影の部分）。FF 風の 4 層（閃光 starburst/flare → 本体 → 粒子 → 残光）。**先読み**：atk と hit は同じ Tick に起きるので、BattleView は atk を 8 Tick 先読みして溜め・発射を前倒しにし、打撃・着弾を hit の Tick に合わせる（表示のみ。HP の変化は hit の Tick）。

| VFX | 起点 | 主なテクスチャ | 色 | SE |
|---|---|---|---|---|
| spawn_circle | spawn（召喚組ごと） | faction_sigil（敵は 180° 回転）+ sigil_ring + sparkle | 陣営色 | ui_place |
| spawn_land | 着地（drop_in の終わり） | shock_ring + dust_puff | 白 | — |
| knight_slash | ナイトの hit | slash_heavy ×3（残像の弧）+ ground_crack + spark + starburst | 白金 | sw_knight_attack（atk） |
| assassin_slash | アサシン通常の hit | slash_heavy + spark | 紅 | sw_knight_attack |
| slime_hit | スライムの hit | splat + glow_dot | 水色 | sw_slime_attack |
| wizard_cast | atk の 6 Tick 前 | magic_circle（足元）+ sigil_ring + glow_dot | Magic | sw_wizard_cast |
| wizard_meteor | atk の 4 Tick 前 | arcane_orb（空から落ちる）+ 着弾範囲の予兆 magic_circle（直径 3.6m） | Magic | — |
| wizard_impact | ウィザードの hit | magic_circle（直径 3.6m＝半径 1.8）+ shock_ring + ground_crack + light_column + glow_dot | Magic | sw_wizard_impact |
| arrow | atk の 3 Tick 前から 3 本を少しずつずらす | arrow_bolt + sparkle | 白〜シアン | sw_arrow_shot |
| arrow_hit | アーチャーの hit | starburst + spark | シアン | sw_arrow_hit |
| heal_charge | atk の 3 Tick 前 | glow_dot（杖先）+ sigil_ring | Heal | — |
| heal_pillar | heal | heal_arc（ヒーラー→対象）+ light_column + light_pool + glow_dot + feather | Heal | sw_heal |
| assassin_tp | tp_out / tp_in（＋残像 2 枚） | mist（暗）+ mist（紅）+ spark | 紅 | sw_assassin_tp_out / _in |
| assassin_special | 奥義 hit（ヒットストップ 0.06s・揺れ・カットイン） | cross_slash ×2 + starburst + light_rays + ground_crack + light_shard | 金白＋紅 | sw_assassin_special + cutin_whoosh |
| unit_die | die | starburst + light_shard（陣営色）+ glow_dot + soul_wisp（昇る）+ dust_puff | 陣営色 | sw_unit_die |
| slime_pop | スライムの die | splat + glow_dot + soul_wisp | 水色 | sw_slime_pop |
| tower_charge | 塔の溜め（サイド・メイン） | glow_dot + sigil_ring（縮む） | 陣営色 | — |
| tower_shot | サイド・中央の発射 | arrow_bolt + glow_dot + starburst | 陣営色 | tw_shot_phys / tw_shot_magic |
| main_beam | メインの発射 | beam（炉心→標的）+ light_column（天から）+ magic_circle + light_shard | 金白 | tw_shot_magic |
| tower_hit | 塔への hit | starburst + spark（200 以上の一撃は debris も） | 白 | hit_tower |
| tower_collapse / main_collapse | tower_down（亀裂と揺れ 0.3s の後、沈み込みと同時に） | spark → starburst（白のピーク 約 100ms）+ shock_ring 1 本（台座径の 1.4 倍）+ 弱く短い light_column + ground_crack + debris + light_shard + smoke | 金白 | tw_collapse / main_collapse |
| sudden_death | sudden（中央の告知 0.75s、床と川が 1s だけ紅く脈打つ、以後は細い赤枠と漂う火の粉） | shock_ring（30m）+ light_rays | 紅 | sudden_death |
| sudden_strike | サドンデスの定量ダメージ（各塔へ） | 塔の紅の明滅 + 小さな spark | 紅 | — |
- 画面の揺れ（設定「揺れ」で倍率 0 / 0.5 / 1）：着地 0.1、ナイトの塔打撃 0.07、ウィザード 0.12、奥義 0.3、サドンデス 0.3、レーン塔崩壊 0.5、メイン崩壊 1.0。
- 結果へ進む前に、最後に崩れた塔の残骸と空いたレーンを 0.6s 見せる（崩壊の終わり＋スロー＋0.6s まで `finished` を待つ）。崩壊が始まるまで塔は崩れる前の絵のまま（HP 0 でも tower_down まで瓦礫にしない）。
- ヒットストップ：塔崩壊 0.08s（メイン 0.12s）＋ 0.3s のスロー（メイン 0.39s）、奥義 0.06s、ナイトの塔打撃 0.035s（0.6s 以内の連発なし、4× では無し）。
- 粒子の量は品質で倍率：高 1.0／標準 0.4／軽量 0.15。同時粒子の上限 1 万／4000／1500。
- 動きの確認は静止画ではなく連番で行う：`tools/godot_run.ps1 -Window -EngineArgs "--fixed-fps 30" -Script res://tools/capture_screen.gd -UserArgs "--screen s07 --setup normal_match --out .cache/motion/x.png --wait 120 --frames 30 --every 2"` → `python -I tools/art/motion_sheet.py .cache/motion/x`（GIF とコンタクトシート）。

### 5.7 音（AudioBus）
- バス：Master > BGM / SE / UI。初期音量：Master 80、BGM 70、SE 90（UI は SE と同じ値）。`linear_to_db(v / 100.0)`。
- 画面と BGM：S01 `bgm_title`、S02/S03/S10/S12 `bgm_deck`、S05 `bgm_vs`、S06 `bgm_place`、S07 `bgm_battle`、S08 勝ち `jgl_round_win` / 負け `jgl_round_lose`（BGM はダック）、S09 勝ち `bgm_victory` / 負け・引分 `bgm_defeat`、S11 `bgm_challenge`。
- 非アクティブ時ミュート（設定 `muteInactive`）。

---

## 6. データの形

### 6.1 イベント（TECH_ARCH §4 と同一）
`{"t":int,"k":String,"s":String,"tg":[String],"v":[int],"p":[x,y]}`。`k` ∈ spawn, move, atk, hit, heal, tp_out, tp_in, die, tower_down, sudden, end。`end` は `{"t","k":"end","v":[winner],"r":reason}`。奥義の hit は `"sk":1` を付ける。

### 6.2 user://save.json
```json
{
  "version": 1,
  "player": {"displayName": ""},
  "achievements": {"first_win": "2026-11-28T12:00:00+09:00"},
  "leaderId": "lumia",
  "deck": ["guardian", "healer", "wizard", "assassin", "archer"],
  "rank": {"rp": 0},
  "recentOpponents": ["beginner_01"],
  "settings": {"master": 80, "bgm": 70, "se": 90, "muteInactive": true,
               "windowMode": "fullscreen", "windowSize": [1600, 900], "vsync": true, "fpsCap": 60,
               "quality": "high", "cutin": true, "shake": "on", "damageNumbers": true, "defaultSpeed": 2},
  "flags": {"guideDone": false},
  "stats": {"wins": 0, "sweeps": 0, "suddenWins": 0, "winsByUnit": {"guardian": 0}},
  "challenge": {"saveId": "<uuid v4（初回起動時に生成）>", "token": "", "playerId": "", "week": "", "attemptsLeftCache": 5,
                "activeAttemptId": "", "pendingSubmit": null, "verifiedEntries": []},
  "history": [
    {"id": "<uuid>", "mode": "normal", "date": "2026-11-28T12:00:00+09:00",
     "lineupId": "silver_01", "opponentName": "…", "seed": 123456, "rulesVersion": "…",
     "leaderId": "lumia", "deck": ["…5"],
     "rounds": [
       {"index": 1, "placements": [{"unit": "guardian", "lane": 0, "row": 0}],
        "opponentPlacements": [{"unit": "slime", "lane": 1, "row": 1}],
        "result": "win", "reason": "towers", "destroyed": [2, 1],
        "towerHp": [[3052, 3052, 0, 4824], [0, 3052, 0, 4824]], "ticks": 1800, "eventsHash": "…"}
     ],
     "result": "win", "rpDelta": 150}
  ]
}
```
- history は新しい順、最大 50。リプレイは `seed + placements + rulesVersion` から再計算して再生（ハッシュが一致しない＝ルール版違いの場合は「再生できません（ルール版が異なります）」）。
- チャレンジの記録は `mode: "challenge"` で 5 ラウンド。`seed` はサーバーが発行した `matchSeed`。ラウンド報告・確定の送信に失敗したら `challenge.pendingSubmit` に `{attemptId, round, body}` を保持し、S09 と S11 で再送できる（週が終わったら破棄）。
- `index` はサーバーと同じく 1 始まり。`reason` は `main / towers / sudden / draw`、`winner` は送信時に `0→"A"（自分）, 1→"B", -1→"draw"` に変換する。
- `challenge.verifiedEntries`：自動検証で報告済みの entryId（同じ記録を何度も計算しない）。

### 6.3 称号（data/achievements.json）
形：`{"achievements": [{"id", "name", "desc", "icon", "trigger", "cond": {...}, "order"}]}`。`icon` は獲得済みが `assets/ui/title_badge.png`、未獲得が `assets/ui/title_badge_locked.png`（ランク到達系の称号は `assets/ui/ranks/<band>.png` を使う）。判定は `Achievements` が行う。

| id | 名前 | 条件（trigger / cond） |
|---|---|---|
| first_win | 初陣の勝利 | match_end / 通常対戦で初勝利 |
| sweep | 完全勝利 | match_end / 3—0 で勝利 |
| main_breaker | 王城陥落 | round_end / メイン破壊でラウンド勝利 |
| sudden_victor | 紙一重 | round_end / サドンデスでラウンド勝利 |
| rank_bronze | ブロンズ到達 | rank / RP ≥ 1000 |
| rank_silver | シルバー到達 | rank / RP ≥ 2001 |
| rank_gold | ゴールド到達 | rank / RP ≥ 3001 |
| rank_platinum | プラチナ到達 | rank / RP ≥ 4001 |
| rank_master | マスター到達 | rank / RP ≥ 5001 |
| all_units | 六芒の将 | match_end / 6 種すべてについて「そのユニットをデッキに入れて勝利」を達成（`stats.winsByUnit` が全種 ≥1） |
| challenger | 挑戦者 | match_end / チャレンジで初勝利（送信成功） |
| champion | 週の覇者 | challenge / 自分の編成が週の最強編成に選ばれた（`GET /v1/challenge/current` 応答の `champion.isMe` が true） |

- 表示場所：**S12 履歴・リプレイの 4 つ目のタブ「称号」**（12 枠のグリッド。未獲得は暗く「？」、獲得済みは名前・条件・獲得日）。
- 獲得時：`Toast`（右上 3.0s）。戦闘中（S07）は表示を保留し、S08 表示時に出す。

---

## 7. 画面（scenes/）

共通：各画面は `Control`（anchors full rect）。背景はグラデーション＋`dust`（星屑）＋必要に応じ `magic_circle`。左上の「戻る」は `SlabButton(dark)` + `back.svg`。英字大見出し（Oswald 64）＋和文小見出し（Dela 18、字間 0.4em）。

| ID | シーンパス | ノード構成（wireframes.html と同じ配置） | バインド | キー |
|---|---|---|---|---|
| S01 | `scenes/s01_home/s01_home.tscn` | Bg / MagicCircle / LeaderArt（`assets/leaders/<leaderId>/keyart.png`）/ Logo（emblem.svg + Cinzel）/ PlayerPlate（ランク章・名前・RP・設定）/ Menu（BATTLE gold、CHALLENGE dark+赤線、DECK、HISTORY、リーダー変更リンク）/ ChampionTicker / RulesVersion | SaveData.rank, deck, leaderId；チャレンジ情報（`current`、オフライン時「オフライン」） | Space＝BATTLE、Esc＝終了確認 |
| S02 | `s02_leader` | LeaderList（ルミア＋シルエット 4、COMING SOON は無効）/ KeyArt / Panel（肩書き・名前・紹介文・TOWERS 3 枚・UNITS 6 顔）/ DECIDE | GameData.leaders（enabled）、cards.description | Space＝決定、Esc＝戻る |
| S03 | `s03_deck` | CardGrid 3×2（CardView）/ DetailPanel（顔・英字名・和名・COST・説明・ステータス 8 項目・得意／苦手・組み合わせ）/ DeckBar（5 枠）/ SAVE | cards.csv 由来の文言、UnitDef | クリック＝選択、ホバー＝詳細、Space＝保存 |
| S05 | `s05_match` | 左右分割背景 / 自リーダー pose_vs / 相手 pose_vs（左右反転＋赤い光）/ VS / 名前・ランク / RivalDeck 5 / やめる・別の相手（通常のみ）/ BATTLE START | LineupPicker（通常）、current（チャレンジ） | Space＝開始、Esc＝やめる |
| S06 | `s06_placement` | 3D フィールド（SubViewport に Arena を共用、配置枠をクリック判定）/ 左パネル（ROUND、スコア、COST 宝石、LAST ROUND）/ 右パネル（DEPLOYED、全て外す）/ BATTLE / Hand 5 | MatchController.budget, validate_placements | 1〜5＝手札、右クリック＝外す、Space＝BATTLE（確認：配置 0 のとき） |
| S07 | `s07_battle` | BattleView（3D）/ 左上 HUD（ROUND n/5・残り時間・YOU/RIVAL スコア・破壊数）/ 右下 速度 1/2/4・一時停止 / CutIn 層 | BattleView.play | Esc＝一時停止メニュー（再開・速度・降参〔通常のみ〕）、1/2/4 キー＝速度 |
| S08 | `s08_round_result` | 斜め帯＋WIN/LOSE/DRAW / 決着理由 / ラウンド菱形 5 / Panel（TOWERS 4×2、MVP 顔・与ダメ・撃破、総ダメ・総回復・時間）/ リプレイ・NEXT | BattleResult.stats（MVP＝与ダメ最大、同値は撃破数→uid） | Space＝NEXT |
| S09 | `s09_final` | 放射光・魔法陣 / pose_victory（敗北時は pose_vs を減光）/ VICTORY・DEFEAT・DRAW / スコア / ランク章・RP・増減 / ROUNDS 5 行 / ホーム・NEXT BATTLE | MatchController.record、RankPoints | Space＝NEXT BATTLE |
| S11 | `s11_challenge` | 赤基調背景 / チャンピオン pose_vs（赤い光）/ チャンピオン情報・デッキ顔 5 / RANKING 表（各行に検証済み ✔ と数）/ 残り回数（三角 5）・締切 / CHALLENGE（red、進行中の挑戦があれば「挑戦を再開」）/ 表示名ダイアログ | `current`, `ranking`, `replay`, `verify` | Space＝挑戦 |
| S12 | `s12_history` | タブ 4（通常対戦／チャレンジ／挑戦者の記録／称号。称号タブは wireframes に無い追加分で、同じタブ列の右端に置く）/ 試合リスト（R1〜R5 ボタン）/ REPLAY（BattleView を SubViewport で縮小表示）/ タイムライン（破壊マーカー）/ 操作（1 ステップ戻る・再生・進む、1/2/4、視点 自陣側／相手側） | SaveData.history、ReplayModel | Space＝再生/停止、←→＝ステップ |
| S10 | `s10_settings` | カテゴリ 5（SOUND/DISPLAY/EFFECTS/GAME/ACCOUNT）/ 項目（UI_SPEC S10） | Settings | Esc＝戻る |

- 全画面共通：F11＝フルスクリーン切替。
- 画面 ID とシーンの対応は `App` に定数で持つ。
- S12 のタブは「通常対戦／チャレンジ／挑戦者の記録／称号」の 4 つ。

### 7.1 初回ガイド
- 条件：`flags.guideDone == false` で最初の通常対戦に入ったとき。チャレンジでは出さない。
- 形：対象を光らせ、横に吹き出し（Panel＋本文 22px）。右下に「次へ（A / クリック）」「スキップ（Y / Esc）」。スキップで全ガイド終了。
- S06：①手札（「カードを選びます」）→ ②自陣の枠（「置く場所を選びます。同じ枠に何枚でも置けます」）→ ③コスト（「コストの範囲で置けます。余りは持ち越しません」）→ ④BATTLE（「配置を確定して開戦」）。
- S07：①時間（「90 秒で決着。破壊したタワーの数で勝敗」）→ ②速度ボタン（「1/2/4 倍速と一時停止」）。戦闘は一時停止した状態で表示し、最後に再開。
- 完了またはスキップで `flags.guideDone = true` を保存。

### 7.2 ゲームパッド（Steam Deck を含む）
- InputMap に定義する（キーボード／パッド両方を割り当て）：

| アクション | パッド | キーボード |
|---|---|---|
| ui_accept（決定） | A | Enter / Space |
| ui_cancel（戻る） | B | Esc |
| act_secondary（各画面の副操作） | X | Delete（S06：選択中の枠の配置を外す）、R（S12：リプレイ） |
| act_tertiary | Y | Tab（S06：全て外す、ガイド：スキップ） |
| tab_prev / tab_next | LB / RB | Q / E（S06：手札の切替、S10・S12：タブ切替、S07：速度 −/+） |
| pause | Start | Esc（S07 のみ） |
| 移動 | 十字キー / 左スティック | 矢印キー |

- フォーカス：各画面に `initial_focus` を 1 つ決め、`focus_neighbor_*` を明示設定（自動任せにしない）。フォーカス中は金の縁取り 3px＋外光。
  - S01：BATTLE → CHALLENGE → DECK → HISTORY → リーダー変更（上下）。初期＝BATTLE。
  - S02：左のリーダー一覧（上下）→ 右へで DECIDE。S03：カード 3×2（十字）→ 下で SAVE、X＝詳細の開閉。
  - S05：BATTLE START 初期、左右で「やめる／別の相手」。
  - **S06**：フォーカスは「配置グリッド」と「手札」の 2 領域。LB/RB で手札のカードを順に選択、十字キーで 3×3 の自陣枠を移動（初期＝中央・前列）、A で選択中のカードを置く、X で枠の最後の配置を外す、Y で全て外す、Start で BATTLE（配置 0 なら確認）。
  - S07：操作なし。LB/RB＝速度、Start＝一時停止メニュー（十字で選択、A 決定、B 閉じる）。
  - S08・S09：A＝NEXT、X＝リプレイ。S11：A＝挑戦、X＝ランキング行の再生（十字で行選択）。
  - S12：LB/RB＝タブ、上下で試合、左右で R1〜R5、A＝再生/停止、十字の左右（再生中）＝ステップ。
  - S10：LB/RB＝カテゴリ、上下＝項目、左右＝値の変更。
- ボタンヒント：パッド入力中は画面右下に「A 決定　B 戻る」等のヒント帯（`InputHints`）。マウス入力中は非表示。

### 7.3 16:10（Steam Deck 1280×800）への対応
- 基準 1920×1080、`canvas_items` + `expand`。16:10 では縦に 1080→1200 相当の余白が生まれる（上下に 60px ずつ）。
- 各画面のルート Control は全画面アンカー。**上辺に付く要素は top アンカー、下辺に付く要素は bottom アンカー**で配置し、余白は中央に配る（固定 Y 座標で置かない）。
- 背景（グラデーション・魔法陣・立ち絵・アリーナ）は縦に余白があっても途切れないよう、背景は全面アンカーで拡大、立ち絵は下端アンカー。
- S06／S07 の 3D：Camera3D は `keep_height` なので 16:10 では左右が狭くなる。フィールド幅（両端のレーン外側 ±8m）が必ず収まることを 1280×800 で確認し、収まらなければ fov を上げる（最大 44）。
- 最小文字サイズ：1280×800 で実寸 12px 以上＝基準解像度で **18px 以上**（注記・補足も含む）。wireframes の 13〜15px の注記は実装時に 18px に上げる。ボタンの当たり判定は基準で 64px 以上。
- 確認：M4 で全画面を 1920×1080 と 1280×800 の両方でスクリーンショットし、切れ・重なりがないこと。

---

## 8. 週次チャレンジ（クライアント）
- `net/challenge_api.gd`（`ChallengeApi`、`HTTPRequest` ベース、JSON）。接続先は `data/net.json`（`{"baseUrl", "timeoutSec": 15}`）、`data/net.local.json` があればそちらを優先（ローカルの `wrangler dev` 用）。全リクエストに `X-TS-Client: <ProjectSettings の application/config/version>`。
- 認証：`challenge.token` が空なら `POST /v1/players` に `challenge.saveId` と表示名を送り、`token`・`playerId` を保存。以降は `Authorization: Bearer <token>`。401 なら取り直して 1 回だけ再試行。表示名が空なら S11 で入力ダイアログ（1〜12 文字）を出す。
- 呼び出し（`SERVER_SPEC.md` §2・§4）：`GET current`（S01・S11 表示時）→ `POST attempts`（S11 の CHALLENGE。回数消費、`matchSeed` と R1 のチャンピオン配置を受領）→ 各ラウンド終了後に `POST rounds/{n}/complete`（自分の配置＋要約。応答で次ラウンドのチャンピオン配置）→ 5R 後 `challengeWon` が true なら `POST submit` → `GET ranking` 再取得。
- 挑戦中にアプリが落ちた場合：S11 で `current.me.activeAttemptId` があれば「挑戦を再開」を出し、`POST attempts` が返す `round` から続ける（回数は減らない）。
- 自動検証：S11 表示時、ランキング上位 3 件のうち自分以外で `verifiedEntries` に無いものを `GET entries/{id}/replay` で取得し、`BattleSimulator` を描画なしで 5R 実行して要約を作り、`POST entries/{id}/verify`。S12 で挑戦者の記録を再生したときも同様。処理はスレッド（`WorkerThreadPool`）で行い、画面を止めない。
- 失敗時：`attempts` 失敗は挑戦不可のメッセージ、`complete` / `submit` 失敗は `pendingSubmit` に保持して再送ボタン。自動検証の失敗は黙って次回に回す。
- 送信形式・エラーコードは `SERVER_SPEC.md` に従う。

---

## 9. テスト（`tests/run_tests.gd` に追加。DESIGN §9 に対応）

| ID | 内容 |
|---|---|
| T-DATA-1〜3 | data の読み込み・`validate()` が空・CSV と JSON の同期（既存） |
| T-DATA-4 | 同梱編成が規則を満たす（既存 `test_lineups_valid`） |
| T-BATTLE-1 | デッキ 5 種・各 R のコスト上限・超過拒否・同名複数（`MatchController.validate_placements`） |
| T-BATTLE-2 | レーン間の攻撃・回復・転移が 0 件（全イベントの s と tg のレーン一致。メインタワーのみ例外） |
| T-BATTLE-3 | 耐性計算：基礎ダメージ一致、乱数込みで ±1% 内 |
| T-BATTLE-4 | 矢の割り振り 3/0/0・2/1/0・1/1/1 |
| T-BATTLE-5 | スライム 10 体が独立（個別 uid・個別 die） |
| T-BATTLE-6 | 回復の上限・自分と建物を回復しない |
| T-BATTLE-7 | 転移の無敵（tp 中に被弾 0）・再使用 160 Tick |
| T-BATTLE-8 | 範囲 1.8 の境界（1.79 は当たり 1.81 は外れ） |
| T-BATTLE-9 | メイン同時破壊＝引分、片側＝即勝利 |
| T-BATTLE-10 | 破壊数比較・サドンデス（片側破壊／両側同時＝引分） |
| T-DET-1 | 同じ入力＋シードで 100 回、イベントハッシュ一致 |
| T-DET-2 | 陣営入れ替えで結果が鏡映（勝者反転・破壊数入れ替え） |
| T-MATCH-1 | 通常：3 勝で早期終了、5R で勝利数比較、同数引分 |
| T-MATCH-2 | チャレンジ：3 勝しても 5R まで続く |
| T-RANK-1 | 増減（勝 +150／分 +20／負 −80、ビギナーは負けても 0）、下限 0、帯の境界（999/1000/2000/2001…5001） |
| T-LINEUP-1 | 自帯から選ぶ・直近 3 戦除外・帯が空なら下→上 |
| T-SAVE-1 | 保存→読み込みの往復一致、破損ファイルで既定値起動と `.bak` 退避、履歴 50 件上限 |
| T-REPLAY-1 | 記録からの再計算でハッシュ一致、ReplayModel の任意 Tick 復元 |
| T-VIEW-1 | 全イベント種別に VFX と SE の対応がある（§5.6 の表を定数化して照合） |
| T-PERF-1 | R5 スライム 100×2 の計算が 2,500ms 未満（ヘッドレス。実測 約 1 秒）。S07 はラウンド開始演出（「ROUND n」0.9s）の間に別スレッドで計算するので、プレイヤーには待ち時間として見えない（2026-11-29 実測により改訂。GDScript の速度の限界） |
| T-ACH-1 | 12 称号の条件をそれぞれ満たす文脈を与えて獲得・二重獲得しない・保存される |
| T-INPUT-1 | 全画面で `initial_focus` が設定され、全フォーカス対象から ui_cancel 以外で抜けられない袋小路がない（`tests/smoke_ui.gd` で各画面のフォーカス対象を巡回） |
| T-GUIDE-1 | `guideDone=false` の初回通常対戦でのみガイドが出て、スキップで `true` になる |
| T-CHAL-1 | `server/test/fixtures/valid_win.json` の入力を `BattleSimulator` で再計算した 5R の要約が、フィクスチャの要約と完全一致（自動検証の前提。SERVER_SPEC §14） |
| T-CHAL-2 | `ChallengeApi` をモックで：401 で再登録して 1 回再試行、`activeAttemptId` からの再開、`pendingSubmit` の再送、`verifiedEntries` の重複防止 |

---

## 10. 書き出し前チェック（M6）
- 起動→S01→S05→S06〜S08×n→S09→S01 が通しで動く／チャレンジ 1 回（モックでも可）。
- 設定の全項目が即時反映・再起動後も保持。
- 品質 3 段階で粒子量が変わる。
- `tools/check_resources.gd` が全件そろう（2026-11-28 時点 169/169）。
- `export_presets.cfg` の Windows Desktop で書き出し、別フォルダから起動できる。
- Steam Deck 確認：1280×800 ウィンドウ（`--resolution 1280x800`）で全画面を表示し、§7.3 の条件を満たす。パッドだけで「ホーム→通常対戦 1 試合→ホーム」「設定変更」「履歴の再生」ができる。

---

## 11. 作業順（迷ったらこの順）
1. core/fixed → core/data（GameData とテスト）
2. core/battle（geometry → simulator の骨組み → 対象・移動 → 攻撃 → スキル → 終了）→ T-BATTLE / T-DET
3. tools/autobattle で 1,000 試合が回ることを確認 → M1b バランス調整（10,000 試合、45〜55%）
4. core/match / core/replay / autoload（SaveData, Settings, App, AudioBus）
5. view/battle（Arena → Tower/Unit → イベント再生 → VFX → 数字 → 音）
6. ui 部品 → S07 → S06 → S01 → S03 → S02 → S05 → S08 → S09 → S12 → S10 → S11
7. net/challenge_api（M5）
8. 仕上げ（M6）

---

## 12. 未決（ユーザー確認待ち）
決まり次第ここを消し、該当箇所を更新する。実装は既定値で進めてよい。
| 項目 | 既定値（確認が取れるまでこれで実装） |
|---|---|
| （なし） | 2026-11-28 時点で、実装を止める未決事項はない。新たに出たらここに追記する |
