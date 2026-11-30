# 資材の制作記録（v1・2026-11-28）

全 156 点（`docs/csv/resources.csv`）を **仮** 状態で用意した。確認用の一覧画像は `review/`。

| 区分 | 作り方 | 再現方法 |
|---|---|---|
| ルミア（カード・立ち絵・構え・勝利・顔） | codex（image_gen）。プロンプト `prompts/lumia.md`（ART_DIRECTION §10 の指定どおり） | `tools/art/make_prompts.mjs` → codex → `tools/art/process_assets.py` |
| ユニット 6 体（設定画・手前／奥の立ち絵・カード絵・パーツ画像） | codex。設定画を参照画像にして同一デザインを維持。ナイトはイメージボード 02 を参照 | 同上（`prompts/<unit>.md`） |
| スプライトシート | **仮**：立ち絵 1 枚から手続きアニメーション（揺れ・踏み込み・点滅・倒れ・転移）を `process_assets.py` で生成。256px セル、12fps、メタデータは同名 `.json` | 本番はパーツ画像を Skeleton2D でリグ → `tools/bake_sprites.gd`（未実装）で書き出し |
| 顔アイコン | 立ち絵（ユニット）／カード絵（ルミア）から自動で切り出し | `process_assets.py` |
| タワー 9・橋・ランク章 6・未来のリーダーのシルエット 4・地面・石畳・遠景 | codex（マゼンタ背景で描かせてクロマキーで透過） | `prompts/towers.md`, `prompts/misc.md` |
| VFX テクスチャ 15・水面／雲ノイズ | numpy で手続き生成（白基調。色はシェーダーで付ける） | `process_assets.py` |
| カード枠・コストの宝石・手札の台・パネル枠・名札・帯・画面背景 12・ステータス／役割／タワーアイコン 28（2026-11-29） | codex（マゼンタ背景はクロマキー、背景は不透明） | `prompts/cards_ui.md`, `ui_ornaments.md`, `screen_bg.md`, `screen_bg2.md`, `screen_bg3.md`, `stat_icons.md`, `role_icons.md`, `tower_icons.md` → `tools/art/process_cards.py` |
| UI（ロゴ・紋章・魔法陣・アイコン 20） | SVG を手書き生成（アイコンは白線。Godot で modulate） | `tools/art/make_ui_svgs.py` |
| フォント 4 | Google Fonts（SIL OFL）。ライセンス文を同梱 | `assets/fonts/` |
| SE 35 | game-sfx MCP（合成パラメータは各呼び出しで指定） | — |
| BGM 11 | 作曲 `tools/audio/compose_bgm.py` → MIDI → fluidsynth＋FluidR3_GM（music-composer MCP と同じ方式を手元で実行）→ ffmpeg で OGG、ラウドネス −16 LUFS | `tools/audio/render_bgm.py` |

## 既知の課題（レビュー観点）
- ルミアのスカート丈はミニに統一済み（全身立ち絵を `prompts/lumia2.md` で再生成）。
- スプライトシートは仮。動きは画像全体の変形なので、本番はパーツのリグで作り直す。
- 一部の髪の毛先に、背景抜きの薄いマゼンタの縁が残る箇所がある。
- サイドタワーの「損傷」は無傷との差が小さい。
- BGM は GM 音源のため、オーケストラの厚みは限定的（AUDIO_LIST の方針どおり、必要なら差し替え）。
