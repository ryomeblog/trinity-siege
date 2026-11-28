# Trinity Siege パラメータエディタ

`docs/csv/*.csv`（パラメータシートの正本）を編集する Electron アプリ。列の定義は `docs/csv/schema.json`。

## 使い方（このリポジトリ）
```
cd csveditor
npm install      # 初回のみ
npm run dev      # 起動（docs/csv を自動検出）
```
- Ctrl+S で全 CSV を保存（UTF-8・BOM なし・LF）。
- 参照列（カード ↔ キャラクター、リーダーのタワー・使用可能ユニット）はプルダウンで選べ、存在しない ID には警告が出る。
- 保存後、ゲーム用の JSON を作り直す：
  `"C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path .. -s res://tools/build_data.gd`

---
以下はテンプレートの説明（`doc/csv` は本リポジトリでは `docs/csv` に読み替え）。
# CSV Editor（スキーマ駆動・汎用テンプレート）

`doc/csv/*.csv`（ゲームデータの正本）をGUIで編集するElectronデスクトップアプリ。
electron-vite + React + TypeScript + Tailwind + Zustand + PapaParse。

**このアプリはコードを書き換えずスキーマ定義（`schema.json`）だけで任意のプロジェクトに適応する。** 列の追加・変更は基本的にJSONを書くだけで済む。

## セットアップ

```bash
npm install
```

## 使い方

1. `src/renderer/schema.example.json` を、プロジェクトのCSVディレクトリ（既定では `doc/csv/`）に `schema.json` としてコピーする。
2. `schema.json` を実際のCSV構成に合わせて書き換える（後述のスキーマ形式を参照）。
3. `npm run dev` で起動。起動時にリポジトリの `doc/csv` を自動検出する（`csv-editor/` から見て `../doc/csv`）。見つからない場合のみディレクトリ選択ダイアログが出る。
4. アセットの基準ディレクトリは既定でリポジトリの `assets/`（`doc/csv/../../assets`）。

```bash
npm run typecheck   # 型チェックのみ
npm run build        # プロダクションビルド（out/ に出力）
npm run preview      # ビルド済みアプリをプレビュー起動
```

## schema.json の形式

```jsonc
{
  "projectName": "表示名",
  "csvs": [
    {
      "id": "characters",        // スキーマ内で一意。他CSVの ref/refMulti から参照される
      "file": "characters.csv",  // 実ファイル名
      "label": "キャラクター",     // 画面表示名
      "idColumn": "char_id",     // 主キー列名
      "columns": [
        { "key": "char_id", "label": "ID", "type": { "kind": "id" }, "required": true },
        { "key": "name", "label": "名前", "type": { "kind": "text" }, "required": true },
        { "key": "hp", "label": "HP", "type": { "kind": "int", "min": 1, "max": 9999 } },
        { "key": "faction", "label": "陣営", "type": { "kind": "enum", "values": ["player", "enemy"] } },
        { "key": "portrait", "label": "画像", "type": { "kind": "assetPath", "assetKind": "image" } }
      ]
    }
  ]
}
```

対応する列種別（`type.kind`）: `id` / `text` / `textarea` / `int` / `float` / `bool` / `enum` / `multiEnum`
/ `ref`（他CSVの主キーを参照するプルダウン） / `refMulti`（複数参照、区切り文字指定） / `assetPath`（ファイル選択・存在チェック・画像プレビュー付き） / `notes`。

プロジェクト固有の列種別（レアリティ選択・独自DSL等）が必要になったら:
1. `src/renderer/schema.ts` の `FieldType` にケースを追加
2. `src/renderer/components/FieldRenderer.tsx` に対応する描画を追加

の2箇所を足すだけで拡張できる。

## 機能

- 3画面構成（Hub / List / Edit）＋アセットチェックリスト
- 行の追加・削除・保存（Ctrl+S で全CSV一括保存）
- 参照列（ref/refMulti）は対象CSVの主キー一覧からプルダウン選択。存在しないIDを指す値には警告を出す
- アセットパス列は 📁 選択ボタン（ファイルダイアログ→プロジェクトルート相対パスへ自動変換）・存在チェック・画像プレビュー付き
- アセットチェックリスト画面: 全CSVの assetPath 列を横断し、参照パス × 実ファイル存在を一覧表示
- 保存はCSVのみ（UTF-8 BOMなし・LF改行で書き出す）

## アセット解決ルール

- 既定では `<csvDirの祖父ディレクトリ>/assets/` を基準にする（`doc/csv/` → プロジェクトルート/`assets/`）。プロジェクトの配置がこれと異なる場合は `src/main/index.ts` の `projectRootOf` / `defaultAssetsBaseOf` を調整する。
- アセットパス列の値は常に「プロジェクトルート相対パス」（例: `assets/card_art/unit_gear_soldier.png`）として保存する。
