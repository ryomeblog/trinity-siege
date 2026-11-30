# Trinity Siege — 素材一覧 v0.1

> 1 点ずつの一覧（配置パス・優先度・状態・生成プロンプト）は `docs/csv/resources.csv` が正本。本書は方針と区分の説明。

状態：`未着手` → `仮` → `ルック確定` → `完成`。制作手段：codex＝画像生成、自作＝SVG・シェーダー・Godot 上での制作。
命名：`assets/<区分>/<id>_<種類>_<状態や向き>.png`（英小文字・スネークケース）。足元原点のものは画像の下端中央を原点にそろえる。

## 1. キャラクター（2.5D）
| id | 名前 | モーション | 手段 | 状態 |
|---|---|---|---|---|
| guardian | ガーディアンナイト | idle, walk, attack, hit, death, victory | codex（戦闘用パーツ 表・裏）＋3D リグ | 仮 |
| healer | エンシェントヒーラー | idle, walk, heal, hit, death, victory | 同上 | 仮 |
| wizard | ハイウィザード | idle, walk, cast, attack, hit, death, victory | 同上 | 仮 |
| assassin | ダークアサシン | idle, run, attack, tp_out, tp_in, special, hit, death, victory | 同上 | 仮 |
| archer | トライデントアーチャー | idle, walk, attack, triple_shot, hit, death, victory | 同上 | 仮 |
| slime | レギオンスライム | idle, move, attack, hit, death | 同上（パーツ少なめ） | 仮 |
- 状態の正は `docs/csv/resources.csv`。戦闘の表示は 3D ユニット（2026-11-30〜）：`<id>_parts_battle_front.png`／`_back.png`（codex の戦闘用パーツ画）→ `tools/art/extract_parts.py`（切り出し）→ `tools/art/inflate_parts.py`（膨らませたメッシュ `mesh/*.obj` とテクスチャ `mesh/<id>_atlas.png`）→ `rig.json`（骨・置き方）＋ `view/battle/unit3d/`（モーション・描画）。旧スプライトシート（`<id>_front.png` 等）は rig.json が無いときの予備（`IMPLEMENTATION_PLAN.md` §2.9）。
- 戦闘用の基準全身画（手前・背面）は `docs/art/characters/<id>_battle_front.png`／`_battle_back.png`（組み立ての位置合わせ用）。
- 各ユニット：設定画（正面・背面）1 枚、パーツ画（手前 3/4・奥 3/4）、カード絵（胸像・縦長）、アイコン（顔）、カットイン用の目元（アサシンのみ）。
- 書き出し：2 方向 × 各モーション、12fps、2 倍解像度のスプライトシート。

## 2. リーダー
| id | 素材 | 手段 |
|---|---|---|
| lumia | キービジュアル（全身・大判）、構えポーズ（VS 用）、勝利ポーズ、顔アイコン、リーダーカード絵（スカートはミニで統一） | codex |
| 将来の 4 人 | シルエット（COMING SOON 用） | codex |

## 3. 塔・アリーナ（2026-11-29 刷新。方針は `DESIGN_REVIEW_CR.md` §3〜§4）
プロンプトは `tools/art/make_battle_prompts.py`（v3 のジョブ）、加工は `tools/art/process_battle_art.py`（MAGENTA → 透過、タイルは縮小コピー）。旧素材（`assets/towers/*.png`、`assets/arena/*.png`）は残しているが戦闘では使わない。

| 素材 | ファイル | 手段 |
|---|---|---|
| サイドタワー：細い石柱（無傷・損傷・瓦礫）＋片持ちの照準器 | `assets/towers/lumia/side_intact/damaged/ruin.png`、`side_sight.png` | codex（`v3_tower_side`）。敵は結晶だけ色シェーダーで薔薇朱に |
| 中央タワー：低い二重環＋大きな三連アームの回転機構 | `center_intact/damaged/ruin.png`、`center_rotor.png` | codex（`v4_center`。BATTLE_REVIEW_CR_2） |
| メインタワー：低く広い城塞＋浮遊する三角炉心 | `main_intact/damaged/ruin.png`、`core_main.png` | codex（`v3_tower_main`） |
| 塔の台座（真上） | `assets/arena/field/tower_base.png` | codex（`v3_arena`） |
| 床：暗い土と下草（タイル） | `assets/arena/field/ground_soil.png` | codex（`v3_arena`） |
| 道：青灰の切石の帯（縦にタイル） | `path_strip.png` | codex（`v3_arena`） |
| 川：暗い青緑の水面（タイル）・護岸（横にタイル） | `water_deep.png`、`riverbank.png` | codex（`v3_arena`）＋シェーダーで流す |
| 橋 3 本（一条・二条・三条の刻印、低い欄干） | `bridge_1/2/3.png` | codex（`v3_arena`） |
| 橋の敷居・橋の側面の影（水面に落ちる帯） | `bridge_sill.png`、`bridge_shadow.png` | codex（`v4_bridge`） |
| 外壁の上面・外周の地面 | `border_stone.png`、`outer_ground.png` | codex（`arena_tiles`） |
| 遠景（霞で後退した夕暮れの城） | `assets/arena/field/backdrop.png` | codex（`v3_props`） |
| 小物：旗（白布を陣営色に染める）・石灯籠・欠けた欄干 | `assets/arena/props/flag.png`、`stone_lantern.png`、`balustrade.png` | codex（`v3_props`） |

## 4. UI
| 素材 | 手段 |
|---|---|
| スラブボタン | 自作（Godot の StyleBox＋シェーダー） |
| カード枠（真鍮の共通枠 `assets/ui/cards/frame_gold.png`。`frame_silver` / `frame_royal` は将来のレアリティ用に保持、現在は未使用）・コストの宝石 `cost_gem.png`・空き枠 `slot_empty.png`・手札の台 `hand_tray.png` | codex（`docs/art/prompts/cards_ui.md`）→ `tools/art/process_cards.py`。窓の位置は `frame_layout.json` |
| パネル枠（9-slice）`assets/ui/frames/panel_frame.png`・名札 `nameplate.png`・ティッカーの帯 `ribbon_red.png`・結果の筆帯 `result_band.png`（白。陣営色で染める） | codex（`docs/art/prompts/ui_ornaments.md`）→ `process_cards.py` |
| 画面背景 `assets/ui/bg/bg_home.jpg`（S01）・`bg_deck.jpg`（S03）・`bg_result_win.jpg` / `bg_result_lose.jpg`（S08。引分は win を暗く） | codex（`docs/art/prompts/screen_bg.md`）→ `process_cards.py`（1920×1080 に切り出し） |
| 画面背景 `bg_leader.jpg`（S02）・`bg_vs.jpg`（S05）・`bg_settings.jpg`（S10）・`bg_history.jpg`（S12）・`bg_challenge.jpg`（S11）・`bg_final_win/lose/draw.jpg`（S09） | codex（`docs/art/prompts/screen_bg2.md` / `screen_bg3.md`）→ `process_cards.py` |
| タワーの役割シルエット `assets/ui/icons/tower_side/center/main.png`・鍵 `tower_lock.png`・`icon_versus.png`・`icon_round.png`・タイムラインの破壊印 `marker_destroyed.png`・`icon_speed.png` | codex（`docs/art/prompts/tower_icons.md`、4×2 シート）→ `process_cards.py` |
| ステータスアイコン 12（`assets/ui/icons/stat_*.png`：HP・物理攻撃・魔法攻撃・回復・攻撃間隔・移動速度・射程・対象 地上／建物／味方・出現数・耐性） | codex（`docs/art/prompts/stat_icons.md`、4×3 シート）→ `process_cards.py` |
| 役割・状態アイコン 8（`assets/ui/icons/role_*.png`：盾・癒やしの杖・範囲魔法・短刀・弓・群体、`state_adopted.png`・`state_destroyed.png`） | codex（`docs/art/prompts/role_icons.md`、4×2 シート）→ `process_cards.py` |
| 三角の紋章・ロゴ | 自作 SVG |
| UI アイコン（戻る・設定・速度・一時停止・再生・ステップ・レーン・列・タワー状態など 約 20） | 自作 SVG |
| 魔法陣（地面の魔法）。ホーム・結果・S03・S06 の背景には使わない（背景は codex の画像） | 自作 SVG → テクスチャ化 |
| 書体 4 種 | Google Fonts（OFL）を同梱 |
| コントローラーのボタン表示（A/B/X/Y/LB/RB/LT/RT/十字/Start/Select） | `tools/art/make_prompt_icons.py`（PNG） |
| 称号バッジ（獲得・未獲得） | 同上（`assets/ui/title_badge*.png`） |

## 5. エフェクト（2026-11-29 刷新）
テクスチャはすべて codex 生成（黒背景の白い発光 → 白＋明るさのアルファに変換。色と明るさはシェーダーで付ける）。`assets/vfx/fx/`。対応表は `IMPLEMENTATION_PLAN.md` §5.6。旧 `assets/vfx/*.png`（numpy の手続き生成）は戦闘では使わない。

| 種類 | ファイル（codex のジョブ） |
|---|---|
| 斬撃・閃光 | `slash_heavy`（残像つきの重い弧）、`cross_slash`（X 字）、`starburst`、`flare`、`spark`（vfx_a / vfx_c） |
| 魔法 | `magic_circle`（地面の魔法陣）、`arcane_orb`（隕石）、`shock_ring`、`light_column`、`beam`、`light_rays`、`sigil_ring`、`faction_sigil`（陣営紋）（vfx_a / vfx_c / v3_vfx） |
| 回復 | `heal_arc`、`feather`、`light_pool`、`glow_dot`（v3_vfx / vfx_b / vfx_c） |
| 矢・弾 | `arrow_bolt`（vfx_b） |
| 死亡・破壊 | `soul_wisp`、`light_shard`、`debris`（3×3 の色付き破片シート）、`ground_crack`、`dust_puff`、`smoke`（vfx_b / vfx_c） |
| その他 | `splat`（スライム）、`mist`（転移の影）、`sparkle`、`blob_shadow`、`noise_tile`（シェーダー用ノイズ）（vfx_b / vfx_c） |
| ダメージ数字 | 物理=象牙、魔法=紫、回復=緑、奥義=金（大）、400 以上は金寄りで大きく。HP バーを主にし、数字は間引く |

## 6. 演出（UI 側）
ラウンド開始の帯、勝利・敗北の大見出し、カットイン枠、サドンデスの警告、遷移ワイプ。
