class_name TsFonts
extends RefCounted
## フォント（IMPLEMENTATION_PLAN §4.1）。読み込みはキャッシュする。

static var _cache: Dictionary = {}


static func _file(path: String) -> FontFile:
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


## ロゴ・VICTORY（Cinzel 800）
static func serif() -> Font:
	return _variation("serif", "res://assets/fonts/Cinzel-Variable.ttf", 800, false)


## 英字見出し・数値（Oswald 700 斜体）
static func en() -> Font:
	return _variation("en", "res://assets/fonts/Oswald-Variable.ttf", 700, true)


static func en_regular() -> Font:
	return _variation("en_r", "res://assets/fonts/Oswald-Variable.ttf", 500, true)


## 和文見出し
static func jp_display() -> Font:
	return _file("res://assets/fonts/DelaGothicOne-Regular.ttf")


static func body() -> Font:
	return _file("res://assets/fonts/ZenKakuGothicNew-Regular.ttf")


static func body_bold() -> Font:
	return _file("res://assets/fonts/ZenKakuGothicNew-Bold.ttf")


static func _variation(key: String, path: String, weight: int, italic: bool) -> Font:
	if _cache.has(key):
		return _cache[key]
	var fv := FontVariation.new()
	fv.base_font = _file(path)
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	if italic:
		fv.variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)  # Godot の例どおりの斜体（x 軸に傾き）
	_cache[key] = fv
	return fv
