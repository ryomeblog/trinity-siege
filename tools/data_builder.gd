class_name DataBuilder
extends RefCounted
## docs/csv（パラメータシートの正本）から data/*.json（ゲームが読む形式）を作る。
## 実行：godot --headless --path . -s res://tools/build_data.gd

const CSV_DIR := "res://docs/csv/"
const OUT_DIR := "res://data/"
const GENERATED_NOTE := "docs/csv から tools/build_data.gd で生成。直接編集しない"

const INT_COLS: PackedStringArray = [
	"hp", "atk", "heal", "phys_resist", "magic_resist", "count", "footprint_w", "footprint_h", "target_count",
	"skill_atk", "arrows", "cost", "sort_order",
]
const FLOAT_COLS: PackedStringArray = [
	"interval_sec", "speed", "range", "sight", "radius", "skill_cooldown_sec",
	"splash_radius", "teleport_sec", "behind_offset",
]


## CSV を「列名 → 文字列」の辞書の配列として読む。空行は無視する。
static func read_csv(path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cannot open " + path)
		return rows
	var header: PackedStringArray = f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() == 1 and line[0].strip_edges() == "":
			continue
		var row: Dictionary = {}
		for i in header.size():
			row[header[i]] = line[i].strip_edges() if i < line.size() else ""
		rows.append(row)
	return rows


## CSV の行数・列数・参照のずれを文字列の配列で返す（空なら問題なし）。
static func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for file in ["characters.csv", "cards.csv"]:
		var f := FileAccess.open(CSV_DIR + file, FileAccess.READ)
		if f == null:
			errors.append("missing " + file)
			continue
		var width: int = f.get_csv_line().size()
		var n: int = 1
		while not f.eof_reached():
			var line: PackedStringArray = f.get_csv_line()
			n += 1
			if line.size() == 1 and line[0] == "":
				continue
			if line.size() != width:
				errors.append("%s:%d has %d columns (expected %d)" % [file, n, line.size(), width])
	var chars: Dictionary = _index(read_csv(CSV_DIR + "characters.csv"), "char_id")
	var cards: Dictionary = _index(read_csv(CSV_DIR + "cards.csv"), "card_id")
	for id: String in chars:
		var c: Dictionary = chars[id]
		if c["card_id"] != "" and not cards.has(c["card_id"]):
			errors.append("characters.%s: unknown card_id %s" % [id, c["card_id"]])
		if c["kind"] in ["unit", "leader"] and c["card_id"] == "":
			errors.append("characters.%s: card_id is required for %s" % [id, c["kind"]])
		for key in ["side_tower_id", "center_tower_id", "main_tower_id"]:
			if c[key] != "" and not chars.has(c[key]):
				errors.append("characters.%s: unknown %s %s" % [id, key, c[key]])
		for u in _split(c["allowed_units"]):
			if not chars.has(u):
				errors.append("characters.%s: unknown allowed unit %s" % [id, u])
	for id: String in cards:
		var k: Dictionary = cards[id]
		if not chars.has(k["char_id"]):
			errors.append("cards.%s: unknown char_id %s" % [id, k["char_id"]])
		elif chars[k["char_id"]]["card_id"] != id:
			errors.append("cards.%s: characters.%s.card_id does not point back" % [id, k["char_id"]])
		if k["card_type"] == "unit" and k["cost"] == "":
			errors.append("cards.%s: unit card needs cost" % id)
	return errors


## 出力ファイル名 → 内容の辞書を返す。
static func build_all() -> Dictionary:
	var chars: Array[Dictionary] = read_csv(CSV_DIR + "characters.csv")
	var cards: Dictionary = _index(read_csv(CSV_DIR + "cards.csv"), "card_id")
	var units: Array = []
	var towers: Array = []
	var leaders: Array = []
	for c in chars:
		var card: Dictionary = cards.get(c["card_id"], {})
		match c["kind"]:
			"unit":
				var u: Dictionary = {
					"id": c["char_id"], "nameKey": "unit." + c["char_id"], "name": c["name"], "nameEn": c["name_en"],
					"cost": _num(card, "cost"),
				}
				_put(u, c, {
					"hp": "hp", "atk": "atk", "heal": "heal", "damageType": "damage_type", "interval": "interval_sec",
					"speed": "speed", "range": "range", "sight": "sight", "radius": "radius",
					"physResist": "phys_resist", "magicResist": "magic_resist", "count": "count",
						"footprintW": "footprint_w", "footprintH": "footprint_h",
					"targetCount": "target_count", "targetMode": "target_mode", "skillId": "skill_id",
					"skillAtk": "skill_atk", "skillCooldown": "skill_cooldown_sec", "splashRadius": "splash_radius",
					"arrows": "arrows", "teleportTime": "teleport_sec", "behindOffset": "behind_offset",
				})
				units.append(u)
			"tower":
				var t: Dictionary = {"id": c["char_id"], "kind": c["tower_kind"], "name": c["name"]}
				_put(t, c, {
					"hp": "hp", "atk": "atk", "damageType": "damage_type", "interval": "interval_sec",
					"range": "range", "radius": "radius", "targetCount": "target_count", "splashRadius": "splash_radius",
				})
				towers.append(t)
			"leader":
				leaders.append({
					"id": c["char_id"], "nameKey": "leader." + c["char_id"], "name": c["name"],
					"enabled": str(card.get("enabled", "false")) == "true",
					"allowedUnitIds": _split(c["allowed_units"]),
					"sideTowerId": c["side_tower_id"], "centerTowerId": c["center_tower_id"], "mainTowerId": c["main_tower_id"],
				})
	var card_list: Array = []
	var card_ids: Array = cards.keys()
	card_ids.sort_custom(func(a, b) -> bool: return int(cards[a].get("sort_order", "0")) < int(cards[b].get("sort_order", "0")))
	for cid in card_ids:
		var k: Dictionary = cards[cid]
		card_list.append({
			"id": k["card_id"], "charId": k["char_id"], "type": k["card_type"], "name": k["name"],
			"short": k.get("short_name", k["name"]), "role": k["role"], "class": k.get("unit_class", ""), "description": k["description"],
			"strong": k["strong_against"], "weak": k["weak_against"], "combo": k["combo_hint"], "synergy": _split(k.get("synergy_units", "")),
			"art": k["card_art"], "icon": k["icon"], "enabled": k["enabled"] == "true",
		})
	return {
		"cards.json": {"_generated": GENERATED_NOTE, "cards": card_list},
		"units.json": {"_generated": GENERATED_NOTE, "units": units},
		"towers.json": {"_generated": GENERATED_NOTE, "towers": towers},
		"leaders.json": {"_generated": GENERATED_NOTE, "leaders": leaders},
	}


static func write_all() -> void:
	var out: Dictionary = build_all()
	for name: String in out:
		var f := FileAccess.open(OUT_DIR + name, FileAccess.WRITE)
		f.store_string(JSON.stringify(out[name], "\t", false) + "\n")
		f.close()


static func _put(dst: Dictionary, row: Dictionary, mapping: Dictionary) -> void:
	for out_key: String in mapping:
		var col: String = mapping[out_key]
		if row.get(col, "") == "":
			continue
		dst[out_key] = _num(row, col) if (col in INT_COLS or col in FLOAT_COLS) else row[col]


static func _num(row: Dictionary, col: String) -> Variant:
	var s: String = str(row.get(col, ""))
	if s == "":
		return null
	return int(s) if col in INT_COLS else float(s)


static func _split(s: String) -> Array:
	return Array(s.split("/", false)) if s != "" else []


static func _index(rows: Array[Dictionary], key: String) -> Dictionary:
	var d: Dictionary = {}
	for r in rows:
		d[r[key]] = r
	return d
