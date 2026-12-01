# Trinity Siege

Godot 4.7 / GDScript / Mobile レンダラー / Jolt Physics。Windows PC 先行（1920×1080 横）。

3 レーンの攻城オートバトル。5 ラウンド・コスト 10→30 で配置し、戦闘は完全オート。オフラインで成立し、サーバーは週次チャレンジのみ。

## 最優先ルール
- 仕様は `docs/DESIGN.md` が最優先。実装前に該当章を読むこと。実装手順は `docs/IMPLEMENTATION_PLAN.md`、サーバーは `docs/SERVER_SPEC.md`。
- 技術は `docs/TECH_ARCH.md`、見た目は `docs/ART_DIRECTION.md`、画面は `docs/UI_SPEC.md`（見た目の正は `docs/wireframes.html`）、素材は `docs/ASSET_LIST.md` / `docs/AUDIO_LIST.md`。
- 戦闘ロジック（`core/`）は決定論：整数のみ・Node 非依存。乱数はダメージ ±1% だけで、シード付きの独自 PRNG を使う。
- 調整値はデータ駆動にし、ハードコードしない。キャラ・カードの正本は `docs/csv/*.csv`（`csveditor/` で編集）。`data/units|towers|leaders.json` は `tools/build_data.gd` で生成するので直接編集しない。
- 既存作品の素材・キャラクター・ロゴを流用しない。
- 素材を勝手に置換・削除しない。

## 構成（詳細は docs/TECH_ARCH.md §2）
- `core/` UI 非依存のゲームロジック（battle / match / data / replay / fixed）。テスト対象
- `view/` 戦闘の描画・VFX　`scenes/` 画面　`ui/` 共通 UI 部品　`autoload/` シングルトン　`net/` チャレンジ API
- `data/` マスターデータ JSON　`assets/` 素材　`docs/` 設計書　`tests/` テスト　`tools/` 補助　`server/` Cloudflare Workers＋D1（`docs/SERVER_SPEC.md`）
- `addons/godot_mcp/` Godot MCP 連携用アドオン
- `.godot/` はエディタ生成物。読み書き禁止。

## コーディング規約
- GDScript、型ヒント必須（`var x: int`, `func f() -> void`）。
- インデントはタブ、UTF-8、LF（`.editorconfig` / `.gitattributes` 準拠）。
- シグナルで疎結合に。UI とゲームロジックを分離（ロジックは UI 非依存でテスト可能に）。
- 戦闘以外の乱数（相手の抽選など）はシード付き `RandomNumberGenerator` を経由。戦闘演算の乱数は `core/fixed` の PRNG のみ。
- 日本語 UI テキストは直書きせずデータ側に置く。
- 表記の統一：同じものは全画面で同じ言葉で出す。ランク・ユニット・リーダー・タワーなど和名があるものは内部 ID や英字（`String(id).to_upper()` 等）で出さず、texts の和名（`rank.*`・`unit.*` など）を使う。英字は BATTLE・VS などの装飾見出しだけ。新しい表示を足したら、同じ物を出しているほかの画面（モーダル・S01・S05・S09 など）と表記が合っているか確かめる。`run_tests.gd` の `test_no_raw_id_labels` が ID の大文字表示を検出する。

## テスト
```
"C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . -s res://tests/run_tests.gd
```
テストを追加したら `run_tests.gd` の `TESTS` に関数名を足す。終了コード 0 で成功。

## Godot MCP 運用
- 検証は godot-mcp で行う：.gd 編集後は `stop` → `run` で反映。
- `project.godot` を直接編集したら `godot_project check_stale` を実行。
- スクリーンショットは外観確認のみ最小限に。値の確認は `godot_runtime_state` を優先。
- ウィンドウ可変（stretch: canvas_items, aspect: expand）。UI はアンカー/コンテナで可変解像度に対応。
