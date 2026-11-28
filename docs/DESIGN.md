# Trinity Siege — 詳細設計書 v0.1

企画書 GAME_CONCEPT.md を規範とする。以下の未指定事項は実装用の暫定提案であり、バランス検証後に確定する。

## 1. 画面遷移
|ID|画面|機能・遷移|
|---|---|---|
|S01|ホーム|対戦、デッキ、防衛設定、リプレイ、設定|
|S02|リーダー|初期1人、能力・タワー表示、決定→S03|
|S03|デッキ|6種から5種選択、詳細、保存（5種必須）|
|S04|防衛設定|R1〜5の配置保存、全ラウンド有効時のみ公開|
|S05|マッチング|相手リーダー・デッキ・レート、開始/取消|
|S06|配置|3レーン×3列、カード選択、配置・削除、残コスト、開始|
|S07|戦闘|操作不可、速度1/2/4、停止、HP、時間、ラウンドスコア|
|S08|ラウンド結果|破壊数、残HP、勝敗理由、次ラウンド/最終結果|
|S09|最終結果|勝敗、全ラウンド履歴、ホーム、リプレイ|
|S10|設定|音量、演出、速度、アカウント|

画面は縦持ち基準、PCでは中央に戦場・右に詳細。配置確定前は取り消し可能。確定後は編集不可。相手配置は確定前に取得可能なクライアントデータに含めない。

## 2. データモデル
```text
UnitDef {id, name, cost, hp, physicalAtk, magicAtk, intervalTicks,
 speed, range, physicalResist, magicResist, count, skillId, targetMode}
TowerDef {id, hp, atk, damageType, intervalTicks, range, targetCount, splashRadius}
LeaderDef {id, allowedUnitIds[], sideTowerId, centerTowerId, mainTowerId}
Deck {ownerId, leaderId, unitIds[5], revision}
Placement {unitId, lane:0..2, row:0..2, order}
Defense {ownerId, deckSnapshot, rounds[5], rulesVersion, revision}
Match {id, attackerId, defenseSnapshotId, rulesVersion, roundIndex, wins[2], status}
RoundInput {matchId, index, placements[], idempotencyKey}
RoundResult {winner, reason, destroyed[2], towerHP[2][4], ticks, eventsHash}
BattleEvent {tick, type, sourceId, targetIds[], amount, position}
```
マスターデータの数値は企画書の表を採用。IDは guardian/healer/wizard/assassin/archer/slime。防衛スナップショットは変更不可。配置コストは召喚組単位で計算。

## 3. 戦場座標・配置
各レーンの論理座標を自陣0〜敵陣32タイルとする暫定案。自陣メイン0、レーン塔5、橋14〜18、敵レーン塔27、敵メイン32。配置位置は自陣側8/10/12（後/中/前）、敵側は鏡映。レーン内に横方向の小さなオフセットを持たせ、スライムを密集配置する。論理座標と描画座標を分離。メインへの距離はレーン別経路の残距離を使う。レーン塔生存中はメインを攻撃できない。

## 4. 戦闘演算
固定20Hz（50ms）、整数HP・固定小数点座標。速度は1秒あたりタイル数。攻撃間隔は秒×20。耐性は百分率整数。最終ダメージは max(1, floor(ATK*(100-resist)/100+0.5))。回復は最大HPで上限、耐性無関係。乱数なし。

各Tick: 生存状態のスナップショット → 対象探索 → 移動/転移 → 攻撃・回復の予約 → 同Tickの効果を集計し同時適用 → 死亡・破壊 → 勝敗判定 → イベント記録。対象が同距離なら配置順・召喚内番号で決定。陣営順による先攻優位を作らない。攻撃は初回射程到達時に可能、以後クールダウン。演出用飛翔時間は初期は判定に影響させない。

### AI
- 共通状態 Idle / Move / Attack / Cast / Heal / Teleport / Dead。対象は生存・同レーン・到達可能であること。現在対象を原則維持し、死亡または射程外で再探索。
- guardian: 建物のみ、接触で完全停止しない。レーン塔→メイン。
- healer: 同レーン負傷味方の最低HP割合（同率なら距離、ID）を回復。対象なしは味方後方を追従。味方不在なら停止。
- wizard: 最寄り敵を優先、いなければ建物。着弾中心半径1.8内の同レーン敵に340魔法。主対象建物の場合も同レーン敵に範囲効果。
- assassin: 敵ユニットが5.5以内で転移可能なら背後0.5タイルへ転移し900物理。境界内にクランプ。転移時間暫定0.15秒、その間対象外。再使用8秒。建物には通常攻撃のみ。
- archer: 発射ごとに射程内の敵を距離順に最大3体選択、3本を3/0/0、2/1/0、1/1/1に割り当て。敵なしなら建物へ3本。各矢を個別に耐性計算。
- slime: 10体個別ID、HP、対象、攻撃CD。各個体は最寄り敵→建物。
- tower: 対応レーンの最寄り敵1体。メインは全レーン対象。初期から稼働。

### 終了判定
同Tick両メイン破壊は引分。片方のみ破壊は即勝利。双方に攻撃可能ユニットがいない、または1800Tickで通常戦闘終了。破壊数比較。同数なら通常行動停止、20Tickごとに残存全塔へ100固定ダメージ。最初の破壊Tickで片側のみ破壊なら反対側勝利、両側なら引分。3勝または5Rで試合終了。引分は勝数加算なし。

## 5. Godot構成
```text
scenes/{Home,LeaderSelect,DeckEdit,DefenseEdit,Battle,RoundResult,MatchResult}.tscn
scripts/core/{BattleSimulator,RoundManager,LaneManager,DamageCalculator,SkillManager,TargetSelector}.gd
scripts/ui/{PlacementManager,CostManager,DeckController}.gd
scripts/view/{BattleView,UnitView,TowerView,ReplayManager}.gd
resources/{units,towers,leaders}/
assets/{characters,towers,arena,vfx,sfx,ui}/
```
BattleSimulator はNode描画や物理エンジンに依存しない。BattleViewはイベントを購読。AnimatedSprite3D/AnimationPlayer、GPUParticles3D、Shaderを使用。カメラは斜め上固定、必要に応じ拡大。速度変更は再生時間のみ変更。

## 6. Motion・素材
全員 Idle/Walk(or Run)/Hit/Death/Victory。ナイト Attack、ヒーラー Heal/Cast、ウィザード Attack/Cast、アサシン Attack/TeleportOut/TeleportIn/SpecialAttack、アーチャー Attack/TripleShot、スライム Attack。タワー Idle/Attack/Hit/Collapse。前後左右の向き（暫定4方向）、透過PNGまたはスプライトシート、足元原点統一。攻撃イベントに合わせてVFXとSFXを再生し、Motionの終了を戦闘判定条件にしない。

## 7. 非同期API・永続化
Firebase Auth / Firestore、信頼できるサーバー実行環境（Cloud Functions等、費用発生可能）。
|操作|入力|検証・結果|
|---|---|---|
|saveDeck|leader, unitIds|5種、重複なし、使用可能|
|publishDefense|deckRevision, rounds|全5R、各コスト上限、座標、所有者|
|createMatch|deckRevision|レート近傍の防衛を選び固定、相手デッキのみ返す|
|submitRound|matchId,index,placements,key|認証、順序、コスト、所属、重複送信防止、サーバー演算|
|getReplay|matchId,round|権限検証、イベントとルール版|
Firestore: users/{uid}, decks/{id}, defenses/{id}, matches/{id}, matches/{id}/rounds/{index}。防衛配置はサーバー専用読み取り。勝敗・レートはクライアント書込禁止。トランザクションで結果と進行を更新。切断後は確定済み結果を再取得し、再抽選不可。レーティングは初期は攻撃側のみ更新する暫定案（防衛側の扱いは要検証）。

## 8. テスト・受入条件
- 5種デッキ、各Rコスト10/15/20/25/30、超過拒否、同名複数、配置リセット。
- レーン間攻撃/回復/転移ゼロ、メインのみ共通対象。
- 物理/魔法耐性、矢3本の配分、スライム10体、回復上限、転移CD、範囲半径。
- 同時死亡/メイン破壊、破壊数比較、サドンデス、引分、3勝早期終了。
- 同じ入力を100回実行しイベントハッシュ一致、陣営反転で対称性確認。
- 1万試合の自動対戦で相性、コスト効率、レーン集中、スライム大量配置、回復重複を検証。ナイト単独の攻城能力やアサシンの初撃順序は特に要調整。
- 最大100スライム/陣営（R5全コスト使用）で性能測定。
- API不正コスト、他人のデータ、再送、切断、旧ルール版を検証。

## 9. 未確定・制約
数値は企画段階であり実測未実施。タワー数値のクラロワ現行値との一致は未確認。配置位置、Tick、転移時間、レート更新は実装用提案。HTMLはUIと簡易戦闘の検証用で、本設計の完全なサーバー演算・正式素材ではない。
