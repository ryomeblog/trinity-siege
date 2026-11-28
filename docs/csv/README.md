# パラメータシート（docs/csv）

ゲームデータの**正本**。編集は CSV エディタ（`csveditor/`）か表計算ソフトで行う。

| ファイル | 内容 |
|---|---|
| `characters.csv` | キャラクター（ユニット・リーダー・タワー）の戦闘パラメータと素材パス。`card_id` で自分のカードを参照 |
| `cards.csv` | カード（ユニットカード・リーダーカード）。コスト・説明文・得意／苦手・カード絵など、デッキと画面に出る情報 |
| `resources.csv` | 資材リスト（画像・音声・フォント・エフェクト）。配置パス・優先度・状態・生成プロンプト |
| `schema.json` | CSV エディタ用の列定義（種類・値域・参照先） |

## 共通仕様
- UTF-8（BOM なし）、LF 改行、1 行目は列名。カンマや改行を含む値は `"` で囲む。
- 1 行 = 1 件。先頭列が主キー（snake_case）。他の CSV は主キーの値をそのまま書いて参照する。
- 複数の値は `/` 区切り（例：`allowed_units`、`motions`）。
- 空欄 = 未設定（その種別では使わない列も空欄）。
- 距離・速度はタイル、時間は秒、耐性は %。ゲーム内では 1/1000 タイル・Tick（20Hz）の整数に変換する。
- 素材パスはプロジェクトルートからの相対パス（`assets/...`）。

## ゲームへの反映
CSV を直したら、次のコマンドで `data/*.json` を作り直す（ゲームはこの JSON を読む）。
```
"C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . -s res://tools/build_data.gd
```
`tests/run_tests.gd` の `test_data_in_sync` が、CSV と JSON のずれを検出する。

このフォルダには `.gdignore` を置いている（Godot が CSV を翻訳ファイルとして取り込むのを防ぐため）。

## 資材がそろっているかの確認
- CSV エディタの「アセットチェックリスト」画面：全 CSV の素材パスについて、ファイルがあるかを一覧表示。
- コマンド：`"C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . -s res://tools/check_resources.gd -- --missing`（区分ごとの数と、未配置の一覧）
