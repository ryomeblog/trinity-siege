class_name BattleOverlay
extends Control
## 戦闘の 2D 演出（BattleView の CanvasLayer 内。S07 では全画面、S12 では縮小表示のビューポート内）。
## サドンデスの縁取り＋「SUDDEN DEATH」、メイン破壊の全画面閃光、アサシン奥義のカットイン（0.6s）。
## 座標は基準 1920×1080 で作り、実寸に合わせて拡縮する。

const BASE := Vector2(1920, 1080)

var _sudden: bool = false
var _sudden_t: float = 0.0
var _flash: ColorRect
var _sudden_label: Label
var _cutin: Control
var _cutin_name: Label
var _cutin_skill: Label
var _cutin_tw: Tween


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 0.96, 0.85, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_sudden_label = Label.new()
	_sudden_label.text = BattleView.txt("s07.sudden_death")
	_sudden_label.add_theme_font_override("font", TsFonts.en())
	_sudden_label.add_theme_font_size_override("font_size", 96)
	_sudden_label.add_theme_color_override("font_color", TsColors.LIGHT)
	_sudden_label.add_theme_color_override("font_outline_color", TsColors.ENEMY)
	_sudden_label.add_theme_constant_override("outline_size", 10)
	_sudden_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sudden_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sudden_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sudden_label.modulate.a = 0.0
	add_child(_sudden_label)
	_build_cutin()
	resized.connect(_layout)
	_layout()


func _build_cutin() -> void:
	_cutin = Control.new()
	_cutin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin.size = Vector2(820, 180)
	_cutin.visible = false
	_cutin.clip_contents = true
	add_child(_cutin)
	_cutin.draw.connect(func() -> void:
		var w := 820.0
		var h := 180.0
		var pts := PackedVector2Array([Vector2(0, h * 0.18), Vector2(w, 0), Vector2(w, h * 0.82), Vector2(0, h)])
		_cutin.draw_polygon(pts, PackedColorArray([TsColors.NAVY, Color(0.08, 0.12, 0.21, 0.0), Color(0.08, 0.12, 0.21, 0.0), TsColors.NAVY]))
		var tex: Texture2D = load("res://assets/characters/assassin/assassin_cutin.png")
		if tex:
			_cutin.draw_texture_rect_region(tex, Rect2(0, 22, 520, 130), Rect2(0, 0, tex.get_width(), tex.get_width() * 130.0 / 520.0)))
	_cutin_name = Label.new()
	_cutin_name.text = BattleView.txt("s07.cutin_unit")
	_cutin_name.add_theme_font_override("font", TsFonts.en())
	_cutin_name.add_theme_font_size_override("font_size", 22)
	_cutin_name.add_theme_color_override("font_color", TsColors.ALLY)
	_cutin_name.position = Vector2(300, 48)
	_cutin.add_child(_cutin_name)
	_cutin_skill = Label.new()
	_cutin_skill.text = BattleView.txt("s07.cutin_skill")
	_cutin_skill.add_theme_font_override("font", TsFonts.en())
	_cutin_skill.add_theme_font_size_override("font_size", 60)
	_cutin_skill.add_theme_color_override("font_color", TsColors.LIGHT)
	_cutin_skill.add_theme_color_override("font_outline_color", Color(1, 0.24, 0.37, 0.8))
	_cutin_skill.add_theme_constant_override("outline_size", 6)
	_cutin_skill.position = Vector2(300, 74)
	_cutin.add_child(_cutin_skill)


func _k() -> float:
	return size.y / BASE.y if size.y > 0 else 1.0


func _layout() -> void:
	var k := _k()
	_cutin.scale = Vector2(k, k)
	_cutin.position = Vector2(_cutin.position.x, 600.0 * k)
	_sudden_label.add_theme_font_size_override("font_size", maxi(24, int(96 * k)))
	queue_redraw()


func set_sudden(on: bool, animate: bool = true) -> void:
	_sudden = on
	_sudden_t = 0.0
	if on and animate:
		var tw := create_tween()
		_sudden_label.modulate.a = 0.0
		_sudden_label.scale = Vector2.ONE
		# 中央の告知は開始時だけ 0.75s（BATTLE_REVIEW_CR_2：以後はタイマーの表示と細い赤枠）
		tw.tween_property(_sudden_label, "modulate:a", 1.0, 0.1)
		tw.tween_interval(0.45)
		tw.tween_property(_sudden_label, "modulate:a", 0.0, 0.2)
	else:
		_sudden_label.modulate.a = 0.0
	queue_redraw()


## メイン破壊：白のピークは約 100ms（0.04s で上がり 0.06s 保ち、0.25s で引く）。
func main_flash() -> void:
	var tw := create_tween()
	_flash.color.a = 0.0
	tw.tween_property(_flash, "color:a", 0.6, 0.03)
	tw.tween_interval(0.05)   # 白のピーク 約 80ms（BATTLE_REVIEW_CR_3 #6）
	tw.tween_property(_flash, "color:a", 0.0, 0.25)


## アサシン奥義のカットイン（0.6s）。side 1（敵）は文字を紅に。
func cutin(side: int) -> void:
	if _cutin_tw and _cutin_tw.is_running():
		return
	var k := _k()
	_cutin_name.add_theme_color_override("font_color", TsColors.ALLY if side == 0 else TsColors.ENEMY_SOFT)
	_cutin.visible = true
	_cutin.modulate.a = 1.0
	_cutin.position = Vector2(-820.0 * k, 600.0 * k)
	_cutin.queue_redraw()
	_cutin_tw = create_tween()
	_cutin_tw.tween_property(_cutin, "position:x", 0.0, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_cutin_tw.tween_interval(0.36)
	_cutin_tw.tween_property(_cutin, "modulate:a", 0.0, 0.12)
	_cutin_tw.tween_callback(func() -> void: _cutin.visible = false)


func reset() -> void:
	set_sudden(false, false)
	_flash.color.a = 0.0
	_cutin.visible = false


func _process(delta: float) -> void:
	if _sudden:
		_sudden_t += delta
		if _sudden_t < 1.0 or int(_sudden_t * 10.0) % 3 == 0:
			queue_redraw()


func _draw() -> void:
	if not _sudden:
		return
	var w := size.x
	var h := size.y
	# 開始時だけ太い縁取りのパルス（0.8s で消える）、以後は細い赤枠だけ
	var start := clampf(1.0 - _sudden_t / 0.8, 0.0, 1.0)
	draw_rect(Rect2(1, 1, w - 2, h - 2), Color(TsColors.ENEMY, 0.55 + 0.15 * sin(_sudden_t * 3.0)), false, 2.0)
	if start <= 0.0:
		return
	var pulse := start
	var e := minf(w, h) * 0.08
	var c0 := Color(TsColors.ENEMY, 0.55 * pulse)
	var c1 := Color(TsColors.ENEMY, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - e, e), Vector2(e, e)]), PackedColorArray([c0, c0, c1, c1]))
	draw_polygon(PackedVector2Array([Vector2(0, h), Vector2(e, h - e), Vector2(w - e, h - e), Vector2(w, h)]), PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(e, e), Vector2(e, h - e), Vector2(0, h)]), PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(w, 0), Vector2(w, h), Vector2(w - e, h - e), Vector2(w - e, e)]), PackedColorArray([c0, c0, c1, c1]))

