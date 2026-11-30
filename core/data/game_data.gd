class_name GameData
extends RefCounted
## data/*.json を読み込み、型付きの定義に変換する（IMPLEMENTATION_PLAN §2.2）。

const RULES_FILES: PackedStringArray = ["units.json", "towers.json", "leaders.json", "rules.json"]

var units: Dictionary = {}     # StringName -> UnitDef
var unit_order: Array[StringName] = []
var towers: Dictionary = {}    # StringName -> TowerDef
var leaders: Dictionary = {}   # StringName -> LeaderDef
var leader_order: Array[StringName] = []
var lineups: Dictionary = {}   # StringName -> LineupDef
var rules: Dictionary = {}
var texts: Dictionary = {}
var achievements: Array = []
var net: Dictionary = {}
var cards: Dictionary = {}     # char_id -> 表示用（説明文など）。docs/csv はゲームに同梱しないため data/text から引く
var _rules_version: String = ""
var _dir: String = "res://data/"


static func load_default() -> GameData:
	return load_from("res://data/")


static func load_from(dir: String) -> GameData:
	var g := GameData.new()
	g._dir = dir
	for d: Dictionary in _json(dir + "units.json").get("units", []):
		var u := UnitDef.from_dict(d)
		g.units[u.id] = u
		g.unit_order.append(u.id)
	for d: Dictionary in _json(dir + "towers.json").get("towers", []):
		var t := TowerDef.from_dict(d)
		g.towers[t.id] = t
	for d: Dictionary in _json(dir + "leaders.json").get("leaders", []):
		var l := LeaderDef.from_dict(d)
		g.leaders[l.id] = l
		g.leader_order.append(l.id)
	g.rules = _json(dir + "rules.json")
	for f in DirAccess.get_files_at(dir + "lineups"):
		if f.ends_with(".json"):
			var l := LineupDef.from_dict(_json(dir + "lineups/" + f))
			g.lineups[l.id] = l
	# 文言：data/text/ja*.json をすべて読み、キーをまとめる（画面ごとにファイルを分けてよい）
	var tfiles: Array = Array(DirAccess.get_files_at(dir + "text")) if DirAccess.dir_exists_absolute(dir + "text") else []
	tfiles.sort()
	for f in tfiles:
		if f.begins_with("ja") and f.ends_with(".json"):
			g.texts.merge(_json(dir + "text/" + f), true)
	if FileAccess.file_exists(dir + "achievements.json"):
		g.achievements = _json(dir + "achievements.json").get("achievements", [])
	if FileAccess.file_exists(dir + "net.json"):
		g.net = _json(dir + "net.json")
	if FileAccess.file_exists(dir + "net.local.json"):
		g.net.merge(_json(dir + "net.local.json"), true)
	if FileAccess.file_exists(dir + "cards.json"):
		for c: Dictionary in _json(dir + "cards.json").get("cards", []):
			g.cards[StringName(c["charId"])] = c
	return g


static func _json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var v: Variant = JSON.parse_string(txt)
	return v if v is Dictionary else {}


func unit(id: StringName) -> UnitDef:
	return units.get(id)


func tower(id: StringName) -> TowerDef:
	return towers.get(id)


func leader(id: StringName) -> LeaderDef:
	return leaders.get(id)


func lineup(id: StringName) -> LineupDef:
	return lineups.get(id)


func lineups_in_band(band: StringName) -> Array[LineupDef]:
	var out: Array[LineupDef] = []
	var ids: Array = lineups.keys()
	ids.sort()
	for id in ids:
		var l: LineupDef = lineups[id]
		if l.band == band:
			out.append(l)
	return out


func round_cost(i: int) -> int:
	var costs: Array = rules.get("roundCosts", [10, 15, 20, 25, 30])
	return int(costs[clampi(i - 1, 0, costs.size() - 1)])


func band_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for b: Dictionary in rules.get("rankBands", []):
		out.append(StringName(b["id"]))
	return out


func band_of(rp: int) -> StringName:
	for b: Dictionary in rules.get("rankBands", []):
		var mx: int = int(b["max"])
		if rp >= int(b["min"]) and (mx < 0 or rp <= mx):
			return StringName(b["id"])
	return &"beginner"


func text(key: String, args: Array = []) -> String:
	var s: String = str(texts.get(key, key))
	return s % args if not args.is_empty() else s


func placement_cost(placements: Array) -> int:
	var total := 0
	for p: Placement in placements:
		var u := unit(p.unit_id)
		total += u.cost if u else 999
	return total


## データの整合性（参照切れ・コスト超過・値域）。空なら問題なし。
func validate() -> PackedStringArray:
	var errs: PackedStringArray = []
	if units.is_empty():
		errs.append("units.json が空")
	for lid: StringName in leaders:
		var l: LeaderDef = leaders[lid]
		if not l.enabled:
			continue
		for t in l.tower_ids():
			if not towers.has(t):
				errs.append("leader %s: tower %s がない" % [lid, t])
		for u in l.allowed_unit_ids:
			if not units.has(u):
				errs.append("leader %s: unit %s がない" % [lid, u])
	for id: StringName in lineups:
		var lu: LineupDef = lineups[id]
		if not leaders.has(lu.leader_id):
			errs.append("lineup %s: leader %s がない" % [id, lu.leader_id])
		if lu.rounds.size() != 5:
			errs.append("lineup %s: 5 ラウンドでない" % id)
		for r in lu.rounds.size():
			for p: Placement in lu.rounds[r]:
				if not lu.deck.has(p.unit_id) or not units.has(p.unit_id):
					errs.append("lineup %s R%d: %s がデッキ外" % [id, r + 1, p.unit_id])
				if not BattleGeometry.cell_ok(p.cx, p.cy):
					errs.append("lineup %s R%d: 配置できないマス (%d,%d)" % [id, r + 1, p.cx, p.cy])
			var used := {}
			for p: Placement in lu.rounds[r]:
				var key: int = p.cy * 100 + p.cx
				if used.has(key):
					errs.append("lineup %s R%d: 同じマスに 2 つ (%d,%d)" % [id, r + 1, p.cx, p.cy])
				used[key] = true
			if placement_cost(lu.rounds[r]) > round_cost(r + 1):
				errs.append("lineup %s R%d: コスト超過" % [id, r + 1])
	return errs


## TECH_ARCH §3 / SERVER_SPEC §9 と同じ計算。
func rules_version() -> String:
	if _rules_version != "":
		return _rules_version
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for i in RULES_FILES.size():
		if i > 0:
			ctx.update("\n".to_utf8_buffer())
		ctx.update(FileAccess.get_file_as_bytes(_dir + RULES_FILES[i]))
	_rules_version = "%d-%s" % [BattleSimulator.RULES_CODE_VERSION, ctx.finish().hex_encode().substr(0, 16)]
	return _rules_version
