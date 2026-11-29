class_name SpriteSheet
extends RefCounted
## キャラクターのスプライトシート（assets/characters/<id>/<id>_<front|back>.png と同名 .json）。
## json：{cell:[w,h], fps, origin:"bottom_center", motions:{name:{row,frames,loop}}}。IMPLEMENTATION_PLAN §5.2。

static var _cache: Dictionary = {}

var texture: Texture2D
var cell: Vector2i = Vector2i(256, 256)
var fps: float = 12.0
var motions: Dictionary = {}


static func of(unit_id: StringName, facing: StringName) -> SpriteSheet:
	var key := "%s_%s" % [unit_id, facing]
	if _cache.has(key):
		return _cache[key]
	var s := SpriteSheet.new()
	var base := "res://assets/characters/%s/%s" % [unit_id, key]
	if ResourceLoader.exists(base + ".png"):
		s.texture = load(base + ".png")
	if FileAccess.file_exists(base + ".json"):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		if v is Dictionary:
			var c: Array = v.get("cell", [256, 256])
			s.cell = Vector2i(int(c[0]), int(c[1]))
			s.fps = float(v.get("fps", 12))
			s.motions = v.get("motions", {})
	_cache[key] = s
	return s


func has(motion: StringName) -> bool:
	return motions.has(String(motion))


func frames(motion: StringName) -> int:
	var m: Dictionary = motions.get(String(motion), {})
	return int(m.get("frames", 1))


func loops(motion: StringName) -> bool:
	var m: Dictionary = motions.get(String(motion), {})
	return bool(m.get("loop", false))


## モーションの長さ（秒）。
func duration(motion: StringName) -> float:
	return frames(motion) / maxf(fps, 1.0)


func region(motion: StringName, frame: int) -> Rect2:
	var m: Dictionary = motions.get(String(motion), {})
	var row: int = int(m.get("row", 0))
	var n: int = maxi(1, int(m.get("frames", 1)))
	var f: int = clampi(frame, 0, n - 1)
	return Rect2(f * cell.x, row * cell.y, cell.x, cell.y)
