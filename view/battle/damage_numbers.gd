class_name DamageNumbers
extends Node3D
## ダメージ数字（IMPLEMENTATION_PLAN §5.5）。Label3D のプール（最大 24、超過は最古を再利用）。
## 0.08s で 1.3→1.0 に縮み、0.7s で 0.6m 上昇、最後 0.25s でフェード。no_depth_test で常に手前。

const POOL := 24
const RISE := 0.6
const LIFE := 0.7
const FADE := 0.25
## 48px の文字を 1080p で約 48px に見せる大きさ（m / px）。
const PIXEL := 0.03

## 種類 → [色, 大きさ]
const STYLES := {
	&"phys": [Color("#FFFFFF"), 48],
	&"magic": [Color("#C9B6FF"), 48],
	&"heal": [Color("#8BF0BE"), 44],
	&"special": [Color("#FFE08A"), 72],
}

var speed_scale: float = 1.0
var _labels: Array[Label3D] = []
var _age: PackedFloat32Array = []
var _base: Array[Vector3] = []
var _next: int = 0


func _init() -> void:
	for i in POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = false
		l.pixel_size = PIXEL
		l.font = TsFonts.en()
		l.outline_size = 6
		l.outline_modulate = Color(0, 0, 0, 1)
		l.render_priority = 10
		l.outline_render_priority = 9
		l.visible = false
		add_child(l)
		_labels.append(l)
		_age.append(-1.0)
		_base.append(Vector3.ZERO)


## kind：&"phys" / &"magic" / &"heal" / &"special"
func show_number(pos: Vector3, value: int, kind: StringName) -> void:
	var st: Array = STYLES.get(kind, STYLES[&"phys"])
	var i := _next
	_next = (_next + 1) % POOL
	var l := _labels[i]
	l.text = ("+%d" if kind == &"heal" else "%d") % value
	l.modulate = st[0]
	l.font_size = int(st[1])
	l.outline_size = 6 if int(st[1]) < 60 else 8
	l.position = pos
	l.scale = Vector3.ONE * 1.3
	l.visible = true
	_age[i] = 0.0
	_base[i] = pos


func clear() -> void:
	for i in POOL:
		_labels[i].visible = false
		_age[i] = -1.0


func _process(delta: float) -> void:
	var d := delta * speed_scale
	for i in POOL:
		if _age[i] < 0.0:
			continue
		_age[i] += d
		var a := _age[i]
		var l := _labels[i]
		if a >= LIFE:
			l.visible = false
			_age[i] = -1.0
			continue
		var s := 1.0 + 0.3 * clampf(1.0 - a / 0.08, 0.0, 1.0)
		l.scale = Vector3.ONE * s
		var k := a / LIFE
		l.position = _base[i] + Vector3(0, RISE * (1.0 - (1.0 - k) * (1.0 - k)), 0)
		var fa := clampf((LIFE - a) / FADE, 0.0, 1.0)
		l.modulate.a = fa
		l.outline_modulate = Color(0, 0, 0, fa)
