class_name DamageNumbers
extends Node3D
## ダメージ数字（IMPLEMENTATION_PLAN §5.5、DESIGN_REVIEW_CR §3「ダメージ表示」）。Label3D のプール（超過は最古を再利用）。
## - 弾けるように出る：0→1.55 倍（0.06s）→ 1.0 へ戻る（0.16s まで、行き過ぎあり）→ 弧を描いて上昇 → 最後にフェード
## - 大きな一撃（BIG 以上・奥義）は大きく、金寄りの色で、出た瞬間に小さく震える
## - 同じ対象・同じ種類の数字は MERGE 秒以内なら合算して 1 つにまとめる（スライムの群れ・3 本の矢など）
## - 表示の間引きは BattleView 側（再生速度に応じたしきい値）
## no_depth_test で常に手前。

const POOL := 32
const RISE := 0.9
const LIFE := 0.7
const FADE := 0.25
const MERGE := 0.13   # 100〜150ms（MOTION_REVIEW_CR）
const BIG := 400
## 48px の文字を 1080p で約 48px に見せる大きさ（m / px）。
const PIXEL := 0.03

## 種類 → [色, 大きさ]（ダメージは象牙色、回復は緑と「+」）
## 大きさは画面高 800px で通常 約 22px、決定打 約 30px（BATTLE_REVIEW_CR_2。カメラ距離 約 93m・FOV 26° での値）
const STYLES := {
	&"phys": [Color("#FFF4E0"), 36],
	&"magic": [Color("#D3C2FF"), 36],
	&"heal": [Color("#8BF0BE"), 36],
	&"special": [Color("#FFD36E"), 44],
	&"tower": [Color("#FFF4E0"), 36],
	&"finish": [Color("#FFC861"), 40],
}

var speed_scale: float = 1.0
var _labels: Array[Label3D] = []
var _age: PackedFloat32Array = []
var _base: Array[Vector3] = []
var _key: Array[String] = []
var _val: PackedInt32Array = []
var _kind: Array[StringName] = []
var _drift: PackedFloat32Array = []
var _big: PackedByteArray = []
var _next: int = 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 991
	for i in POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = false
		l.pixel_size = PIXEL
		l.font = TsFonts.en()
		l.outline_size = 9
		l.outline_modulate = Color(0.03, 0.04, 0.09, 1)
		l.render_priority = 10
		l.outline_render_priority = 9
		l.visible = false
		add_child(l)
		_labels.append(l)
		_age.append(-1.0)
		_base.append(Vector3.ZERO)
		_key.append("")
		_val.append(0)
		_kind.append(&"")
		_drift.append(0.0)
		_big.append(0)


## kind：&"phys" / &"magic" / &"heal" / &"special" / &"tower"。key：合算の単位（対象の uid）。
func show_number(pos: Vector3, value: int, kind: StringName, key: String = "") -> void:
	if key != "":
		for i in POOL:
			if _age[i] >= 0.0 and _age[i] < MERGE and _key[i] == key and _kind[i] == kind:
				_val[i] += value
				_set_text(i)
				_age[i] = 0.0
				return
	var i := _next
	_next = (_next + 1) % POOL
	_key[i] = key
	_kind[i] = kind
	_val[i] = value
	# 近くにまだ出ている数字があれば、重ならないよう上へずらす（橋の混戦で数字同士が重ならないように）
	var bp := pos + Vector3(_rng.randf_range(-0.15, 0.15), 0, 0)
	for _k in 3:
		var hit := false
		for j in POOL:
			if j == i or _age[j] < 0.0 or _age[j] > 0.45:
				continue
			var d := _labels[j].position - bp
			if absf(d.x) < 1.1 and absf(d.y) < 0.6 and absf(d.z) < 1.5:
				hit = true
				break
		if not hit:
			break
		bp.y += 0.65
	_base[i] = bp
	_drift[i] = _rng.randf_range(-0.35, 0.35)
	_age[i] = 0.0
	_set_text(i)
	_labels[i].visible = true


func _set_text(i: int) -> void:
	var l := _labels[i]
	var kind := _kind[i]
	var st: Array = STYLES.get(kind, STYLES[&"phys"])
	var v := _val[i]
	var big := kind == &"special" or kind == &"finish" or (kind != &"heal" and v >= BIG)
	_big[i] = 1 if big else 0
	l.text = ("+%d" if kind == &"heal" else "%d") % v
	var col: Color = st[0]
	var size: int = int(st[1])
	if big and kind != &"special" and kind != &"finish":
		col = col.lerp(Color("#FFC861"), 0.55)
		size = int(size * 1.15)
	l.modulate = col
	l.font_size = size
	l.outline_size = 9 if size < 60 else 12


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
		var s: float
		if a < 0.06:
			s = 1.55 * (a / 0.06)
		elif a < 0.16:
			var k := (a - 0.06) / 0.1
			s = lerpf(1.55, 0.92, k)
		elif a < 0.24:
			s = lerpf(0.92, 1.0, (a - 0.16) / 0.08)
		else:
			s = 1.0
		if _big[i] == 1:
			s *= 1.1
		l.scale = Vector3.ONE * maxf(s, 0.01)
		var k2 := a / LIFE
		var rise := RISE * (1.0 - (1.0 - k2) * (1.0 - k2))
		var shake := Vector3.ZERO
		if _big[i] == 1 and a < 0.18:
			shake = Vector3(sin(a * 140.0) * 0.06, 0, 0)
		l.position = _base[i] + Vector3(_drift[i] * k2, rise, 0) + shake
		var fa := clampf((LIFE - a) / FADE, 0.0, 1.0)
		l.modulate.a = fa
		l.outline_modulate = Color(0.03, 0.04, 0.09, fa)
