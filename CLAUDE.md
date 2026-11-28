# Trinity Siege

Godot 4.7 / GDScript / GL Compatibility レンダラー / Jolt Physics。

> ゲーム内容は未定義。コンセプトが決まったら `docs/DESIGN.md` に書き、ここに1行で要約する。

## 最優先ルール
- 仕様は `docs/DESIGN.md` が最優先。実装前に該当章を読むこと。「暫定」は未確定の実装案。
- 調整値はデータ駆動（`data/` の Resource / JSON）にし、ハードコードしない。
- 既存作品の素材・キャラクター・ロゴを流用しない。
- 素材を勝手に置換・削除しない。

## 構成
- `scenes/` シーン（`scenes/main/main.tscn` がメインシーン）
- `core/` UI 非依存のゲームロジック（テスト対象）
- `autoload/` シングルトン
- `data/` 調整値・マスターデータ
- `assets/` 素材
- `docs/` 設計書
- `tests/` テスト（`tests/run_tests.gd`）
- `tools/` 補助スクリプト
- `addons/godot_mcp/` Godot MCP 連携用アドオン
- `.godot/` はエディタ生成物。読み書き禁止。

## コーディング規約
- GDScript、型ヒント必須（`var x: int`, `func f() -> void`）。
- インデントはタブ、UTF-8、LF（`.editorconfig` / `.gitattributes` 準拠）。
- シグナルで疎結合に。UI とゲームロジックを分離（ロジックは UI 非依存でテスト可能に）。
- 乱数はシード付き `RandomNumberGenerator` を経由。
- 日本語 UI テキストは直書きせずデータ側に置く。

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
