<img src="docs/readme/icon.jpg" alt="Trinity Siege のアイコン" width="96" align="left">

# Trinity Siege

<br clear="left">

![戦闘の様子](docs/readme/battle.gif)

**配置で読み合い、戦闘は見届けるだけ。** 3 本の橋でつながる戦場で、5 ラウンドの攻城戦を戦うオートバトルです。プレイヤーは各ラウンドの前にユニットを配置するだけ。戦闘が始まったら手出しはできず、置いた軍勢が自動で敵のタワーへ攻め込みます。

- エンジン：Godot 4.7（GDScript／Mobile レンダラー／Jolt Physics）
- 対象：Windows PC（1920×1080 横画面基準。ウィンドウは可変）
- オフラインで遊べます。サーバーを使うのは週次チャレンジだけです。

![ホーム画面](docs/readme/home.jpg)

## ゲームの流れ

### 1. リーダーとデッキを選ぶ
リーダー（最初は「光の令嬢」ルミア）を選び、使えるユニット 6 種から 5 種でデッキを組みます。カードを選ぶと、ステータスや得意・苦手、実際に戦う様子のプレビューを確かめられます。

![デッキ編成](docs/readme/deck.jpg)

| ユニット | 役割 |
|---|---|
| ガーディアンナイト | 重装の盾役。建物だけを狙って進む |
| エンシェントヒーラー | 後ろから味方を回復する |
| ハイウィザード | 範囲魔法で群れをまとめて焼く |
| ダークアサシン | 高火力の近接。素早く敵陣へ切り込む |
| トライデントアーチャー | 遠距離から矢を放つ |
| レギオンスライム | 1 枚で 10 体。数で押し込む群れ |

### 2. 相手と向き合う
相手のデッキは対戦前に公開されます。何を出してくるかを見て、こちらの配置を考えます。

![VS 画面](docs/readme/vs.jpg)

### 3. 配置して、見届ける
ラウンドごとのコスト（R1〜R5 で 10 / 15 / 20 / 25 / 30）の範囲で、自陣のマス目の好きな場所にユニットを置きます。前のラウンドの相手の配置は見られますが、今のラウンドの配置は戦闘が始まるまで分かりません。戦闘は 1×／2×／4× の速度で見られ、盤面の横ではユニットごとの HP・DPS・被ダメージ・撃破・回復がリアルタイムで集計されます。

![戦闘画面](docs/readme/battle.jpg)

### 4. 結果を振り返る
ラウンドが終わるたびに、タワーの状態・MVP・ユニット別のランキングが出ます。3 勝した方が試合の勝者です。

![ラウンド結果](docs/readme/result.jpg)

## ルール
- 各陣営のタワーはサイド 2・中央 1・メイン 1。メインタワーを壊せば即勝利です。
- ユニットは自陣を自由に歩き、川は 3 本の橋でだけ渡れます。レーンの縛りはありません。
- 同じユニットを何体でも置けます。コスト・ユニット・タワーの損傷は次のラウンドに持ち越しません。
- 1 ラウンドは最大 90 秒。時間切れか、両陣営の攻撃できるユニットが全滅したら、破壊したタワーの数で決着します。同数ならサドンデスです。
- 通常対戦は 3 勝先取（最大 5 ラウンド）、週次チャレンジは 5 ラウンド固定です。

## モード
- **通常対戦（ランク戦）**：自分のランク帯（ビギナー〜マスター）に同梱された防衛編成と戦います。勝てば RP（ランクポイント）が上がり、上の帯の強い編成が相手になります。
- **週次チャレンジ**：先週の最強編成に週 5 回まで挑戦できます。勝った記録はランキングに載り、1 位の配置が翌週の最強編成として皆の挑戦を受けます。上位の記録はダウンロードして再生できます。
- **トレーニング**：自分と敵の両方の配置を決めて、自動戦闘を確かめる検証用のモードです。ランク・称号・履歴には残りません。
- **履歴・リプレイ**：保存した入力から戦闘を端末で再計算して再生します。ラウンド選択・タイムラインのシーク・ステップ送り・視点切替ができます。お気に入りに登録した試合は一覧の上に並び、試合ごとに削除もできます。

![履歴・リプレイ](docs/readme/history.jpg)

## 動かし方

### 必要なもの
- Godot 4.7（`C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe` を想定）
- パラメータエディタやサーバーを触るときは Node.js

### 起動
Godot エディタでこのフォルダ（`project.godot`）を開き、実行します。

### テスト
```
"C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . -s res://tests/run_tests.gd
```
終了コード 0 なら成功です。`--only=<名前の一部>` で一部のテストだけを実行できます。

### Windows 向けの書き出し
エクスポートのプリセット「Windows Desktop」で `build/windows/TrinitySiege.exe` に出力します。

## 技術的な特徴
- **決定論的な戦闘**：戦闘ロジック（`core/`）は 20Hz 固定・整数演算のみで、Node に依存しません。乱数はダメージの ±1% の振れ幅だけで、シード付きの独自 PRNG を使います。同じ入力とシードからは必ず同じ結果になります。
- **入力だけのリプレイ**：配置・デッキ・リーダー・試合シード・ルール版だけを保存し、再生時に再計算します。ルール版が違う記録は再生しません。
- **データ駆動**：ユニット・タワー・リーダーの数値の正本は `docs/csv/*.csv` です。`data/units|towers|leaders.json` は生成物なので、直接編集しないでください。
- **軽いサーバー**：週次チャレンジは Cloudflare Workers ＋ D1（無料プラン）で動きます。サーバーは戦闘を再計算せず、記録を再生したクライアントの検証報告で不正な記録を除きます。

## データの編集
1. `csveditor/` のパラメータエディタで `docs/csv/*.csv` を編集します。
   ```
   cd csveditor
   npm install   # 初回のみ
   npm run dev
   ```
2. ゲーム用の JSON を作り直します。
   ```
   "C:/Program Files/Godot/Godot_v4.7-stable_win64_console.exe" --headless --path . -s res://tools/build_data.gd
   ```

バランス調整用の自動対戦は `tools/autobattle.gd` です（使い方はファイル冒頭のコメントを参照）。

## README の画像の撮り直し
`tools/capture_screen.gd` で撮ります（ウィンドウ表示が必要）。`--name Player` で表示名を差し替えられます。
```
powershell -File tools/godot_run.ps1 -Window -Script res://tools/capture_screen.gd -UserArgs "--screen s01 --name Player --out .cache/readme/s01.png --wait 120"
# 戦闘の動画：同梱編成どうしの 5 ラウンド目を 1/10 秒ごとに連番で撮り、ffmpeg で GIF にする
powershell -File tools/godot_run.ps1 -Window -Timeout 500 -EngineArgs "--fixed-fps 30" -Script res://tools/capture_screen.gd -UserArgs "--screen s07 --setup showcase --out .cache/readme/battle/f.png --wait 45 --frames 400 --every 3"
ffmpeg -framerate 15 -i .cache/readme/battle/f_%03d.png -frames:v 250 -vf "fps=10,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=80:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" docs/readme/battle.gif
```

## フォルダ構成
| フォルダ | 内容 |
|---|---|
| `core/` | UI に依存しないゲームロジック（battle / match / data / replay / fixed）。テストの対象 |
| `view/` | 戦闘の描画・VFX |
| `scenes/` | 各画面（S01 ホーム〜S13 トレーニング） |
| `ui/` | 共通の UI 部品 |
| `autoload/` | シングルトン（セーブデータ・設定・音など） |
| `net/` | 週次チャレンジの API クライアント |
| `data/` | マスターデータ JSON・画面の文言（`data/text/`） |
| `assets/` | 画像・3D・音などの素材 |
| `docs/` | 設計書（`docs/readme/` はこの README の画像） |
| `tests/` | テスト |
| `tools/` | データ生成・自動対戦・素材制作の補助 |
| `server/` | 週次チャレンジのサーバー（Cloudflare Workers ＋ D1） |
| `csveditor/` | パラメータエディタ（Electron） |

## ドキュメント
| 文書 | 内容 |
|---|---|
| `docs/DESIGN.md` | 詳細設計（仕様の正本） |
| `docs/IMPLEMENTATION_PLAN.md` | 実装手順 |
| `docs/TECH_ARCH.md` | 技術構成 |
| `docs/UI_SPEC.md` ・ `docs/wireframes.html` | 画面の仕様・見た目 |
| `docs/ART_DIRECTION.md` | アートの方針 |
| `docs/ASSET_LIST.md` ・ `docs/AUDIO_LIST.md` | 素材の一覧 |
| `docs/SERVER_SPEC.md` | サーバーの仕様 |
| `CLAUDE.md` | 開発ルール（コーディング規約・テスト・運用） |

## セーブデータ
`user://save.json`（Windows では `%APPDATA%/Godot/app_userdata/TrinitySiege/`）の 1 ファイルに、デッキ・RP・設定・称号・チャレンジの情報・履歴（直近 50 試合＋お気に入り）を保存します。
