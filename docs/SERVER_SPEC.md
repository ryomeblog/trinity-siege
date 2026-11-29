# Trinity Siege — 週次チャレンジ サーバー仕様 v1.1（無料プラン版）

対象：DESIGN.md §1.1（週次チャレンジ）・§6（リプレイ）・§7。本書だけで実装できるよう、判断が必要な点はすべて決めてある。
v1.1 の変更（2026-11-28 オーナー決定）：**Cloudflare の無料プランのみで動かす**。不正チェックは軽量版にし、リプレイは「配置とシード」だけを保存して閲覧側の端末で再計算する。R2 は使わない。

---

## 1. 構成
| 要素 | 採用 | 用途 |
|---|---|---|
| 実行環境 | Cloudflare Workers（TypeScript、ES Modules）**Free プラン** | API・軽量チェック・週替わり |
| DB | Cloudflare D1（SQLite、Free 枠） | プレイヤー、週、挑戦、記録、検証報告、レート制限カウンタ |
| 定期実行 | Cron Trigger `0 15 * * SUN`（UTC 日曜 15:00 = **JST 月曜 0:00**） | 週替わり |
| 本人確認 | セーブデータ単位の ID（ログインなし。Steam 連携は 1st では行わない） | §3 |
| 言語 | 日本語のみ（エラーの message も日本語） | |
| アカウント | オーナーの Cloudflare アカウント。名前が `trinity-siege` で始まる新しい Worker・DB を作り、既存のアルカナ系には触れない | |
| URL | `https://trinity-siege-api.<アカウントのサブドメイン>.workers.dev` | クライアントは `data/net.json` の `baseUrl` |

### 1.1 無料枠に収める設計
| Free の制限 | 本サービスでの使い方 |
|---|---|
| CPU 10ms / リクエスト | どの API も JSON 数 KB の検証と D1 数クエリのみ。イベント列は扱わない |
| 10 万リクエスト / 日 | 1 プレイヤー 1 挑戦あたり約 10 リクエスト。上限に達した日は 429 相当で失敗し、クライアントは「混雑中」と表示 |
| D1：読み取り 500 万行・書き込み 10 万行 / 日、容量 5GB | 記録 1 件 約 5KB。週 1 万件でも 50MB |
| Cron 5 個まで | 1 個のみ使用 |
- 有料機能（`[limits] cpu_ms`、Rate Limiting バインディング、R2、Queues、Durable Objects）は**使わない**。

### 1.2 方針
- 戦闘はクライアント（Godot）で計算する。サーバーは**再計算しない**。
- 戦闘は「配置＋シード」から完全に決まる（DESIGN §4.1）。よって**記録＝入力（両陣営の 5R 配置・デッキ・リーダー・試合シード）＋各ラウンドの結果要約**で十分で、誰でも同じ結果を再現できる。
- これを利用し、ランキングの記録を見た（または自動検証した）クライアントが再計算し、申告と食い違えばサーバーに報告する（§6.3）。

---

## 2. 週・挑戦の流れ
```
起動 ─▶ POST /v1/players（セーブ ID を登録 → token 受領。token が無効になったら再実行）
S11 ─▶ GET  /v1/challenge/current           今週の情報・チャンピオン（配置は非公開）・残り回数
挑戦 ─▶ POST /v1/challenge/attempts         回数 -1、attemptId と matchSeed を発行、R1 のチャンピオン配置を返す
各R ─▶ POST /v1/challenge/attempts/{id}/rounds/{n}/complete   R n の配置と結果要約を報告 → R n+1 の配置を受け取る
勝利 ─▶ POST /v1/challenge/attempts/{id}/submit               最終確定 → 軽量チェック → ランキング登録
敗北 ─▶ 何も送らない（挑戦は週末に abandoned。ランキングにも記録にも載らない）
閲覧 ─▶ GET  /v1/challenge/ranking  /  GET /v1/challenge/entries/{entryId}/replay（入力 JSON）
検証 ─▶ POST /v1/challenge/entries/{entryId}/verify            再計算の結果を報告
```
- チャンピオンの配置はラウンドごとに段階的に返す（R n を報告しないと R n+1 の配置は取得できない）。
- 1 挑戦は 5 ラウンドすべて実施する（DESIGN §2）。
- 週 ID は**その週の月曜（JST）の日付** `YYYY-MM-DD`。期間は `月曜 0:00 JST` 以上 `翌月曜 0:00 JST` 未満。
- ラウンド n のシード = DESIGN §4.1 の `ハッシュ(試合シード, ラウンド番号)`（関数は `core/fixed` と同じ。サーバーは計算しない）。

---

## 3. 認証（セーブデータ単位、ログインなし）
- **セーブ ID**：クライアントが初回起動時に UUID v4 を生成し、`user://save.json` の `challenge.saveId` に保存する。セーブデータを消すと別プレイヤーになる（仕様として許容）。
- 初めて S11 を開いたとき、表示名が未設定なら入力させてから `POST /v1/players` に `{ "saveId": "<uuid v4>", "displayName": "..." }` を送る。
- 同じ `saveId` の行があれば token を発行し直し（古い token は無効、表示名は保存済みのまま）、なければ新規作成。
- `token`：32 バイトの乱数を base64url（43 文字）。D1 には **SHA-256 のハッシュだけ**保存。クライアントは `challenge.token` に保存。
- 以降のリクエストは `Authorization: Bearer <token>`。`401` なら `POST /v1/players` で取り直して 1 回だけ再試行。
- 表示名のルール違反は `400`（details.field=`displayName`）。変更は `PATCH /v1/players/me`（S10 アカウント）。
- players に `auth_kind`（1st は常に `'save'`）と `auth_key` を持たせ、将来の外部認証に備える。
- 全リクエストに `X-TS-Client: <クライアント版 例 1.0.0>`。`MIN_CLIENT_VERSION` 未満は `426 CLIENT_OUTDATED`。
- 管理用 API は `X-Admin-Token: <ADMIN_TOKEN シークレット>`。

---

## 4. API（すべて JSON、UTF-8。日時は UNIX ミリ秒）

### 4.1 POST `/v1/players` — 登録・再登録
```json
{ "saveId": "8f1c2d4e-...-uuid4", "displayName": "ルミア推し" }
// 201（新規）/ 200（既存・token 再発行）
{ "playerId": "p_01J...", "token": "Qk3...43chars", "displayName": "ルミア推し" }
```
- 既存プレイヤーの再登録では `displayName` を無視し、保存済みの名前を返す。
- 登録は IP ごとに 1 時間 10 回まで（`rate_counters` で数える。超過は `429 RATE_LIMITED`）。

### 4.2 PATCH `/v1/players/me` — 表示名の変更
```json
{ "displayName": "新しい名前" }            // → 200 { "displayName": "新しい名前" }
```

### 4.3 GET `/v1/challenge/current`
```json
{
  "weekId": "2026-11-30", "startsAt": 1795964400000, "endsAt": 1796569200000,
  "rulesVersion": "1-3fa9c0d27b114e55",
  "champion": { "name": "[チャンピオン名]", "leaderId": "lumia",
                "deck": ["guardian","healer","wizard","assassin","slime"],
                "challengers": 128, "defeatedBy": 3, "isMe": false },
  "me": { "attemptsUsed": 2, "attemptsLeft": 3, "activeAttemptId": null, "bestEntryId": "e_01J..." }
}
```
- `isMe` = 今週のチャンピオンが自分の記録から作られたとき true（`weeks.champion_player_id` = 自分）。称号「週の覇者」の判定に使う。
- `challengers` = 今週 1 回以上挑戦したプレイヤー数、`defeatedBy` = 今週ランキングに載った（`status='ok'` の記録を持つ）プレイヤー数。

### 4.4 POST `/v1/challenge/attempts` — 挑戦開始
```json
{ "rulesVersion": "1-3fa9c0d27b114e55", "leaderId": "lumia", "deck": ["guardian","healer","wizard","assassin","archer"] }
// 201
{ "attemptId": "a_01J...", "matchSeed": 2836491027, "round": 1,
  "championPlacements": [ {"unit":"slime","lane":0,"row":0}, {"unit":"assassin","lane":1,"row":1} ] }
```
- 進行中（`active`）の挑戦があれば新規作成せず**それを返す**（`200`、`round` は次に戦うラウンド、`championPlacements` はそのラウンドのもの）。回数が二重に減らない。
- 残り 0 回は `403 NO_ATTEMPTS_LEFT`。`leaderId` が有効なリーダーでない、またはデッキがそのリーダーの使用可能ユニット 5 種（重複なし）でなければ `422 VALIDATION_FAILED`（C1）。

### 4.5 POST `/v1/challenge/attempts/{attemptId}/rounds/{n}/complete`
```json
{ "placements": [ {"unit":"guardian","lane":1,"row":0} ],
  "result": { "winner": "A", "reason": "towers", "destroyed": [2,1],
              "towerHp": [[3052,0,1203,4824],[0,3052,0,4824]], "ticks": 1800, "eventsHash": "9b1e...64hex" } }
// 200（n < 5）
{ "round": 2, "championPlacements": [ ... ] }
// 200（n = 5）
{ "finished": true, "challengeWon": true }
```
- `n` は 1 から順番に。飛ばし・重複は `409 ROUND_OUT_OF_ORDER`。
- ここで §6.2 の C2（配置）と C3（結果の妥当性）を**ラウンドごとに**実施し、失敗なら `422 VALIDATION_FAILED`、attempt は `rejected`。
- 要約は `attempts.round_results` に保存。
- `challengeWon` = 勝ちラウンド数 > 負けラウンド数（引分は数えない）。`false` ならクライアントは送信せず終了。
- 用語：A = 挑戦者、B = チャンピオン。`towerHp[side]` は `[左サイド, 中央, 右サイド, メイン]` の残 HP。`winner` は `"A" | "B" | "draw"`、`reason` は `"main" | "towers" | "sudden" | "draw"`。`eventsHash` はクライアントのイベント列ハッシュ（TECH_ARCH §3。検証報告の照合に使う）。

### 4.6 POST `/v1/challenge/attempts/{attemptId}/submit` — 勝利の確定
```json
{ "attemptId": "a_01J...", "weekId": "2026-11-30", "rulesVersion": "1-3fa9c0d27b114e55" }
// 201
{ "entryId": "e_01J...", "rank": 4, "isBest": true }
```
- 送信内容は確認用の 3 項目だけ。記録の本体は §4.5 で報告済みの 5R 分（サーバー側に揃っている）。
- §6.2 の C0・C1・C4 を実施。失敗なら `422`。
- 同じ attempt の再送は `409 ALREADY_SUBMITTED`。`rounds_completed < 5` は `409 ROUND_OUT_OF_ORDER`。勝利でなければ `409 NOT_A_WIN`。

### 4.7 GET `/v1/challenge/ranking?week=<weekId>&limit=50`
```json
{ "weekId": "2026-11-30", "entries": [
  { "rank": 1, "entryId": "e_01J...", "displayName": "[挑戦者A]", "roundWins": 4, "roundLosses": 1,
    "towersDestroyed": 9, "ownTowerHp": 41203, "submittedAt": 1796000000000,
    "verified": 3, "status": "ok" } ],
  "me": { "rank": 12, "entryId": "e_01J..." } }
```
- `week` 省略時は今週。`limit` は 1〜50（既定 50）。`status='suspect'` の記録は並べない（`me` には出す）。
- `verified` = 一致報告をした別プレイヤーの数（S11 の行に ✔ と数を表示）。

### 4.8 GET `/v1/challenge/entries/{entryId}/replay`
```json
{ "entryId": "e_01J...", "weekId": "2026-11-30", "rulesVersion": "1-3fa9c0d27b114e55",
  "matchSeed": 2836491027, "leaderId": "lumia", "deck": ["guardian","healer","wizard","assassin","archer"],
  "championLeaderId": "lumia", "championDeck": ["guardian","healer","wizard","assassin","slime"],
  "rounds": [ { "index": 1, "placementsA": [...], "placementsB": [...], "result": { ...§4.5 と同じ... } } ] }
```
- クライアントはこの入力からローカルで戦闘を計算して再生する（履歴のリプレイと同じ方式。DESIGN §6）。
- 閲覧はランキング 50 位以内の記録と自分の記録。それ以外は `404`。
- 記録の `rulesVersion` が現行と違うときも返す（クライアントは「ルールが更新されたため再生できません」と表示）。

### 4.9 POST `/v1/challenge/entries/{entryId}/verify` — 再計算結果の報告
```json
{ "rulesVersion": "1-3fa9c0d27b114e55",
  "rounds": [ { "index": 1, "result": { ...再計算した要約（§4.5 と同じ形）... } } ] }
// 200
{ "match": true, "status": "ok", "verified": 4 }
```
- サーバーは送られた 5R の要約を、記録の要約と項目ごとに比較する（`winner, reason, destroyed, towerHp, ticks, eventsHash` が全一致で一致）。
- 1 プレイヤーにつき 1 記録 1 回（`verifications` の主キー）。再送は上書き。自分の記録は報告できない（`403`）。`rulesVersion` が記録と違う報告は無視（`409 RULES_MISMATCH`）。
- 判定（§6.3）：不一致報告が**別々の 2 人以上**になったら `status='suspect'`。

### 4.10 管理 API（`X-Admin-Token` 必須）
| メソッド | パス | 内容 |
|---|---|---|
| POST | `/v1/admin/players/{playerId}/ban` | `{ "banned": true }`。BAN は API 全般 `403 BANNED`、記録はランキングから除外 |
| POST | `/v1/admin/entries/{entryId}/status` | `{ "status": "ok" \| "suspect" }`。誤報告で疑われた記録の復帰、または手動除外 |
| POST | `/v1/admin/weeks/{weekId}/champion` | `{ "entryId": "e_..." }` または `{ "lineup": <Lineup JSON> }` でチャンピオンを手動設定 |
| POST | `/v1/admin/rollover` | 週替わりを手動実行（Cron 失敗時の保険。冪等） |
| GET | `/v1/admin/suspects?week=<weekId>` | 疑わしい記録と報告の一覧 |

---

## 5. エラー
形式：`{ "error": { "code": "NO_ATTEMPTS_LEFT", "message": "今週の挑戦回数を使い切りました", "details": {} } }`
| HTTP | code | 条件 |
|---|---|---|
| 400 | BAD_REQUEST | JSON・スキーマ不正、表示名ルール違反（details.field） |
| 401 | UNAUTHORIZED | token なし・無効 |
| 403 | BANNED | BAN 済み |
| 403 | NO_ATTEMPTS_LEFT | 週 5 回を使い切り |
| 403 | FORBIDDEN | 自分の記録への検証報告など |
| 404 | NOT_FOUND | 対象なし・閲覧権限なし |
| 409 | RULES_MISMATCH | `rulesVersion` が現行（または記録）と違う（details.server） |
| 409 | WEEK_CLOSED | attempt の週が終了済み |
| 409 | ROUND_OUT_OF_ORDER | ラウンド報告の順序違反、未完了での送信 |
| 409 | ALREADY_SUBMITTED | 送信済み・却下済み |
| 409 | NOT_A_WIN | 挑戦者の勝利になっていない |
| 413 | PAYLOAD_TOO_LARGE | ボディ 64KB 超 |
| 422 | VALIDATION_FAILED | 軽量チェック失敗（details：`{ "check": "C2_PLACEMENT", "round": 3, "reason": "..." }`） |
| 426 | CLIENT_OUTDATED | クライアント版が古い |
| 429 | RATE_LIMITED | 登録の回数超過、または Cloudflare の日次上限 |
| 500 | INTERNAL | 想定外。Workers Logs に記録 |

クライアント表示：409 RULES_MISMATCH / 426 は「ゲームを最新版に更新してください」、429 は「混雑しています。時間をおいて再度お試しください」、それ以外は message をそのまま表示。通信できないときは S11 全体を「オフライン」表示（DESIGN §1、UI_SPEC S01）。

---

## 6. 不正対策（軽量チェック＋再計算による報告）

### 6.1 前提
- `units`, `leaders`, `rules`（ラウンドコスト）、`towers`（最大 HP）を同梱データから読む（§9）。

### 6.2 チェック項目（サーバー）
| ID | いつ | 失敗条件 |
|---|---|---|
| C0_FORMAT | 全 API | zod スキーマ不一致、ボディ 64KB 超、未知のキー |
| C1_META | 挑戦開始・送信 | `rulesVersion`≠現行、`weekId`≠attempt の週、デッキがリーダーの使用可能ユニット外・重複あり・5 種でない |
| C2_PLACEMENT | ラウンド報告 | ユニットがデッキ外、合計コスト > `roundCosts[n-1]`、`lane`∉0..2、`row`∉0..2、配置数 0〜40 の範囲外 |
| C3_RESULT | ラウンド報告 | 要約の妥当性（`destroyed[A]` = A が壊した B のタワー数、`towerHp[s]` = s 側の残 HP）：`destroyed[A]` = `towerHp[B]` の 0 の個数、`destroyed[B]` = `towerHp[A]` の 0 の個数。各 HP が 0〜定義の最大 HP。`ticks` ∈1..2800（通常 1800 ＋ サドンデス最大 1000：最大 HP 4824 ÷ 100 × 20 Tick）。理由ごと：`main` → 敗者のメイン HP=0 かつ勝者のメイン HP>0／`towers` → `ticks ≤ 1800` かつ 勝者の破壊数 > 敗者の破壊数／`sudden` → 勝者の破壊数 > 敗者の破壊数（サドンデスでは同じ HP の塔が同じ Tick に複数倒れることがあるため、差は 1 とは限らない）／`draw` → `winner="draw"` かつ（破壊数が同数、または両メイン HP=0）。`eventsHash` が 64 桁の 16 進 |
| C4_SUMMARY | 送信 | 5 ラウンド報告済み、勝ちラウンド数 > 負けラウンド数 |

### 6.3 再計算による報告（クライアント＋サーバー）
- **自動検証**：S11 を開いたとき、クライアントはランキング上位 3 件のうち未検証のもの（自分以外）の入力（§4.8）を取得し、裏でシミュレーター（描画なし）を回して 5R の要約を求め、`/verify` に報告する。1 件の計算は数百 ms 以内（DESIGN §9 の性能目標の範囲）。
- **閲覧時の検証**：S12 で挑戦者の記録を再生したときも同様に報告する。
- **判定**：
  - 不一致報告が別々の 2 人以上 → `status='suspect'`（ランキングから外れ、チャンピオンにもならない）。
  - 一致報告は `verified` として数え、ランキングに ✔ で表示。
  - 誤報告（悪意ある不一致報告）への対策：管理 API で記録を `ok` に戻せる。不一致報告を 3 件以上出し、そのすべてが後に `ok` へ戻されたプレイヤーは管理者が BAN を判断する（自動 BAN はしない）。
- **限界**：入力（配置・シード）は改ざんできないが、要約を偽った記録は誰かが再計算するまで残る。上位 3 件は S11 を開いた全員が検証するため、ランキング上位の偽装は短時間で検出される。

---

## 7. 制限
| 項目 | 値 |
|---|---|
| リクエストボディ | ≤ 64 KB |
| 1 ラウンドの配置数 | 0〜40（コスト 30・最安 3 で最大 10 配置。余裕を持たせた上限） |
| 登録 `POST /v1/players` | IP ごと 10 回 / 1 時間（D1 `rate_counters`） |
| 週の挑戦回数 | 5（`ATTEMPTS_PER_WEEK`） |
| ランキング表示 | 上位 50（`RANKING_LIMIT`） |
| 検証報告 | 1 プレイヤー × 1 記録につき 1 件（上書き） |

---

## 8. 表示名
- 前処理：NFKC 正規化 → 前後の空白を除去 → 連続空白を 1 つに。
- 長さ：1〜12 文字（書記素単位。`Intl.Segmenter`）。
- 使える文字：文字（全言語）・数字・空白・`ー・_-.`。制御文字・絵文字・記号は不可（`400`, details.field=`displayName`, reason=`chars`）。
- NG ワード：`server/src/ngwords.txt`（1 行 1 語、UTF-8）。正規化後の名前をカタカナ→ひらがな・英字小文字・空白除去した文字列に、同じ変換をした NG 語が部分一致すれば `400`（reason=`ng`）。初期内容は実装時に一般的な不適切語（性的・差別・暴力）を登録し、以後オーナーが追記する。
- 重複は許可。

---

## 9. ルールデータと rulesVersion
- `server/scripts/sync-rules.mjs` が `data/units.json`, `data/towers.json`, `data/leaders.json`, `data/rules.json`, `data/lineups/master_01.json` を `server/src/rules/` にコピーし、`rulesVersion.ts` を生成する。`npm run build`・`npm test`・`npm run deploy` の前に自動実行。
- `rulesVersion = "<RULES_CODE_VERSION>-" + SHA256(units.json のバイト列 + "\n" + towers.json + "\n" + leaders.json + "\n" + rules.json).hex の先頭 16 文字`。Godot 側（`core/data/GameData`）も同じ計算をする。`RULES_CODE_VERSION` は戦闘ルールのコードを変えたときに上げる整数（初期 1、`core/battle` とサーバーの両方に定数で持つ）。
- ルールを変えたら：クライアントとサーバーを同時に更新。新しい挑戦は新ルールで受け付け、旧ルールは `409 RULES_MISMATCH`。

---

## 10. 週替わり（Cron `0 15 * * SUN`）
1. 終了する週 W（`status='open'` かつ `ends_at ≤ now`）を取得。なければ何もしない（冪等）。
2. W のランキング 1 位（`status='ok'`、BAN 除外）を取得。
   - あり：その記録の `deck`・リーダー・**5 ラウンド分の A 側配置**から Lineup を作り、次週のチャンピオンにする（`champion_name` = 表示名、`champion_player_id` = そのプレイヤー）。
   - なし（勝者 0 人）：W のチャンピオンをそのまま次週へ引き継ぐ。
3. 次週の行を `INSERT OR IGNORE` で作成し、W を `closed`。進行中の attempt は `abandoned`。
4. 初回（weeks が空）：`master_01.json` をチャンピオン（`champion_name` = `"Trinity Siege"`）として今週の行を作る。API 側も「今週の行がなければ作る」を同じ関数で行う（Cron 失敗の保険）。
5. 1 回の Cron の処理は D1 クエリ 10 本程度（10ms に収まる）。

ランキング順（DESIGN §1.1）：`round_wins DESC, towers_destroyed DESC, own_tower_hp DESC, submitted_at ASC`。
- `towers_destroyed` = 5R 合計の B 側破壊数、`own_tower_hp` = 5R 合計の A 側残存タワー HP。
- 同じプレイヤーの記録は週に 1 件（より良い記録で置き換え）。

---

## 11. D1 スキーマ（`server/migrations/0001_init.sql`）
```sql
CREATE TABLE players (
  id            TEXT PRIMARY KEY,              -- "p_" + ULID
  auth_kind     TEXT NOT NULL DEFAULT 'save',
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
  champion_player_id  TEXT,
  status              TEXT NOT NULL CHECK (status IN ('open','closed')),
  closed_at           INTEGER
);

CREATE TABLE attempts (
  id                 TEXT PRIMARY KEY,         -- "a_" + ULID
  player_id          TEXT NOT NULL REFERENCES players(id),
  week_id            TEXT NOT NULL REFERENCES weeks(id),
  seed               INTEGER NOT NULL,         -- 0..2^32-1（crypto.getRandomValues）
  deck               TEXT NOT NULL,            -- JSON
  leader_id          TEXT NOT NULL,
  rules_version      TEXT NOT NULL,
  rounds_completed   INTEGER NOT NULL DEFAULT 0,
  rounds             TEXT NOT NULL DEFAULT '[]',  -- JSON：[{index, placementsA, placementsB, result}]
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
  replay            TEXT NOT NULL,             -- §4.8 の JSON（約 3〜6KB）
  rules_version     TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'ok' CHECK (status IN ('ok','suspect')),
  verified_ok       INTEGER NOT NULL DEFAULT 0,
  verified_ng       INTEGER NOT NULL DEFAULT 0,
  submitted_at      INTEGER NOT NULL,
  UNIQUE (week_id, player_id)
);
CREATE INDEX idx_entries_rank ON entries(week_id, status, round_wins DESC, towers_destroyed DESC, own_tower_hp DESC, submitted_at ASC);

CREATE TABLE verifications (
  entry_id    TEXT NOT NULL REFERENCES entries(id),
  player_id   TEXT NOT NULL REFERENCES players(id),
  match       INTEGER NOT NULL,                -- 1 一致 / 0 不一致
  rounds      TEXT NOT NULL,                   -- 報告された要約 JSON
  created_at  INTEGER NOT NULL,
  PRIMARY KEY (entry_id, player_id)
);

CREATE TABLE rejections (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  attempt_id  TEXT NOT NULL,
  player_id   TEXT NOT NULL,
  check_id    TEXT NOT NULL,                   -- "C2_PLACEMENT" など
  detail      TEXT NOT NULL,                   -- JSON
  created_at  INTEGER NOT NULL
);

CREATE TABLE rate_counters (
  key         TEXT PRIMARY KEY,                -- "register:<IP>:<YYYYMMDDHH>"
  count       INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL
);
```
- 残り回数 = 5 − その週・そのプレイヤーの `attempts` 件数（status 問わず）。
- `verified_ok` / `verified_ng` は `verifications` から再集計して更新（報告のたびに 2 クエリ）。
- `rate_counters` の期限切れ行は週替わりの Cron で削除。

---

## 12. 環境・バインディング（`server/wrangler.toml`）
```toml
name = "trinity-siege-api"
main = "src/index.ts"
compatibility_date = "2026-11-01"

[[d1_databases]]
binding = "DB"
database_name = "trinity-siege"
database_id = "<wrangler d1 create の出力を記入>"
migrations_dir = "migrations"

[triggers]
crons = ["0 15 * * SUN"]

[vars]
RULES_CODE_VERSION = "1"
MIN_CLIENT_VERSION = "1.0.0"
ATTEMPTS_PER_WEEK = "5"
RANKING_LIMIT = "50"
SUSPECT_THRESHOLD = "2"

[observability]
enabled = true
```
- シークレット：`ADMIN_TOKEN` のみ（`wrangler secret put ADMIN_TOKEN`）。ローカルは `server/.dev.vars`（Git 管理外）。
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
    router.ts
    auth.ts               # token 発行・検証、管理トークン
    errors.ts             # §5
    ratelimit.ts          # rate_counters
    weeks.ts              # 週 ID（JST）、週の作成、週替わり
    players.ts            # 登録・表示名
    attempts.ts           # 挑戦開始・ラウンド報告（C2, C3）
    submit.ts             # 確定（C1, C4）・記録作成・ランキング更新
    ranking.ts
    replay.ts             # 入力 JSON を返す
    verify.ts             # 検証報告・suspect 判定
    admin.ts
    names.ts              # 表示名ルール・NG ワード
    ngwords.txt
    validate/
      schema.ts           # zod スキーマ
      rules.ts            # 同梱データ
      checks.ts           # C0〜C4
    rules/                # sync-rules が生成（コミットする）
  test/
    fixtures/             # Godot の tools/export_challenge_fixture.gd が出力する記録
    api.test.ts
    checks.test.ts
    verify.test.ts
    weeks.test.ts
```
- 依存：`zod`、`ulid`。開発：`wrangler`、`typescript`、`vitest`、`@cloudflare/vitest-pool-workers`。

---

## 14. ローカル開発・テスト
- 起動：`cd server && npm install && npm run db:migrate:local && npm run dev`（`wrangler dev`、D1 はローカル）。Godot は `data/net.local.json`（`baseUrl = http://127.0.0.1:8787`）があれば優先する。
- Cron の手動実行：`wrangler dev --test-scheduled` で起動し `curl "http://127.0.0.1:8787/__scheduled?cron=0+15+*+*+0"`。
- テストで確認すること：
  1. 登録・再登録（古い token の失効、同じ saveId が 1 行）・表示名ルール・NG ワード・登録のレート制限。
  2. 回数：5 回で `NO_ATTEMPTS_LEFT`、進行中の attempt の再取得で回数が減らない。
  3. 段階公開：R n を報告するまで R n+1 の配置が返らない、順序違反で 409。
  4. 軽量チェック：正しい記録（Godot 出力のフィクスチャ）が通り、改ざん版（コスト超過、デッキ外ユニット、ありえない HP、破壊数と HP の矛盾、勝敗の書き換え、ルール版違い）が想定の C 番号で落ちる。
  5. 検証報告：一致・不一致の集計、別々の 2 人の不一致で suspect、同じ人の重複報告は 1 件扱い、自分の記録は 403。suspect はランキングと週替わりの対象外。
  6. ランキングの並び順と、同一プレイヤーの記録置き換え。
  7. 週替わり：1 位がチャンピオンになる、勝者 0 人で引き継ぎ、2 回実行しても結果が同じ。
  8. 64KB 超で 413。
  9. 各ハンドラの CPU 時間が 10ms 未満であること（`wrangler dev` のログと、テスト内で 1 リクエストあたりの処理を計測）。
- フィクスチャ生成：`godot --headless --path . -s res://tools/export_challenge_fixture.gd`（固定シードで master_01 と対戦し、勝つ配置の 5R 要約と replay JSON を `server/test/fixtures/valid_win.json` に出力）。
- クライアント側の決定論テスト：fixture の replay JSON を Godot で再計算した要約が、fixture の要約と一致すること（`tests/run_tests.gd`）。これが自動検証（§6.3）の前提。

---

## 15. デプロイ手順（実装完了後に実行）
1. `npx wrangler login`（ブラウザでオーナーが承認）→ `npx wrangler whoami`。※ 2026-11-28 時点でこの PC の認証は期限切れ。デプロイ時に再ログインする。
2. `npx wrangler d1 create trinity-siege` → `database_id` を wrangler.toml に記入。
3. `npm run db:migrate:remote`。
4. `npx wrangler secret put ADMIN_TOKEN`（十分長い乱数）。
5. `npm run deploy`（sync-rules → `wrangler deploy`）。
6. 表示された URL を `data/net.json` の `baseUrl` に設定し、クライアントをビルド。
7. 確認：`GET /v1/challenge/current` が master_01 のチャンピオンを返すこと。
- 既存のアルカナ系の Worker・DB には触れない。Free プランの Worker 数・D1 数の上限に当たった場合だけ、オーナーの許可（2026-11-28 に「止めて良い」と受領済み）に基づき、どれを止めるかを確認してから作業する。

---

## 未決
なし（2026-11-28 時点）。
