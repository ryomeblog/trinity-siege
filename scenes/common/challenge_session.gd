class_name ChallengeSession
extends RefCounted
## 1 回の挑戦（attempt）の進行とサーバー報告（SERVER_SPEC §4.4〜§4.6、IMPLEMENTATION_PLAN §6.2・§8）。
## MatchFlow から report_round() / submit() が呼ばれる。
## 端末側の記録（SaveData.d.challenge）：
##   activeAttemptId：進行中の attempt
##   activeLog：{attemptId, weekId, matchSeed, leaderId, deck, rounds:[{index, placements, championPlacements, reported}]}
##              （挑戦中にアプリが落ちたとき、再開で前のラウンドを再計算して試合の状態を戻すため）
##   pendingSubmit：送信に失敗したラウンド報告・確定 {kind:"round"|"submit", attemptId, round, weekId, body}。S09・S11 で再送

var api: ChallengeApi
var data: GameData
var store: Object                 # SaveData 相当
var attempt_id: String = ""
var match_seed: int = 0
var week_id: String = ""
var rules_version: String = ""
var first_round: int = 1          # 次に戦うラウンド（再開時は 2 以上）
var first_placements: Array = []  # そのラウンドのチャンピオン配置（Dictionary の配列）
var resumed: bool = false
var champion: Dictionary = {}     # current.champion
var leader_id: String = "lumia"
var deck: Array = []
var controller: MatchController = null   # 設定されていれば、報告の応答で次ラウンドの相手配置を入れる
var challenge_won: bool = false
var submit_result: Dictionary = {}


func _init(api_: ChallengeApi, data_: GameData, store_: Object) -> void:
	api = api_
	data = data_
	store = store_


func _chal() -> Dictionary:
	return store.get("d")["challenge"]


func _save() -> void:
	if store.has_method("save"):
		store.call("save")


func _log() -> Dictionary:
	var l: Variant = _chal().get("activeLog")
	return l if l is Dictionary else {}


## 挑戦開始（または進行中の挑戦の再開）。current は GET current の JSON。
## 失敗時は {"error": ...}（回数消費前のエラー、または通信不可）。
func begin(current: Dictionary, leader: String, deck_ids: Array) -> Dictionary:
	week_id = str(current.get("weekId", ""))
	rules_version = data.rules_version()
	champion = current.get("champion", {})
	# 再開時：送信待ちのラウンド報告があれば先に送る（サーバーのラウンドを進める）
	var pend: Variant = _chal().get("pendingSubmit")
	if pend is Dictionary and str(pend.get("kind", "")) == "round":
		var rr := await resend_pending()
		if ChallengeApi.is_error(rr) and ChallengeApi.is_retryable(rr):
			return rr
	# 進行中の attempt の deck を使う（デッキを変えていても同じ attempt を続ける）
	var lg := _log()
	var me: Dictionary = current.get("me", {}) if current.get("me") is Dictionary else {}
	var active_id := sval(me.get("activeAttemptId"))
	if active_id != "" and str(lg.get("attemptId", "")) == active_id:
		leader = str(lg.get("leaderId", leader))
		deck_ids = lg.get("deck", deck_ids)
	var r := await api.start_attempt(rules_version, leader, deck_ids)
	if ChallengeApi.is_error(r):
		return r
	attempt_id = str(r.get("attemptId", ""))
	match_seed = int(r.get("matchSeed", 0))
	first_round = int(r.get("round", 1))
	first_placements = to_dicts(r.get("championPlacements", []))
	resumed = int(r.get("_status", 201)) == 200 or first_round > 1
	if str(lg.get("attemptId", "")) == attempt_id:
		leader = str(lg.get("leaderId", leader))
		deck_ids = lg.get("deck", deck_ids)
	leader_id = leader
	deck = deck_ids.duplicate()
	if str(lg.get("attemptId", "")) != attempt_id:
		lg = {"attemptId": attempt_id, "weekId": week_id, "matchSeed": match_seed, "leaderId": leader_id, "deck": deck.duplicate(), "rounds": []}
	_set_log_round(lg, first_round, "championPlacements", first_placements)
	_chal()["activeLog"] = lg
	_chal()["activeAttemptId"] = attempt_id
	_chal()["week"] = week_id
	_save()
	return r


## null を "" にする文字列化。
static func sval(v: Variant) -> String:
	return "" if v == null else str(v)


## 配置（Dictionary / Placement の配列）を送信用の Dictionary 配列にする。
static func to_dicts(a: Variant) -> Array:
	var out: Array = []
	if a is Array:
		for p in a:
			if p is Dictionary:
				out.append(ChallengeApi.normalize(p))
			elif p is Placement:
				out.append((p as Placement).to_dict())
	return out


static func _set_log_round(lg: Dictionary, n: int, key: String, value: Variant) -> void:
	var rounds: Array = lg.get("rounds", [])
	lg["rounds"] = rounds
	for r: Dictionary in rounds:
		if int(r.get("index", 0)) == n:
			r[key] = value
			return
	var nr := {"index": n, "placements": [], "championPlacements": [], "reported": false}
	nr[key] = value
	rounds.append(nr)
	rounds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["index"]) < int(b["index"]))


func _log_round(n: int) -> Dictionary:
	for r: Dictionary in _log().get("rounds", []):
		if int(r.get("index", 0)) == n:
			return r
	return {}


## チャンピオンの LineupDef（ラウンドの配置はわかっている分だけ埋める。残りは報告の応答で埋まる）。
func champion_lineup() -> LineupDef:
	var l := LineupDef.new()
	l.id = StringName("challenge_" + week_id)
	l.name = str(champion.get("name", ""))
	l.band = &"master"
	l.leader_id = StringName(str(champion.get("leaderId", "lumia")))
	for u in champion.get("deck", []):
		l.deck.append(StringName(str(u)))
	for n in range(1, first_round + 1):
		var cp: Array = []
		if n == first_round:
			cp = first_placements
		else:
			cp = _log_round(n).get("championPlacements", [])
		l.rounds.append(Placement.list_from(cp))
	return l


## 再開時：前のラウンドを端末の記録から再計算して controller の状態（ラウンド数・勝敗）を戻す。
## 記録が無いラウンドは配置なしとして進める（同じ端末なら通常は起きない）。
func restore_rounds(mc: MatchController) -> void:
	controller = mc
	mc.deck.clear()
	for u in deck:
		mc.deck.append(StringName(str(u)))
	mc.leader_id = StringName(leader_id)
	for n in range(1, first_round):
		var lr := _log_round(n)
		var mine: Array = Placement.list_from(lr.get("placements", []))
		mc.set_opponent_round(n, lr.get("championPlacements", []))
		var sim := BattleSimulator.new(data)
		sim.setup(mc.build_input(mine))
		mc.commit_round(mine, sim.run())
	if first_round <= 5:
		mc.set_opponent_round(first_round, first_placements)


# ---------------------------------------------------------------- ラウンド報告

## MatchFlow.commit から呼ばれる。成功時はサーバーの応答（{round, championPlacements} または {finished, challengeWon}）。
## 失敗時は {"error": ...}。通信できない等の失敗は pendingSubmit に保持し、同じ n で再度呼べば再送する。
func report_round(n: int, placements: Array, summary: Dictionary) -> Dictionary:
	var body := {"placements": to_dicts(placements), "result": ChallengeApi.normalize(summary.duplicate(true))}
	var lg := _log()
	if not lg.is_empty():
		_set_log_round(lg, n, "placements", body["placements"])
		_chal()["activeLog"] = lg
	_save()
	return await _send_round(n, body)


func _send_round(n: int, body: Dictionary) -> Dictionary:
	var r := await api.complete_round(attempt_id, n, body)
	if ChallengeApi.is_error(r):
		var code := ChallengeApi.error_code(r)
		# 前回の送信が実は届いていた（応答だけ失われた）：サーバーは次のラウンドを待っている
		if code == "ROUND_OUT_OF_ORDER" and int(r["error"]["details"].get("expected", 0)) > n:
			return await _recover_after(n)
		if ChallengeApi.is_retryable(r):
			_chal()["pendingSubmit"] = {"kind": "round", "attemptId": attempt_id, "round": n, "weekId": week_id, "body": body}
			_save()
		else:
			_clear_pending()
		return r
	_clear_pending()
	_on_round_ok(n, r)
	return r


## 届いていたラウンドの続き：n < 5 なら attempts の再取得で次の配置を、n = 5 なら勝敗を端末の記録から求める。
func _recover_after(n: int) -> Dictionary:
	_clear_pending()
	if n < 5:
		var r := await api.start_attempt(rules_version, leader_id, deck)
		if ChallengeApi.is_error(r):
			return r
		var out := {"round": int(r.get("round", n + 1)), "championPlacements": to_dicts(r.get("championPlacements", []))}
		_on_round_ok(n, out)
		return out
	var out2 := {"finished": true, "challengeWon": _local_won()}
	_on_round_ok(n, out2)
	return out2


func _local_won() -> bool:
	if controller:
		return controller.wins[0] > controller.wins[1]
	return false


func _on_round_ok(n: int, r: Dictionary) -> void:
	var lg := _log()
	if not lg.is_empty():
		_set_log_round(lg, n, "reported", true)
	if r.has("championPlacements"):
		var nxt := int(r.get("round", n + 1))
		var cp := to_dicts(r["championPlacements"])
		r["championPlacements"] = cp
		if not lg.is_empty():
			_set_log_round(lg, nxt, "championPlacements", cp)
		if controller and controller.opponent_placements(nxt).is_empty() and not cp.is_empty():
			controller.set_opponent_round(nxt, cp)
	if bool(r.get("finished", false)):
		challenge_won = bool(r.get("challengeWon", false))
		_chal()["activeAttemptId"] = ""
		_chal()["activeLog"] = null
		if challenge_won:
			# 確定前に落ちても S11 から送れるよう、送信内容を先に保持しておく
			_chal()["pendingSubmit"] = {"kind": "submit", "attemptId": attempt_id, "round": 5, "weekId": week_id, "body": _submit_body()}
	elif not lg.is_empty():
		_chal()["activeLog"] = lg
	_save()


func _clear_pending() -> void:
	var p: Variant = _chal().get("pendingSubmit")
	if p is Dictionary and str(p.get("attemptId", "")) == attempt_id:
		_chal()["pendingSubmit"] = null
		_save()


# ---------------------------------------------------------------- 確定

func _submit_body() -> Dictionary:
	return {"attemptId": attempt_id, "weekId": week_id, "rulesVersion": rules_version}


## S09（勝利時）。成功時は {entryId, rank, isBest}。失敗時は {"error": ...}（再送可能なら pendingSubmit に保持）。
func submit() -> Dictionary:
	var body := _submit_body()
	var r := await api.submit(attempt_id, body)
	if ChallengeApi.is_error(r):
		if ChallengeApi.is_retryable(r):
			_chal()["pendingSubmit"] = {"kind": "submit", "attemptId": attempt_id, "round": 5, "weekId": week_id, "body": body}
			_save()
		else:
			_clear_pending()
		return r
	submit_result = r
	_chal()["pendingSubmit"] = null
	_chal()["activeAttemptId"] = ""
	_save()
	return r


## 送信待ち（pendingSubmit）があるか。
static func has_pending(store_: Object) -> bool:
	return store_.get("d")["challenge"].get("pendingSubmit") is Dictionary


## pendingSubmit を再送する（S09・S11 の再送ボタン、再開時）。current_week が違えば週が終わったので破棄する。
## 戻り値：送るものが無ければ {}、成功時はサーバーの応答（"kind" を付ける）、失敗時は {"error": ...}。
func resend_pending(current_week: String = "") -> Dictionary:
	return await ChallengeSession.resend(api, store, current_week, self)


static func resend(api_: ChallengeApi, store_: Object, current_week: String = "", sess: ChallengeSession = null) -> Dictionary:
	var ch: Dictionary = store_.get("d")["challenge"]
	var p: Variant = ch.get("pendingSubmit")
	if not (p is Dictionary):
		return {}
	var pend: Dictionary = p
	if current_week != "" and str(pend.get("weekId", "")) != "" and str(pend.get("weekId", "")) != current_week:
		ch["pendingSubmit"] = null
		_save_store(store_)
		return {}
	var aid := str(pend.get("attemptId", ""))
	var kind := str(pend.get("kind", "submit"))
	var r: Dictionary
	if kind == "round":
		var n := int(pend.get("round", 1))
		r = await api_.complete_round(aid, n, pend.get("body", {}))
		if ChallengeApi.is_error(r) and ChallengeApi.error_code(r) == "ROUND_OUT_OF_ORDER" and int(r["error"]["details"].get("expected", 0)) > n:
			r = {"round": n + 1}   # 届いていた
		if not ChallengeApi.is_error(r):
			ch["pendingSubmit"] = null
			var lg: Variant = ch.get("activeLog")
			if lg is Dictionary and str(lg.get("attemptId", "")) == aid:
				_set_log_round(lg, n, "reported", true)
				if r.has("championPlacements"):
					_set_log_round(lg, int(r.get("round", n + 1)), "championPlacements", to_dicts(r["championPlacements"]))
			if bool(r.get("finished", false)):
				ch["activeAttemptId"] = ""
				ch["activeLog"] = null
				if bool(r.get("challengeWon", false)):
					var wk := str(pend.get("weekId", ""))
					var rv := api_._texts.rules_version() if api_._texts else ""
					ch["pendingSubmit"] = {"kind": "submit", "attemptId": aid, "round": 5, "weekId": wk,
						"body": {"attemptId": aid, "weekId": wk, "rulesVersion": rv}}
	else:
		r = await api_.submit(aid, pend.get("body", {}))
		if not ChallengeApi.is_error(r) or not ChallengeApi.is_retryable(r):
			ch["pendingSubmit"] = null
			if not ChallengeApi.is_error(r) and sess:
				sess.submit_result = r
	if not ChallengeApi.is_error(r):
		r["kind"] = kind
	_save_store(store_)
	return r


static func _save_store(s: Object) -> void:
	if s.has_method("save"):
		s.call("save")
