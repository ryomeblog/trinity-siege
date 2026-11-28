extends SceneTree
## テストランナー。実行:
##   godot --headless --path . -s res://tests/run_tests.gd
## テストを追加したら TESTS に関数名を足す。

const TESTS: Array[String] = [
	"test_main_scene_loads",
]

var _failures: int = 0
var _count: int = 0


func _initialize() -> void:
	for t in TESTS:
		var before: int = _failures
		call(t)
		print(("  ok   " if _failures == before else "  FAIL ") + t)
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
