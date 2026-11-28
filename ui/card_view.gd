@tool
class_name CardView
extends Button
## カード（カード絵・コスト菱形・役割・英字名・和名・HP/ATK・選択番号）。IMPLEMENTATION_PLAN §2.8。
## bind(unit_id, state)：state = &"on"（選択中）/ &"off"（非選択で暗く）/ &"normal"。

@export var unit_id: StringName = &"guardian":
	set(v):
		unit_id = v
		_load()
@export var compact: bool = false   # 手札など小さい表示（名前とコストだけ）
var state: StringName = &"normal"
var slot_number: int = 0
var _tex: Texture2D
var _u: UnitDef
var _card: Dictionary = {}


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_load()
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func bind(id: StringName, st: StringName = &"normal", number: int = 0) -> void:
	state = st
	slot_number = number
	unit_id = id
	queue_redraw()


func _load() -> void:
	var path := "res://assets/cards/card_%s.png" % unit_id
	_tex = load(path) if ResourceLoader.exists(path) else null
	if not Engine.is_editor_hint() and has_node("/root/GameDataProvider"):
		var gd: GameData = get_node("/root/GameDataProvider").data
		_u = gd.unit(unit_id)
		_card = gd.cards.get(unit_id, {})
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cut := 30.0 if not compact else 18.0
	var clip := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h - cut), Vector2(w - cut, h), Vector2(0, h)])
	draw_polygon(clip, PackedColorArray([TsColors.NAVY]))
	if _tex:
		var ts := _tex.get_size()
		var scale := maxf(w / ts.x, h / ts.y)
		var dw := ts.x * scale
		var dh := ts.y * scale
		var src_w := w / scale
		var src_h := h / scale
		var src := Rect2((ts.x - src_w) / 2.0, (ts.y - src_h) * (0.25 if compact else 0.5), src_w, src_h)
		draw_texture_rect_region(_tex, Rect2(0, 0, w, h - (cut if false else 0)), src, Color(1, 1, 1, 0.45 if state == &"off" else 1.0))
	# 下部の陰
	var shade_top := h * (0.45 if not compact else 0.55)
	draw_polygon(PackedVector2Array([Vector2(0, shade_top), Vector2(w, shade_top), Vector2(w, h - cut), Vector2(w - cut, h), Vector2(0, h)]),
		PackedColorArray([Color(0.02, 0.03, 0.06, 0), Color(0.02, 0.03, 0.06, 0), Color(0.02, 0.03, 0.06, 0.95), Color(0.02, 0.03, 0.06, 0.95), Color(0.02, 0.03, 0.06, 0.95)]))
	var name_jp: String = _u.name if _u else String(unit_id)
	var name_en: String = _u.name_en if _u else ""
	var cost: int = _u.cost if _u else 0
	if compact:
		draw_string(TsFonts.body_bold(), Vector2(12, h - 12), str(_card.get("short", name_jp)), HORIZONTAL_ALIGNMENT_LEFT, w - 50, 18, TsColors.TEXT)
		draw_string(TsFonts.en(), Vector2(w - 34, h - 10), str(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, TsColors.GOLD)
	else:
		# コスト菱形
		var c := Vector2(42, 42)
		draw_polygon(PackedVector2Array([c + Vector2(0, -32), c + Vector2(32, 0), c + Vector2(0, 32), c + Vector2(-32, 0)]), PackedColorArray([TsColors.NAVY]))
		draw_polyline(PackedVector2Array([c + Vector2(0, -32), c + Vector2(32, 0), c + Vector2(0, 32), c + Vector2(-32, 0), c + Vector2(0, -32)]), TsColors.GOLD, 2.0, true)
		var cs := TsFonts.en().get_string_size(str(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		draw_string(TsFonts.en(), c + Vector2(-cs.x / 2.0, 11), str(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, TsColors.GOLD)
		var role: String = str(_card.get("role", ""))
		if role != "":
			var rs := TsFonts.body().get_string_size(role, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			draw_rect(Rect2(w - rs.x - 30, 16, rs.x + 16, 30), Color(0.02, 0.03, 0.06, 0.7))
			draw_string(TsFonts.body(), Vector2(w - rs.x - 22, 38), role, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TsColors.TEXT)
		draw_string(TsFonts.en(), Vector2(20, h - 90), name_en, HORIZONTAL_ALIGNMENT_LEFT, w - 40, 18, TsColors.GOLD)
		draw_string(TsFonts.jp_display(), Vector2(20, h - 54), name_jp, HORIZONTAL_ALIGNMENT_LEFT, w - 40, 28, TsColors.TEXT)
		if _u:
			var hp := "%d" % _u.hp + ("×%d" % _u.count if _u.count > 1 else "")
			var atk := ("%d" % _u.atk if _u.atk > 0 else "—") + ("×%d" % _u.arrows if _u.arrows > 1 else ("×%d" % _u.count if _u.count > 1 else ""))
			draw_string(TsFonts.en_regular(), Vector2(20, h - 22), "HP %s   ATK %s" % [hp, atk], HORIZONTAL_ALIGNMENT_LEFT, w - 40, 19, TsColors.TEXT_DIM)
	if state == &"on" or has_focus():
		var line := clip.duplicate()
		line.append(clip[0])
		draw_polyline(line, TsColors.GOLD, 3.0, true)
	if slot_number > 0:
		var tri := PackedVector2Array([Vector2(w, h - 72), Vector2(w, h - cut), Vector2(w - cut, h), Vector2(w - 72, h)])
		draw_polygon(tri, PackedColorArray([TsColors.GOLD]))
		draw_string(TsFonts.en(), Vector2(w - 30, h - 10), str(slot_number), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, TsColors.NAVY)
