extends SceneTree
## テストランナー。実行:
##   godot --headless --path . -s res://tests/run_tests.gd
## テストを追加したら TESTS に関数名を足す。

const TESTS: Array[String] = [
	"test_main_scene_loads",
	"test_csv_valid",
	"test_data_in_sync",
	"test_lineups_valid",
	"test_no_raw_id_labels",
]

var _failures: int = 0
var _count: int = 0


## 追加のテスト群（各ファイルは names() と test_<name>() を持つ）。
const SUITES: Array[String] = [
	"res://tests/test_battle.gd",
	"res://tests/test_match.gd",
	"res://tests/test_view.gd",
	"res://tests/smoke_ui.gd",
	"res://tests/test_layout.gd",
	"res://tests/test_challenge_client.gd",
]


func _initialize() -> void:
	await process_frame  # autoload がツリーに入るのを待つ
	var only: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for t in TESTS:
		if only != "" and not t.contains(only):
			continue
		var before: int = _failures
		call(t)
		print(("  ok   " if _failures == before else "  FAIL ") + t)
	var data := GameData.load_default()
	for path in SUITES:
		var scr: Variant = load(path)
		if scr == null or not scr.can_instantiate():
			check(false, "suite failed to load: " + path)
			continue
		var suite: Object = scr.new(self, data)
		for n: String in suite.names():
			if only != "" and not n.contains(only):
				continue
			var before: int = _failures
			var t0 := Time.get_ticks_msec()
			suite.call("test_" + n)
			print(("  ok   " if _failures == before else "  FAIL ") + n + "  (%d ms)" % (Time.get_ticks_msec() - t0))
	print("%d checks, %d failures" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_count += 1
	if not cond:
		_failures += 1
		printerr("    ✗ " + msg)


# --- tests ---

func test_main_scene_loads() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	check(path != "", "main scene is set")
	var packed: PackedScene = load(path)
	check(packed != null and packed.can_instantiate(), "main scene can be instantiated")


func _load_json(path: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	check(parsed is Dictionary, "json parses: " + path)
	return parsed if parsed is Dictionary else {}


## 同梱の防衛編成がルール（デッキ5種・使用可能ユニット・各Rのコスト上限・座標の値域）を満たすこと。
## 画面に内部 ID（beginner など）を大文字にして出していないか。和名は texts の rank.* / unit.* などから引く（CLAUDE.md「表記の統一」）。
func test_no_raw_id_labels() -> void:
	var re := RegEx.create_from_string("String[(][^)]*[)][.]to_upper[(][)]")
	var bad: Array[String] = []
	for dir in ["res://scenes", "res://ui", "res://view", "res://autoload"]:
		_scan_raw_ids(dir, re, bad)
	check(bad.is_empty(), "raw ids shown in upper case (use the Japanese text): %s" % ", ".join(bad))


func _scan_raw_ids(dir: String, re: RegEx, bad: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scan_raw_ids(dir + "/" + sub, re, bad)
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd"):
			continue
		var lines := FileAccess.get_file_as_string(dir + "/" + f).split("
")
		for i in lines.size():
			if re.search(lines[i]) != null:
				bad.append("%s/%s:%d" % [dir, f, i + 1])


func test_lineups_valid() -> void:
	var costs: Dictionary = {}
	for u: Dictionary in _load_json("res://data/units.json").get("units", []):
		costs[u["id"]] = int(u["cost"])
	var allowed: Dictionary = {}
	for l: Dictionary in _load_json("res://data/leaders.json").get("leaders", []):
		allowed[l["id"]] = l["allowedUnitIds"]
	var rules: Dictionary = _load_json("res://data/rules.json")
	var bands: Array = rules.get("rankBands", []).map(func(b: Dictionary) -> String: return b["id"])
	var budgets: Array = rules.get("roundCosts", [])
	var files: PackedStringArray = DirAccess.get_files_at("res://data/lineups")
	check(files.size() >= 3, "at least 3 lineups (got %d)" % files.size())
	for f in files:
		if not f.ends_with(".json"):
			continue
		var lu: Dictionary = _load_json("res://data/lineups/" + f)
		var id: String = str(lu.get("id", f))
		var deck: Array = lu.get("deck", [])
		check(deck.size() == 5 and _unique(deck).size() == 5, id + ": deck has 5 distinct units")
		check(bands.has(lu.get("band", "")), id + ": valid band")
		var ok_units: Array = allowed.get(lu.get("leaderId", ""), [])
		check(not ok_units.is_empty(), id + ": known leader")
		for u in deck:
			check(ok_units.has(u), id + ": unit allowed by leader: " + str(u))
		var rounds: Array = lu.get("rounds", [])
		check(rounds.size() == 5, id + ": 5 rounds")
		for r in rounds.size():
			var total: int = 0
			for p: Dictionary in rounds[r]:
				check(deck.has(p["unit"]), "%s R%d: unit in deck (%s)" % [id, r + 1, p["unit"]])
				check(BattleGeometry.cell_ok(int(p["x"]), int(p["y"])), "%s R%d: cell (%s,%s) placeable" % [id, r + 1, p["x"], p["y"]])
				total += int(costs.get(p["unit"], 999))
			check(total <= int(budgets[r]), "%s R%d: cost %d <= %d" % [id, r + 1, total, int(budgets[r])])


## パラメータシート（docs/csv）の列数・参照が正しいこと。
func test_csv_valid() -> void:
	var errors: PackedStringArray = DataBuilder.validate()
	for e in errors:
		printerr("    csv: " + e)
	check(errors.is_empty(), "csv validation errors: %d" % errors.size())


## data/*.json が docs/csv から生成した内容と一致すること（CSV を直したら tools/build_data.gd を実行）。
func test_data_in_sync() -> void:
	var built: Dictionary = DataBuilder.build_all()
	for name: String in built:
		var expected: Variant = JSON.parse_string(JSON.stringify(built[name]))
		var actual: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + name))
		check(expected == actual, "data/%s is in sync with docs/csv" % name)


func _unique(a: Array) -> Array:
	var out: Array = []
	for x in a:
		if not out.has(x):
			out.append(x)
	return out
