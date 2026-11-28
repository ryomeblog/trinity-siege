# Trinity Siege — 週次チャレンジ サーバー仕様 v1.0

対象：DESIGN.md §1.1（週次チャレンジ）・§7、TECH_ARCH.md §4（戦闘イベント）・§5（静的チェック）。
本書だけで実装できることを目標に、判断が必要な点はすべて決めてある。オーナーの確認が必要な点は末尾の「未決」に集約した。

---

## 1. 構成
| 要素 | 採用 | 用途 |
|---|---|---|
| 実行環境 | Cloudflare Workers（TypeScript、ES Modules） | API・静的チェック・週替わり |
| DB | Cloudflare D1（SQLite） | プレイヤー、週、挑戦、ランキング |
| オブジェクト保存 | Cloudflare R2 | 勝者の対戦記録（ステップ JSON、gzip） |
| 定期実行 | Cron Trigger `0 15 * * 0`（UTC 日曜 15:00 = **JST 月曜 0:00**） | 週替わり |
| レート制限 | Workers Rate Limiting バインディング | 登録・API・送信の制限 |
| 本人確認 | セーブデータ単位の ID（ログインなし。Steam 連携は 1st では行わない） | §3 |
| 言語 | 日本語のみ（エラーの message も日本語） | |
| アカウント | オーナーの Cloudflare アカウント（既存のアルカナ系プロジェクトとは別の Worker・DB・バケットを新規作成し、既存のものには触れない） | |
| URL | `https://trinity-siege-api.<アカウントのサブドメイン>.workers.dev`（独自ドメインは後から追加可能） | クライアントは `data/net.json` の `baseUrl` を使う |

- クライアント（Godot）は**オフラインで戦闘を計算**し、サーバーは結果の**静的チェック**だけを行う（再計算しない）。
- サーバーは `data/` と同じルールデータを同梱し、`rulesVersion` で一致を確認する（§9）。

---

## 2. 週・挑戦の流れ
```
起動 ─▶ POST /v1/players（セーブ ID を登録 → token 受領。token が無効になったら再実行）
S11 ─▶ GET  /v1/challenge/current           今週の情報・チャンピオン（配置は R1 のみ）・残り回数
挑戦 ─▶ POST /v1/challenge/attempts         回数 -1、attemptId と matchSeed を発行、R1 のチャンピオン配置を返す
各R ─▶ POST /v1/challenge/attempts/{id}/rounds/{n}/complete   R n の結果（要約）を報告 → R n+1 の配置を受け取る
勝利 ─▶ POST /v1/challenge/attempts/{id}/submit               5R 全記録（gzip）→ 静的チェック → ランキング登録
敗北 ─▶ 何も送らない（挑戦は週末に abandoned として残るだけ。ランキング・記録には載らない）
閲覧 ─▶ GET  /v1/challenge/ranking  /  GET /v1/challenge/entries/{entryId}/replay
```
- チャンピオンの配置は **ラウンドごとに段階的に返す**（R n の結果を報告しないと R n+1 の配置は取得できない）。DESIGN の「各ラウンド開始まで非公開」を満たす。
- 1 挑戦は 5 ラウンドすべて実施する（DESIGN §2）。
- 週 ID は **その週の月曜（JST）の日付** `YYYY-MM-DD`。期間は `月曜 0:00 JST` 以上 `翌月曜 0:00 JST` 未満。

---

## 3. 認証（セーブデータ単位、ログインなし）
- **セーブ ID**：クライアントが初回起動時に UUID v4 を生成し、`user://save.json` の `challenge.saveId` に保存する。セーブデータを消すと別プレイヤーになる（仕様として許容）。
- 初めてチャレンジ画面（S11）を開いたとき、表示名が未設定なら入力させてから `POST /v1/players` に `{ "saveId": "<uuid v4>", "displayName": "..." }` を送る。
- サーバーは同じ `saveId` の行があれば token を発行し直し（古い token は無効、表示名は保存済みのまま）、なければ新規作成する。
- サーバーが `token`（32 バイトの乱数、base64url、43 文字）を発行。D1 には **SHA-256 のハッシュだけ**保存。クライアントは `user://save.json` の `challenge.token` に保存する。
- 以降のリクエストは `Authorization: Bearer <token>`。`401` を受けたら `POST /v1/players` で取り直して 1 回だけ再試行する。
- 表示名が §8 のルールに合わなければ `400`（details.field=`displayName`）。クライアントは入力欄に理由を表示して再入力させる。登録後は `PATCH /v1/players/me`（S10 のアカウント）で変更できる。
- 将来 Steam などの外部認証を足せるよう、players に `auth_kind`（現状は常に `'save'`）と `auth_key` を持たせる。1st で実装するのは `save` だけ。
- 全リクエストに `X-TS-Client: <クライアント版 例 1.0.0>` を付ける。`MIN_CLIENT_VERSION` 未満は `426 CLIENT_OUTDATED`。
- 管理用 API は `X-Admin-Token: <ADMIN_TOKEN シークレット>`。

---

## 4. API（すべて JSON、UTF-8。日時は UNIX ミリ秒）

### 4.1 POST `/v1/players` — 登録・再登録
```json
// request
{ "saveId": "8f1c2d4e-...-uuid4", "displayName": "ルミア推し" }
// 201（新規）/ 200（既存・token 再発行）
{ "playerId": "p_01J...", "token": "Qk3...43chars", "displayName": "ルミア推し" }
```
- 既存プレイヤーの再登録では、送られた `displayName` は無視して保存済みの名前を返す（名前の変更は 4.2）。
### 4.2 PATCH `/v1/players/me` — 表示名の変更（S10）
```json
{ "displayName": "新しい名前" }            // → 200 { "displayName": "新しい名前" }
```
### 4.3 GET `/v1/challenge/current`
```json
{
  "weekId": "2026-11-30",
  "startsAt": 1795964400000, "endsAt": 1796569200000,
  "rulesVersion": "1-3fa9c0d27b114e55",
  "champion": {
    "name": "[チャンピオン名]", "leaderId": "lumia",
    "deck": ["guardian","healer","wizard","assassin","slime"],
    "challengers": 128, "defeatedBy": 3
  },
  "me": { "attemptsUsed": 2, "attemptsLeft": 3, "activeAttemptId": null, "bestEntryId": "e_01J..." }
}
```
- `challengers` = 今週 1 回以上挑戦したプレイヤー数、`defeatedBy` = 今週ランキングに載った（勝利した）プレイヤー数。

### 4.4 POST `/v1/challenge/attempts` — 挑戦開始
```json
// request
{ "rulesVersion": "1-3fa9c0d27b114e55", "deck": ["guardian","healer","wizard","assassin","archer"] }
// 201 response
{ "attemptId": "a_01J...", "matchSeed": 2836491027, "round": 1,
  "championPlacements": [ {"unit":"slime","lane":0,"row":0}, {"unit":"assassin","lane":1,"row":1} ] }
```
- 進行中の挑戦（`active`）があるときは新規作成せず **それを返す**（`200`、`round` は次に戦うラウンド）。端末が落ちても回数が二重に減らない。
- 残り 0 回は `403 NO_ATTEMPTS_LEFT`。

### 4.5 POST `/v1/challenge/attempts/{attemptId}/rounds/{n}/complete`
```json
// request（要約のみ。イベントは送らない）
{ "placements": [ {"unit":"guardian","lane":1,"row":0} ],
  "result": { "winner": "A", "reason": "towers", "destroyed": [2,1], "towerHp": [[3052,0,1203,4824],[0,3052,0,4824]], "ticks": 1800, "eventsHash": "9b1e...64hex" } }
// 200 response（n < 5）
{ "round": 2, "championPlacements": [ ... ] }
// 200 response（n = 5）
{ "finished": true, "challengeWon": true }
```
- `n` は 1 から順番に。飛ばし・重複は `409 ROUND_OUT_OF_ORDER`。
- サーバーは要約を `attempts.round_results_json` に保存し、最終送信の内容と一致することを確認する（§6 チェック C11）。
- `challengeWon` = 勝ちラウンド数 > 負けラウンド数（引分は数えない）。`false` ならクライアントは送信せず終了。

### 4.6 POST `/v1/challenge/attempts/{attemptId}/submit` — 勝利の記録を送信
- ヘッダー：`Content-Type: application/json`、`Content-Encoding: gzip`（Godot：`PackedByteArray.compress(FileAccess.COMPRESSION_GZIP)`）。
```json
{
  "attemptId": "a_01J...", "weekId": "2026-11-30", "rulesVersion": "1-3fa9c0d27b114e55",
  "matchSeed": 2836491027, "leaderId": "lumia",
  "deck": ["guardian","healer","wizard","assassin","archer"],
  "rounds": [
    { "index": 1,
      "placementsA": [ {"unit":"guardian","lane":1,"row":0} ],
      "placementsB": [ {"unit":"slime","lane":0,"row":0} ],
      "events": [ {"t":0,"k":"spawn","s":"A1","p":[0,12000]}, {"t":412,"k":"hit","s":"A3","tg":["B7","B8"],"v":[340,341],"p":[0,21450]} ],
      "result": { "winner":"A", "reason":"towers", "destroyed":[2,1], "towerHp":[[3052,0,1203,4824],[0,3052,0,4824]], "ticks":1800, "eventsHash":"9b1e..." } }
  ]
}
// 201 response
{ "entryId": "e_01J...", "rank": 4, "isBest": true }
```
- A = 挑戦者、B = チャンピオン。イベント形式は TECH_ARCH §4。
- 静的チェックに 1 つでも失敗したら `422 VALIDATION_FAILED`（§8）。失敗内容は `rejections` に記録。
- 同じ attempt の再送は `409 ALREADY_SUBMITTED`（成功済み）。チェック失敗後の再送も不可（attempt は `rejected` になる）。

### 4.7 GET `/v1/challenge/ranking?week=<weekId>&limit=50`
```json
{ "weekId": "2026-11-30", "entries": [
  { "rank": 1, "entryId": "e_01J...", "displayName": "[挑戦者A]", "roundWins": 4, "roundLosses": 1,
    "towersDestroyed": 9, "ownTowerHp": 41203, "submittedAt": 1796000000000 } ],
  "me": { "rank": 12, "entryId": "e_01J..." } }
```
- `week` 省略時は今週。`limit` は 1〜50（既定 50）。`me` は自分の記録があるときだけ。

### 4.8 GET `/v1/challenge/entries/{entryId}/replay`
- R2 の gzip JSON をそのまま返す（`Content-Encoding: gzip`）。中身は 4.6 の送信内容と同じ形（`attemptId` と `matchSeed` は除去）。
- 閲覧はランキング 50 位以内の記録と、自分の記録だけ。それ以外は `404`。

### 4.9 管理 API（`X-Admin-Token` 必須）
| メソッド | パス | 内容 |
|---|---|---|
| POST | `/v1/admin/players/{playerId}/ban` | `{ "banned": true }`。BAN されたプレイヤーは API 全般 `403 BANNED`、ランキングから除外 |
| POST | `/v1/admin/weeks/{weekId}/champion` | `{ "entryId": "e_..." }` または `{ "lineup": <Lineup JSON> }` でチャンピオンを手動設定（不正発覚時の差し替え用） |
| POST | `/v1/admin/rollover` | 週替わりを手動実行（Cron 失敗時の保険。冪等） |

---

## 5. エラー
形式：`{ "error": { "code": "NO_ATTEMPTS_LEFT", "message": "今週の挑戦回数を使い切りました", "details": {} } }`
| HTTP | code | 条件 |
|---|---|---|
| 400 | BAD_REQUEST | JSON・スキーマ不正、表示名ルール違反（details.field） |
| 401 | UNAUTHORIZED | token なし・無効 |
| 403 | BANNED | BAN 済み |
| 403 | NO_ATTEMPTS_LEFT | 週 5 回を使い切り |
| 404 | NOT_FOUND | 対象なし・閲覧権限なし |
| 409 | RULES_MISMATCH | `rulesVersion` が現行と違う（details.server にサーバー側の版） |
| 409 | WEEK_CLOSED | attempt の週が終了済み |
| 409 | ROUND_OUT_OF_ORDER | ラウンド報告の順序違反 |
| 409 | ALREADY_SUBMITTED | 送信済み・却下済み |
| 409 | NOT_A_WIN | 要約上、挑戦者の勝利になっていない |
| 413 | PAYLOAD_TOO_LARGE | §7 の上限超過 |
| 422 | VALIDATION_FAILED | 静的チェック失敗（details：`{ "check": "C4_DAMAGE", "round": 3, "eventIndex": 1534, "reason": "..." }`） |
| 426 | CLIENT_OUTDATED | クライアント版が古い |
| 429 | RATE_LIMITED | §7 |
| 500 | INTERNAL | 想定外。Workers Logs に記録 |

クライアント表示：409 RULES_MISMATCH / 426 は「ゲームを最新版に更新してください」、それ以外は message をそのまま表示。

---

## 6. 静的チェック（不正対策）の手順
送信を受けたら、次をラウンドごとに順に実行する。最初に失敗した項目で打ち切り、§5 の 422 を返す。

### 6.1 前提データ
- `units`, `towers`, `leaders`, `rules`（ラウンドコスト）を同梱データから読み、TECH_ARCH §3 と同じ変換で整数化する（1 タイル = 1000、時間は Tick = 秒×20 の四捨五入、速度は「単位/Tick」）。
- 実体 ID の割り当て規則（クライアントも同じ規則で採番すること）：
  - 陣営 A/B ごとに、配置リストの順に `A1, A2, …`。スライムは 1 配置で連続 10 個。
  - タワーは `A_T0`（左サイド）`A_T1`（中央）`A_T2`（右サイド）`A_T3`（メイン）、B も同様。
  - 各実体のレーンは配置の `lane`（タワーは T0=0, T1=1, T2=2, T3=全レーン）。

### 6.2 チェック項目
| ID | 内容（失敗条件） |
|---|---|
| C0_FORMAT | zod スキーマ不一致、`rounds` が 5 件でない、`index` が 1..5 の昇順でない、イベントの `t` が非減少でない、`t` が 0..2800 外、未知の `k` |
| C1_META | `rulesVersion`≠現行、`weekId`≠attempt の週、`matchSeed`≠attempt のシード、`deck`≠attempt 開始時のデッキ、`leaderId` が未知 |
| C2_PLACEMENT | A：デッキ内のユニットのみ、合計コスト ≤ `roundCosts[n-1]`、`lane`∈0..2、`row`∈0..2。B：その週のチャンピオン配置と**順序も含め完全一致** |
| C3_SPAWN | `t=0` の `spawn` がちょうど §6.1 の実体集合（タワーを除く）と一致。位置がその配置の枠の範囲内（レーン中心 ±2 タイル、列の y ±1 タイル。B は鏡映）。`t>0` の spawn は禁止 |
| C4_DAMAGE | `hit` ごとに：攻撃元・対象が存在し生存中、攻撃元が攻撃可能な種別（ヒーラーは不可）。属性は攻撃元の `damageType`。基礎 = floor(ATK × (100 − 対象の耐性) / 100 + 0.5)（奥義は `skillAtk`、アーチャーは矢 1 本ごと）。値 v が `max(1, floor(基礎×990/1000+0.5)) ≤ v ≤ max(1, floor(基礎×1010/1000+0.5))`。サドンデス中の固定 100 は `k:"hit"`, `s:"SD"` として振れ幅なし |
| C5_INTERVAL | 同じ攻撃元の「攻撃」（同 Tick の hit はまとめて 1 回：アーチャーの 3 本、ウィザードの範囲）同士の間隔 ≥ `intervalTicks`。アサシンの奥義同士は ≥ 160 Tick。タワーも同様 |
| C6_LANE | 攻撃元と全対象が同レーン（攻撃元が `*_T3` のときは例外）。ユニットが敵メイン（`*_T3`）を攻撃できるのは、そのレーンの敵レーン塔の `tower_down` より後だけ。ナイトの対象はタワーのみ。ヒーラーは `heal` のみで、対象は同陣営・同レーン・自分以外・タワー以外。ウィザードの範囲対象は主対象から半径 `splashRadius` 以内（直前の既知位置で判定、誤差 +500 単位） |
| C7_HP | 実体ごとに HP を追跡（初期値は定義の HP）。`heal` の v は定義の `heal` 値ちょうど、ただし最大 HP を超えない分に切り詰めた値と一致。HP ≤ 0 になった Tick に `die`／`tower_down` があること、それ以外の Tick に出ないこと。死亡後の実体はどのイベントの攻撃元・対象にもならない |
| C8_MOVE | 実体ごとの位置列（spawn → move/tp_in）で、連続 2 点の距離² ≤ (速度/Tick × 経過 Tick + 500)²。ナイトの減速を含め上限のみ検査。`tp_out`/`tp_in` はアサシンのみ、`tp_in` は `tp_out` の 3 Tick 後、`tp_out` 時点で視認 5.5 タイル以内に敵ユニットがいる、前回の転移から 160 Tick 以上。移動はレーン幅（中心 ±2 タイル）とフィールド（y 0..32000）の内側 |
| C9_OUTCOME | イベントから再集計：各陣営の `tower_down` 数、メイン破壊の Tick、`sudden` の有無と最初の破壊 Tick。DESIGN §4.6 の規則で勝者・理由を導き、`result`（winner, reason, destroyed, towerHp, ticks）と一致。`end` イベントは最後に 1 回だけ |
| C10_INACTION | B（チャンピオン側）の実体について：攻撃可能な敵が射程内（直前の既知位置、誤差＝速度×10 Tick＋500）に連続して存在する区間で、`intervalTicks × 3 + 20` Tick 以上その実体の hit（ヒーラーは heal）が 1 件もない → 失敗。A 側は検査しない（自分を弱くする改ざんに得はないため） |
| C11_SUMMARY | 各ラウンドの `result`・`placementsA` が、§4.5 で報告済みの要約と一致。`eventsHash`（イベント配列を正規化 JSON にした SHA-256）が送信イベントから再計算した値と一致。5R 合計で勝ち > 負け |

- 正規化 JSON（eventsHash 用）：各イベントをキー順 `t,k,s,tg,v,p` で、空のキーは出力しない、空白なしで `[...]` に連結。Godot 側も同じ規則で計算する。
- 計算量：イベント数 E に対し O(E log E) 以内（実体ごとの索引を事前に作る）。

### 6.3 限界
イベントの「省略」は C10 で大半を検出するが完全ではない。悪用が目立つ場合は、送信形式を変えずにサーバー側の再計算（Godot ヘッドレスを別基盤で実行）を追加できる。

---

## 7. 制限
| 項目 | 値 |
|---|---|
| 送信ボディ（gzip 後） | ≤ 8 MB |
| 送信ボディ（展開後） | ≤ 64 MB（展開しながら数え、超えた時点で 413） |
| 1 ラウンドのイベント数 | ≤ 250,000 |
| move イベント | クライアントは 10 Tick ごと＋状態変化時だけ出力（TECH_ARCH §4） |
| 登録 `POST /v1/players` | IP ごと 3 回 / 60 秒 |
| 一般 API | プレイヤーごと 60 回 / 60 秒 |
| 送信 `submit` | プレイヤーごと 2 回 / 60 秒 |
| 週の挑戦回数 | 5（`ATTEMPTS_PER_WEEK`） |
| ランキング表示 | 上位 50（`RANKING_LIMIT`） |

---

## 8. 表示名
- 前処理：NFKC 正規化 → 前後の空白を除去 → 連続空白を 1 つに。
- 長さ：1〜12 文字（書記素単位で数える。`Intl.Segmenter`）。
- 使える文字：文字（全言語）・数字・空白・`ー・_-.` 。制御文字・絵文字・記号は不可（`400 BAD_REQUEST`, details.field=`displayName`, reason=`chars`）。
- NG ワード：`server/src/ngwords.txt`（1 行 1 語、UTF-8）。判定は正規化後の名前をカタカナ→ひらがな・英字小文字・空白除去した文字列に、同じ変換をした NG 語が部分一致するか。該当は `400`（reason=`ng`）。初期内容は実装時に一般的な不適切語（性的・差別・暴力）を登録し、以後オーナーが追記する。
- 重複は許可（ランキングは `entryId` で区別）。

---

## 9. ルールデータと rulesVersion
- `server/scripts/sync-rules.mjs` が `data/units.json`, `data/towers.json`, `data/leaders.json`, `data/rules.json`, `data/lineups/master_01.json` を `server/src/rules/` にコピーし、`rulesVersion.ts` を生成する。`npm run build`・`npm test`・`npm run deploy` の前に自動実行。
- `rulesVersion = "<RULES_CODE_VERSION>-" + SHA256(units.json のバイト列 + "\n" + towers.json + "\n" + leaders.json + "\n" + rules.json).hex の先頭 16 文字`。ファイルの**バイト列そのもの**を使う（数値の書式差を避けるため）。Godot 側（`core/data/GameData`）も同じ計算をする。`RULES_CODE_VERSION` は戦闘ルールのコードを変えたときに上げる整数（初期 1、`core/battle` とサーバーの両方に定数で持つ）。
- ルールを変えたら：クライアントとサーバーを同時に更新。週の途中でも新しい挑戦は新ルールで受け付け、旧ルールの送信は `409 RULES_MISMATCH`。

---

## 10. 週替わり（Cron `0 15 * * 0`）
1. 終了する週 W（`status='open'` かつ `ends_at ≤ now`）を取得。なければ何もしない（冪等）。
2. W のランキング 1 位（BAN 除外）を取得。
   - あり：その記録の `deck`・リーダー・**5 ラウンド分の A 側配置**から Lineup を作り、次週のチャンピオンにする（`champion_name` = その表示名、`champion_player_id` = そのプレイヤー）。
   - なし（勝者 0 人）：W のチャンピオンをそのまま次週へ引き継ぐ。
3. 次週の行を `INSERT OR IGNORE` で作成し、W を `closed` にする。進行中の attempt は `abandoned` にする。
4. 初回（weeks が空）：`master_01.json` をチャンピオン（`champion_name` = `"Trinity Siege"`）として今週の行を作る。API 側も「今週の行がなければ作る」を同じ関数で行う（Cron 失敗の保険）。

ランキング順（DESIGN §1.1）：`round_wins DESC, towers_destroyed DESC, own_tower_hp DESC, submitted_at ASC`。
- `towers_destroyed` = 5R 合計の B 側 `tower_down` 数、`own_tower_hp` = 5R 合計の A 側残存タワー HP。
- 同じプレイヤーの記録は週に 1 件（より良い記録で置き換え。順位は上の並び順で比較）。

---

## 11. D1 スキーマ（`server/migrations/0001_init.sql`）
```sql
CREATE TABLE players (
  id            TEXT PRIMARY KEY,              -- "p_" + ULID
  auth_kind     TEXT NOT NULL DEFAULT 'save',  -- 1st は 'save' のみ（将来の外部認証用に列だけ用意）
  auth_key      TEXT NOT NULL,                 -- save: セーブ ID（UUID v4）
  display_name  TEXT NOT NULL,
  token_hash    TEXT NOT NULL,                 -- SHA-256 hex
  banned        INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);
CREATE UNIQUE INDEX idx_players_auth ON players(auth_kind, auth_key);
CREATE UNIQUE INDEX idx_players_token ON players(token_hash);

CREATE TABLE weeks (
  id                  TEXT PRIMARY KEY,        -- 月曜 JST の日付 "YYYY-MM-DD"
  starts_at           INTEGER NOT NULL,
  ends_at             INTEGER NOT NULL,
  champion_lineup     TEXT NOT NULL,           -- Lineup JSON（leaderId, deck, rounds[5]）
  champion_name       TEXT NOT NULL,
  champion_player_id  TEXT,                    -- 初期チャンピオンは NULL
  status              TEXT NOT NULL CHECK (status IN ('open','closed')),
  closed_at           INTEGER
);

CREATE TABLE attempts (
  id                 TEXT PRIMARY KEY,         -- "a_" + ULID
  player_id          TEXT NOT NULL REFERENCES players(id),
  week_id            TEXT NOT NULL REFERENCES weeks(id),
  seed               INTEGER NOT NULL,         -- 0..2^32-1
  deck               TEXT NOT NULL,            -- JSON
  rules_version      TEXT NOT NULL,
  rounds_completed   INTEGER NOT NULL DEFAULT 0,
  round_results      TEXT NOT NULL DEFAULT '[]',  -- JSON（§4.5 の要約の配列）
  status             TEXT NOT NULL CHECK (status IN ('active','finished','submitted','rejected','abandoned')),
  created_at         INTEGER NOT NULL,
  updated_at         INTEGER NOT NULL
);
CREATE INDEX idx_attempts_player_week ON attempts(player_id, week_id);

CREATE TABLE entries (
  id                TEXT PRIMARY KEY,          -- "e_" + ULID
  week_id           TEXT NOT NULL REFERENCES weeks(id),
  player_id         TEXT NOT NULL REFERENCES players(id),
  attempt_id        TEXT NOT NULL UNIQUE REFERENCES attempts(id),
  round_wins        INTEGER NOT NULL,
  round_losses      INTEGER NOT NULL,
  towers_destroyed  INTEGER NOT NULL,
  own_tower_hp      INTEGER NOT NULL,
  leader_id         TEXT NOT NULL,
  deck              TEXT NOT NULL,             -- JSON
  lineup            TEXT NOT NULL,             -- A 側 5R 配置（チャンピオン化に使う）
  replay_key        TEXT NOT NULL,             -- R2 キー
  rules_version     TEXT NOT NULL,
  submitted_at      INTEGER NOT NULL,
  UNIQUE (week_id, player_id)
);
CREATE INDEX idx_entries_rank ON entries(week_id, round_wins DESC, towers_destroyed DESC, own_tower_hp DESC, submitted_at ASC);

CREATE TABLE rejections (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  attempt_id  TEXT NOT NULL,
  player_id   TEXT NOT NULL,
  check_id    TEXT NOT NULL,                   -- "C4_DAMAGE" など
  detail      TEXT NOT NULL,                   -- JSON
  created_at  INTEGER NOT NULL
);
CREATE INDEX idx_rejections_player ON rejections(player_id, created_at);
```
- 残り回数 = 5 − `attempts`（その週・そのプレイヤー、status 問わず）の件数。
- 記録の置き換え：新しい記録が既存より上位なら、既存の R2 オブジェクトを削除して行を UPDATE。下位なら R2 に保存せず `isBest:false` を返す。
- R2 キー：`replays/<weekId>/<entryId>.json.gz`。

---

## 12. 環境・バインディング（`server/wrangler.toml`）
```toml
name = "trinity-siege-api"
main = "src/index.ts"
compatibility_date = "2026-11-01"

[limits]
cpu_ms = 30000                       # 静的チェック用（Workers Paid が必要。未決 1 参照）

[[d1_databases]]
binding = "DB"
database_name = "trinity-siege"
database_id = "<wrangler d1 create の出力を記入>"
migrations_dir = "migrations"

[[r2_buckets]]
binding = "REPLAYS"
bucket_name = "trinity-siege-replays"

[triggers]
crons = ["0 15 * * 0"]

[vars]
RULES_CODE_VERSION = "1"
MIN_CLIENT_VERSION = "1.0.0"
ATTEMPTS_PER_WEEK = "5"
RANKING_LIMIT = "50"

[[ratelimits]]
name = "RL_REGISTER"
namespace_id = "7001"
simple = { limit = 3, period = 60 }

[[ratelimits]]
name = "RL_API"
namespace_id = "7002"
simple = { limit = 60, period = 60 }

[[ratelimits]]
name = "RL_SUBMIT"
namespace_id = "7003"
simple = { limit = 2, period = 60 }

[observability]
enabled = true
```
- シークレット：`ADMIN_TOKEN` のみ（`wrangler secret put ADMIN_TOKEN`）。ローカルは `server/.dev.vars`（Git 管理外）に書く。
- クライアント設定：`data/net.json` = `{ "baseUrl": "https://trinity-siege-api.<sub>.workers.dev", "timeoutSec": 15 }`。

---

## 13. ディレクトリ（`server/`）
```text
server/
  package.json            # scripts: dev, test, build, deploy, sync-rules, db:migrate:local, db:migrate:remote
  tsconfig.json
  wrangler.toml
  vitest.config.ts        # @cloudflare/vitest-pool-workers
  migrations/0001_init.sql
  scripts/sync-rules.mjs
  src/
    index.ts              # fetch（ルーター）と scheduled（週替わり）
    router.ts             # パス → ハンドラ
    auth.ts               # token 発行・検証、管理トークン
    errors.ts             # §5 のエラー型
    weeks.ts              # 週 ID 計算（JST）、週の作成、週替わり
    players.ts            # 登録・表示名
    attempts.ts           # 挑戦開始・ラウンド報告
    submit.ts             # 送信・展開・保存・ランキング更新
    ranking.ts
    replay.ts
    admin.ts
    names.ts              # 表示名ルール・NG ワード
    ngwords.txt
    validate/
      schema.ts           # zod スキーマ
      rules.ts            # 同梱データの整数化
      entities.ts         # §6.1 の実体 ID・初期状態
      checks.ts           # C0〜C11
      hash.ts             # 正規化 JSON・SHA-256
    rules/                # sync-rules が生成（コミットする）
  test/
    fixtures/             # Godot の tools/export_challenge_fixture.gd が出力する正しい記録と改ざん版
    api.test.ts
    validate.test.ts
    weeks.test.ts
```
- 依存：`zod`、`ulid`（または自前の ULID）。開発：`wrangler`、`typescript`、`vitest`、`@cloudflare/vitest-pool-workers`。

---

## 14. ローカル開発・テスト
- 起動：`cd server && npm install && npm run db:migrate:local && npm run dev`（`wrangler dev`。D1・R2 はローカルの Miniflare 上）。Godot は `data/net.local.json`（`baseUrl = http://127.0.0.1:8787`）があればそちらを優先する。
- Cron の手動実行：`curl "http://127.0.0.1:8787/__scheduled?cron=0+15+*+*+0"`（`wrangler dev --test-scheduled`）。
- テスト（vitest + Miniflare）で最低限確認すること：
  1. 登録・再登録（古い token の失効、同じ saveId が 1 行にまとまる）・表示名ルール・NG ワード。
  2. 回数：5 回で `NO_ATTEMPTS_LEFT`、進行中の attempt の再取得で回数が減らない。
  3. 段階公開：R n を報告するまで R n+1 の配置が返らない、順序違反で 409。
  4. 静的チェック：正しい記録（Godot 出力のフィクスチャ）が通り、改ざん版（ダメージ +2%、攻撃間隔短縮、レーン越え攻撃、コスト超過、チャンピオン配置の改変、シード違い、勝敗の書き換え、チャンピオン側の攻撃イベント削除）がそれぞれ想定した C 番号で落ちる。
  5. ランキングの並び順と、同一プレイヤーの記録置き換え。
  6. 週替わり：1 位がチャンピオンになる、勝者 0 人で引き継ぎ、2 回実行しても結果が同じ。
  7. 制限：8 MB 超で 413、レート制限で 429。
- フィクスチャ生成：`godot --headless --path . -s res://tools/export_challenge_fixture.gd`（固定シードでチャンピオン＝master_01 と対戦し、勝つ配置の記録を `server/test/fixtures/valid_win.json` に出力）。

---

## 15. デプロイ手順（実装完了後に実行。今は実行しない）
1. `npx wrangler login`（ブラウザでオーナーが承認）→ `npx wrangler whoami` でアカウント確認。
2. `npx wrangler d1 create trinity-siege` → 出力の `database_id` を wrangler.toml に記入。
3. `npx wrangler r2 bucket create trinity-siege-replays`。
4. `npm run db:migrate:remote`（= `wrangler d1 migrations apply trinity-siege --remote`）。
5. `npx wrangler secret put ADMIN_TOKEN`（十分長い乱数）。
6. `npm run deploy`（sync-rules → `wrangler deploy`）。
7. 表示された URL を `data/net.json` の `baseUrl` に設定し、クライアントをビルド。
8. 確認：`GET /v1/challenge/current` が master_01 のチャンピオンを返すこと。
- 既存のアルカナ系の Worker・DB・バケットには一切触れない（名前がすべて `trinity-siege` で始まる別資源）。

---

## 未決（ユーザー確認待ち）
1. **Workers の有料プラン（Workers Paid、月 5 ドル）**：1 ラウンド最大数万イベントの静的チェックは、無料プランの CPU 上限（1 リクエスト 10ms）に収まらない。有料プランで `cpu_ms = 30000` にする前提で設計した。無料のままにする場合は、チェック項目を C0〜C3・C9・C11 だけに減らすしかない（不正耐性が大きく下がる）。R2 も有料プランの無料枠内で収まる想定。
2. **wrangler の認証**：2026-11-28 時点でこの PC の wrangler は token 期限切れで未ログイン（`wrangler whoami` が失敗）。デプロイ時に手順 1 の再ログインが必要。
