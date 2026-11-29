class_name ChallengeVerifier
extends RefCounted
## 自動検証（SERVER_SPEC §6.3、IMPLEMENTATION_PLAN §8）。
## ランキング上位 3 件のうち自分以外・未検証（challenge.verifiedEntries に無い）の記録を取得し、
## BattleSimulator で 5R を描画なしに再計算して POST verify で報告する。計算は WorkerThreadPool で行い画面を止めない。
## 取得した replay は challenge.viewedReplays（新しい順・最大 10 件）にも保存する。失敗は黙って次回に回す。

signal entry_verified(entry_id: String, verified: int, matched: bool)

const TOP_N := 3
const VIEWED_MAX := 10

var api: ChallengeApi
var data: GameData
var store: Object
var use_thread: bool = true
var running: bool = false
static var _reporting: Dictionary = {}


func _init(api_: ChallengeApi, data_: GameData, store_: Object) -> void:
	api = api_
	data = data_
	store = store_


func _chal() -> Dictionary:
	return store.get("d")["challenge"]


## ranking：GET ranking の JSON。戻り値は報告した entryId の配列。
func run(ranking: Dictionary) -> Array:
	var done: Array = []
	if running:
		return done
	running = true
	var my_entry := ""
	if ranking.get("me") is Dictionary:
		my_entry = ChallengeSession.sval(ranking["me"].get("entryId"))
	var targets: Array = []
	var entries: Array = ranking.get("entries", []) if ranking.get("entries") is Array else []
	for e in entries:
		if targets.size() >= TOP_N:
			break
		if not (e is Dictionary):
			continue
		targets.append(e)
	for e: Dictionary in targets:
		var id := str(e.get("entryId", ""))
		if id == "" or id == my_entry or _verified_list().has(id):
			continue
		var rep := await api.replay(id)
		if ChallengeApi.is_error(rep):
			continue
		rep.erase("_status")
		remember_replay(store, rep)
		if await report_replay(rep):
			done.append(id)
	running = false
	return done


## 取得済みの記録を再計算して報告する。画面をまたいだ二重送信を防ぐ。
func report_replay(rep: Dictionary) -> bool:
	var id: String = str(rep.get("entryId", ""))
	var version: String = data.rules_version()
	if not api.is_online() or id == "" or str(rep.get("rulesVersion", "")) != version:
		return false
	if _reporting.has(id) or _verified_list().has(id):
		return false
	_reporting[id] = true
	var rounds: Array = await _compute(rep)
	var response: Dictionary = {}
	if rounds.size() == 5:
		response = await api.verify(id, version, rounds)
	_reporting.erase(id)
	if response.is_empty() or ChallengeApi.is_error(response):
		return false
	var verified: Array = _verified_list()
	if not verified.has(id):
		verified.append(id)
	_save()
	entry_verified.emit(id, int(response.get("verified", 0)), bool(response.get("match", false)))
	return true


func _verified_list() -> Array:
	var v: Variant = _chal().get("verifiedEntries")
	if not (v is Array):
		v = []
		_chal()["verifiedEntries"] = v
	return v


func _save() -> void:
	if store.has_method("save"):
		store.call("save")


func _compute(rep: Dictionary) -> Array:
	if not use_thread:
		return simulate_replay(data, rep)
	var box: Array = []
	var gd := data
	var task := WorkerThreadPool.add_task(func() -> void: box.append(ChallengeVerifier.simulate_replay(gd, rep)), false, "challenge verify")
	var ml := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		if ml:
			await ml.process_frame
		else:
			break
	WorkerThreadPool.wait_for_task_completion(task)
	return box[0] if not box.is_empty() else []


## replay JSON（SERVER_SPEC §4.8）から 5R を再計算し、[{index, result: 要約}] を返す（verify の rounds の形）。
## 計算できない入力（未知のリーダー・ユニット）は空配列。
static func simulate_replay(gd: GameData, rep: Dictionary) -> Array:
	var out: Array = []
	var seed := int(rep.get("matchSeed", 0))
	var la := StringName(str(rep.get("leaderId", "lumia")))
	var lb := StringName(str(rep.get("championLeaderId", "lumia")))
	if gd.leader(la) == null or gd.leader(lb) == null:
		return []
	var rounds: Array = rep.get("rounds", []) if rep.get("rounds") is Array else []
	for r in rounds:
		if not (r is Dictionary):
			return []
		var idx := int(r.get("index", 0))
		var pa: Array = r.get("placementsA", [])
		var pb: Array = r.get("placementsB", [])
		for p in pa + pb:
			if not (p is Dictionary) or gd.unit(StringName(str(p.get("unit", "")))) == null:
				return []
		var sim := BattleSimulator.new(gd)
		sim.setup(BattleInput.make(Fx.hash_seed(seed, idx), idx, pa, pb, la, lb))
		out.append({"index": idx, "result": sim.run().summary()})
	return out


## 取得した replay を challenge.viewedReplays に入れる（同じ entryId は先頭へ移動、最大 10 件）。
static func remember_replay(store_: Object, rep: Dictionary) -> void:
	var ch: Dictionary = store_.get("d")["challenge"]
	var lst: Array = ch.get("viewedReplays", []) if ch.get("viewedReplays") is Array else []
	var id := str(rep.get("entryId", ""))
	for i in range(lst.size() - 1, -1, -1):
		if lst[i] is Dictionary and str(lst[i].get("entryId", "")) == id:
			lst.remove_at(i)
	lst.push_front(rep)
	while lst.size() > VIEWED_MAX:
		lst.pop_back()
	ch["viewedReplays"] = lst
	if store_.has_method("save"):
		store_.call("save")


## viewedReplays から entryId の replay を探す。無ければ {}。
static func cached_replay(store_: Object, entry_id: String) -> Dictionary:
	var ch: Dictionary = store_.get("d")["challenge"]
	var lst: Array = ch.get("viewedReplays", []) if ch.get("viewedReplays") is Array else []
	for r in lst:
		if r is Dictionary and str(r.get("entryId", "")) == entry_id:
			return r
	return {}
