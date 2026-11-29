extends RefCounted
## 週次チャレンジのクライアント（T-CHAL-1, T-CHAL-2）。サーバーには接続しない（モックの transport）。

const FIXTURE := "res://server/test/fixtures/valid_win.json"

var t: Object
var data: GameData


func _init(runner: Object, d: GameData) -> void:
	t = runner
	data = d


func names() -> Array[String]:
	return ["chal_fixture_resim", "chal_401_retry", "chal_resume", "chal_pending_resend", "chal_round_recover", "chal_verified_no_dup"]


## SaveData の代わり（d と save() だけ）。
class FakeStore extends RefCounted:
	var d: Dictionary = {}
	var saves: int = 0

	func _init(name: String = "テスター", token: String = "tok_old") -> void:
		d = {"player": {"displayName": name}, "challenge": {"saveId": "8f1c2d4e-1111-4222-8333-444455556666", "token": token, "playerId": "",
			"week": "", "attemptsLeftCache": 5, "activeAttemptId": "", "pendingSubmit": null, "verifiedEntries": []}}

	func save() -> void:
		saves += 1


## 応答を順に返すモック。routes: "METHOD /path" の先頭一致 → Callable(req) -> {status, body}
class MockServer extends RefCounted:
	var reqs: Array = []      # [{method, path, auth, body}]
	var handler: Callable

	func call_transport(method: String, url: String, headers: PackedStringArray, body: String) -> Dictionary:
		var path := url.substr(url.find("/v1/"))
		var auth := ""
		for h in headers:
			if h.begins_with("Authorization: Bearer "):
				auth = h.substr(22)
		var req := {"method": method, "path": path, "auth": auth, "body": JSON.parse_string(body) if body != "" else null}
		reqs.append(req)
		return handler.call(req)

	func count(prefix: String) -> int:
		var n := 0
		for r: Dictionary in reqs:
			if (str(r["method"]) + " " + str(r["path"])).begins_with(prefix):
				n += 1
		return n


func _api(store: FakeStore, mock: MockServer) -> ChallengeApi:
	var api := ChallengeApi.new()
	api.base_url = "http://mock"
	api.store = store
	api._texts = data
	api.transport = mock.call_transport
	return api


func _fixture() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	return v if v is Dictionary else {}


static func _ok(body: Variant, status: int = 200) -> Dictionary:
	return {"status": status, "body": JSON.stringify(body)}


static func _err(status: int, code: String, details: Dictionary = {}) -> Dictionary:
	return {"status": status, "body": JSON.stringify({"error": {"code": code, "message": "x", "details": details}})}


# ---------------------------------------------------------------- T-CHAL-1

func test_chal_fixture_resim() -> void:
	var fx := _fixture()
	t.check(not fx.is_empty(), "T-CHAL-1 fixture exists (tools/export_challenge_fixture.gd)")
	if fx.is_empty():
		return
	var rep: Dictionary = fx["replay"]
	t.check(str(rep["rulesVersion"]) == data.rules_version(), "T-CHAL-1 fixture rulesVersion is current (regenerate the fixture after rule changes)")
	var got := ChallengeVerifier.simulate_replay(data, rep)
	t.check(got.size() == 5, "T-CHAL-1 5 rounds re-simulated")
	var wins := 0
	for i in mini(got.size(), 5):
		var mine: Dictionary = ChallengeApi.normalize(got[i]["result"])
		var want: Dictionary = ChallengeApi.normalize(rep["rounds"][i]["result"])
		var want2: Dictionary = ChallengeApi.normalize(fx["rounds"][i]["result"])
		t.check(mine == want, "T-CHAL-1 R%d summary matches replay exactly: %s vs %s" % [i + 1, mine, want])
		t.check(want == want2, "T-CHAL-1 R%d replay and rounds summaries agree" % [i + 1])
		t.check(int(got[i]["index"]) == i + 1, "T-CHAL-1 R%d index" % [i + 1])
		if str(mine.get("winner")) == "A":
			wins += 1
	t.check(wins >= 3, "T-CHAL-1 fixture is a win (%d rounds)" % wins)


# ---------------------------------------------------------------- T-CHAL-2

func test_chal_401_retry() -> void:
	var store := FakeStore.new()
	var mock := MockServer.new()
	mock.handler = func(req: Dictionary) -> Dictionary:
		if req["path"] == "/v1/players":
			return _ok({"playerId": "p_1", "token": "tok_new", "displayName": "テスター"}, 200)
		if req["auth"] != "tok_new":
			return _err(401, "UNAUTHORIZED")
		return _ok({"weekId": "2026-11-30", "me": {"attemptsLeft": 5}})
	var api := _api(store, mock)
	var r: Dictionary = await api.current()
	t.check(not ChallengeApi.is_error(r) and r.get("weekId") == "2026-11-30", "T-CHAL-2 401 → re-register → retry succeeds")
	t.check(mock.count("POST /v1/players") == 1, "T-CHAL-2 re-registered once")
	t.check(mock.count("GET /v1/challenge/current") == 2, "T-CHAL-2 retried exactly once")
	t.check(store.d["challenge"]["token"] == "tok_new" and store.d["challenge"]["playerId"] == "p_1", "T-CHAL-2 new token saved")
	var reg_body: Variant = mock.reqs[1]["body"]
	t.check(reg_body is Dictionary and reg_body["saveId"] == store.d["challenge"]["saveId"] and reg_body["displayName"] == "テスター", "T-CHAL-2 register sends saveId + displayName")
	# 再登録しても 401 のまま → 1 回だけで諦める
	var store2 := FakeStore.new()
	var mock2 := MockServer.new()
	mock2.handler = func(req: Dictionary) -> Dictionary:
		if req["path"] == "/v1/players":
			return _ok({"playerId": "p_1", "token": "tok_x", "displayName": "テスター"}, 200)
		return _err(401, "UNAUTHORIZED")
	var r2: Dictionary = await _api(store2, mock2).current()
	t.check(ChallengeApi.error_code(r2) == "UNAUTHORIZED", "T-CHAL-2 second 401 is returned as error")
	t.check(mock2.count("POST /v1/players") == 1 and mock2.count("GET /v1/challenge/current") == 2, "T-CHAL-2 no retry loop")
	# token が空なら先に登録
	var store3 := FakeStore.new("テスター", "")
	var mock3 := MockServer.new()
	mock3.handler = func(req: Dictionary) -> Dictionary:
		if req["path"] == "/v1/players":
			return _ok({"playerId": "p_3", "token": "tok_new", "displayName": "テスター"}, 201)
		return _ok({"weekId": "w"}) if req["auth"] == "tok_new" else _err(401, "UNAUTHORIZED")
	var r3: Dictionary = await _api(store3, mock3).current()
	t.check(not ChallengeApi.is_error(r3) and mock3.reqs.size() == 2, "T-CHAL-2 empty token registers first")
	# 通信不可 → NETWORK（再送可能）
	var mock4 := MockServer.new()
	mock4.handler = func(_req: Dictionary) -> Dictionary: return {"status": 0, "body": ""}
	var r4: Dictionary = await _api(FakeStore.new(), mock4).current()
	t.check(ChallengeApi.error_code(r4) == ChallengeApi.NET_ERR and ChallengeApi.is_retryable(r4), "T-CHAL-2 network failure is retryable")
	# オフライン（baseUrl 空）
	var api5 := _api(FakeStore.new(), mock4)
	api5.base_url = ""
	var r5: Dictionary = await api5.current()
	t.check(ChallengeApi.error_code(r5) == ChallengeApi.OFFLINE, "T-CHAL-2 empty baseUrl = offline")


func _champ_round(n: int) -> Array:
	return Placement.list_to(data.lineup(&"master_01").rounds[n - 1])


func test_chal_resume() -> void:
	var fx := _fixture()
	var store := FakeStore.new("テスター", "tok")
	var deck: Array = ["guardian", "healer", "wizard", "assassin", "archer"]
	# 端末には R1・R2 を報告済みの記録が残っている（アプリが落ちた）
	store.d["challenge"]["activeAttemptId"] = "a_1"
	store.d["challenge"]["activeLog"] = {"attemptId": "a_1", "weekId": "2026-11-30", "matchSeed": 77, "leaderId": "lumia", "deck": deck,
		"rounds": [
			{"index": 1, "placements": fx["rounds"][0]["placements"], "championPlacements": _champ_round(1), "reported": true},
			{"index": 2, "placements": fx["rounds"][1]["placements"], "championPlacements": _champ_round(2), "reported": true},
			{"index": 3, "placements": [], "championPlacements": _champ_round(3), "reported": false}]}
	var mock := MockServer.new()
	mock.handler = func(req: Dictionary) -> Dictionary:
		if req["method"] == "POST" and req["path"] == "/v1/challenge/attempts":
			return _ok({"attemptId": "a_1", "matchSeed": 77, "round": 3, "championPlacements": _champ_round(3)}, 200)
		if req["path"].ends_with("/rounds/3/complete"):
			return _ok({"round": 4, "championPlacements": _champ_round(4)})
		return _err(404, "NOT_FOUND")
	var sess := ChallengeSession.new(_api(store, mock), data, store)
	var current := {"weekId": "2026-11-30", "champion": {"name": "Trinity Siege", "leaderId": "lumia", "deck": ["guardian", "healer", "wizard", "assassin", "slime"]},
		"me": {"attemptsLeft": 4, "activeAttemptId": "a_1"}}
	# デッキを変えていても進行中の attempt のデッキで再開する
	var r: Dictionary = await sess.begin(current, "lumia", ["guardian", "healer", "wizard", "assassin", "slime"])
	t.check(not ChallengeApi.is_error(r), "T-CHAL-2 resume: begin ok")
	t.check(mock.count("POST /v1/challenge/attempts") == 1, "T-CHAL-2 resume: one attempts call")
	var sent: Dictionary = mock.reqs[0]["body"]
	t.check(sent["deck"] == deck, "T-CHAL-2 resume: sends the attempt's original deck")
	t.check(sess.attempt_id == "a_1" and sess.first_round == 3 and sess.resumed and sess.match_seed == 77, "T-CHAL-2 resume from activeAttemptId at round 3")
	var lu := sess.champion_lineup()
	t.check(lu.name == "Trinity Siege" and lu.rounds.size() == 3 and lu.rounds[2].size() == data.lineup(&"master_01").rounds[2].size(), "T-CHAL-2 resume: champion lineup filled up to R3")
	var d0: Array[StringName] = [&"guardian"]
	var mc := MatchController.new(data, &"challenge", lu, d0, sess.match_seed, &"lumia")
	sess.restore_rounds(mc)
	t.check(mc.current_round() == 3 and mc.rounds.size() == 2, "T-CHAL-2 resume: controller restored to round 3")
	t.check(mc.deck.size() == 5 and mc.deck.has(&"archer"), "T-CHAL-2 resume: controller uses the attempt's deck")
	t.check(mc.opponent_placements(3).size() == data.lineup(&"master_01").rounds[2].size(), "T-CHAL-2 resume: R3 champion placements set")
	# 次のラウンドを報告すると R4 の配置が controller に入る
	var rr: Dictionary = await sess.report_round(3, [], {"winner": "B", "reason": "towers", "destroyed": [0, 1], "towerHp": [[0, 3052, 3052, 4824], [3052, 3052, 3052, 4824]], "ticks": 1800, "eventsHash": "ab"})
	t.check(not ChallengeApi.is_error(rr) and mc.opponent_placements(4).size() == data.lineup(&"master_01").rounds[3].size(), "T-CHAL-2 resume: R4 placements arrive")
	t.check(store.d["challenge"]["pendingSubmit"] == null, "T-CHAL-2 resume: nothing pending")


func test_chal_pending_resend() -> void:
	var store := FakeStore.new("テスター", "tok")
	var online := [false]
	var mock := MockServer.new()
	mock.handler = func(req: Dictionary) -> Dictionary:
		if not online[0]:
			return {"status": 0, "body": ""}
		if req["path"].ends_with("/submit"):
			return _ok({"entryId": "e_9", "rank": 2, "isBest": true}, 201)
		if req["path"].ends_with("/rounds/5/complete"):
			return _ok({"finished": true, "challengeWon": true})
		return _err(404, "NOT_FOUND")
	var sess := ChallengeSession.new(_api(store, mock), data, store)
	sess.attempt_id = "a_5"
	sess.week_id = "2026-11-30"
	sess.rules_version = data.rules_version()
	store.d["challenge"]["activeAttemptId"] = "a_5"
	# R5 の報告が通信失敗 → pendingSubmit に保持
	var summary := {"winner": "A", "reason": "main", "destroyed": [2, 0], "towerHp": [[3052, 3052, 3052, 4824], [0, 3052, 0, 0]], "ticks": 900, "eventsHash": "cd"}
	var r1: Dictionary = await sess.report_round(5, [Placement.make(&"guardian", 1, 0)], summary)
	var p1: Variant = store.d["challenge"]["pendingSubmit"]
	t.check(ChallengeApi.is_error(r1) and p1 is Dictionary and p1["kind"] == "round" and int(p1["round"]) == 5, "T-CHAL-2 failed round report is kept in pendingSubmit")
	t.check(p1 is Dictionary and p1["body"]["placements"] == [{"unit": "guardian", "lane": 1, "row": 0}], "T-CHAL-2 pending body has placements")
	# 同じラウンドを再送 → 成功、勝利なので確定の送信内容を先に保持
	online[0] = true
	var r2: Dictionary = await sess.report_round(5, [Placement.make(&"guardian", 1, 0)], summary)
	var p2: Variant = store.d["challenge"]["pendingSubmit"]
	t.check(not ChallengeApi.is_error(r2) and bool(r2.get("challengeWon")), "T-CHAL-2 round resend succeeds")
	t.check(p2 is Dictionary and p2["kind"] == "submit", "T-CHAL-2 finished win keeps submit body until submitted")
	t.check(store.d["challenge"]["activeAttemptId"] == "", "T-CHAL-2 finished attempt is no longer active")
	# 確定が通信失敗 → 保持
	online[0] = false
	var s1: Dictionary = await sess.submit()
	t.check(ChallengeApi.is_error(s1) and store.d["challenge"]["pendingSubmit"] is Dictionary, "T-CHAL-2 failed submit kept")
	# S11 からの再送：週が違えば破棄
	online[0] = true
	var other := FakeStore.new()
	other.d["challenge"]["pendingSubmit"] = store.d["challenge"]["pendingSubmit"].duplicate(true)
	var r_old: Dictionary = await ChallengeSession.resend(_api(other, mock), other, "2026-12-07")
	t.check(r_old.is_empty() and other.d["challenge"]["pendingSubmit"] == null, "T-CHAL-2 pending from a past week is discarded")
	var before := mock.count("POST /v1/challenge/attempts/a_5/submit")
	var r3: Dictionary = await ChallengeSession.resend(sess.api, store, "2026-11-30")
	t.check(not ChallengeApi.is_error(r3) and r3.get("entryId") == "e_9" and r3.get("kind") == "submit", "T-CHAL-2 pending submit resent")
	t.check(mock.count("POST /v1/challenge/attempts/a_5/submit") == before + 1, "T-CHAL-2 resent once")
	t.check(store.d["challenge"]["pendingSubmit"] == null, "T-CHAL-2 pending cleared after resend")
	var r4: Dictionary = await ChallengeSession.resend(sess.api, store, "2026-11-30")
	t.check(r4.is_empty() and mock.count("POST /v1/challenge/attempts/a_5/submit") == before + 1, "T-CHAL-2 nothing to resend twice")


## 応答だけ失われたラウンド：再送で 409 ROUND_OUT_OF_ORDER（expected = n+1）→ 再開 API で次の配置を受け取る。
func test_chal_round_recover() -> void:
	var store := FakeStore.new("テスター", "tok")
	var mock := MockServer.new()
	mock.handler = func(req: Dictionary) -> Dictionary:
		if req["path"].ends_with("/rounds/2/complete"):
			return _err(409, "ROUND_OUT_OF_ORDER", {"expected": 3})
		if req["path"] == "/v1/challenge/attempts":
			return _ok({"attemptId": "a_2", "matchSeed": 5, "round": 3, "championPlacements": _champ_round(3)}, 200)
		return _err(404, "NOT_FOUND")
	var sess := ChallengeSession.new(_api(store, mock), data, store)
	sess.attempt_id = "a_2"
	sess.week_id = "w"
	sess.deck = ["guardian", "healer", "wizard", "assassin", "archer"]
	var r: Dictionary = await sess.report_round(2, [], {"winner": "draw", "reason": "draw", "destroyed": [0, 0], "towerHp": [[1, 1, 1, 1], [1, 1, 1, 1]], "ticks": 1800, "eventsHash": "00"})
	t.check(not ChallengeApi.is_error(r) and int(r.get("round", 0)) == 3 and (r.get("championPlacements", []) as Array).size() > 0, "T-CHAL-2 lost response recovered via attempts")
	t.check(store.d["challenge"]["pendingSubmit"] == null, "T-CHAL-2 recovered round not pending")


func test_chal_verified_no_dup() -> void:
	var fx := _fixture()
	if fx.is_empty():
		t.check(false, "T-CHAL-2 fixture missing")
		return
	var store := FakeStore.new("テスター", "tok")
	var reported: Array = []
	var mock := MockServer.new()
	mock.handler = func(req: Dictionary) -> Dictionary:
		var p: String = req["path"]
		if p.ends_with("/replay"):
			var rep: Dictionary = fx["replay"].duplicate(true)
			rep["entryId"] = p.get_slice("/", 4)
			return _ok(rep)
		if p.ends_with("/verify"):
			reported.append(req["body"])
			return _ok({"match": true, "status": "ok", "verified": 1})
		return _err(404, "NOT_FOUND")
	var ranking := {"weekId": "2026-11-30", "entries": [
		{"rank": 1, "entryId": "e_a", "verified": 0}, {"rank": 2, "entryId": "e_me", "verified": 0},
		{"rank": 3, "entryId": "e_b", "verified": 0}, {"rank": 4, "entryId": "e_c", "verified": 0}],
		"me": {"rank": 2, "entryId": "e_me"}}
	var v := ChallengeVerifier.new(_api(store, mock), data, store)
	v.use_thread = false
	var done1: Array = await v.run(ranking)
	t.check(done1 == ["e_a", "e_b"], "T-CHAL-2 verifies top-3 except mine: %s" % [done1])
	t.check(store.d["challenge"]["verifiedEntries"] == ["e_a", "e_b"], "T-CHAL-2 verifiedEntries recorded")
	t.check(mock.count("POST /v1/challenge/entries/e_me") == 0 and mock.count("GET /v1/challenge/entries/e_c") == 0, "T-CHAL-2 mine and rank 4 not verified")
	var want: Array = []
	for r: Dictionary in fx["replay"]["rounds"]:
		want.append({"index": int(r["index"]), "result": ChallengeApi.normalize(r["result"])})
	t.check(not reported.is_empty() and ChallengeApi.normalize(reported[0]["rounds"]) == want, "T-CHAL-2 verify reports re-simulated summaries")
	t.check(not reported.is_empty() and reported[0]["rulesVersion"] == data.rules_version(), "T-CHAL-2 verify sends rulesVersion")
	var calls := mock.reqs.size()
	var done2: Array = await v.run(ranking)
	t.check(done2.is_empty() and mock.reqs.size() == calls, "T-CHAL-2 second run makes no requests")
	t.check((store.d["challenge"]["verifiedEntries"] as Array).size() == 2, "T-CHAL-2 verifiedEntries has no duplicates")
	var viewed: Array = store.d["challenge"]["viewedReplays"]
	t.check(viewed.size() == 2 and viewed[0]["entryId"] == "e_b", "T-CHAL-2 viewedReplays newest first")
	for i in 12:
		ChallengeVerifier.remember_replay(store, {"entryId": "x%d" % i})
	ChallengeVerifier.remember_replay(store, {"entryId": "x5"})
	viewed = store.d["challenge"]["viewedReplays"]
	t.check(viewed.size() == 10 and viewed[0]["entryId"] == "x5" and viewed.filter(func(r: Dictionary) -> bool: return r["entryId"] == "x5").size() == 1, "T-CHAL-2 viewedReplays max 10, no duplicates")
