class_name UiBuild
extends RefCounted
## 画面組み立ての小道具（S01〜S10 で共用）。配置は基準 1920×1080 の座標で書き、
## 上辺の要素は top アンカー、下辺の要素は bottom アンカーで置く（IMPLEMENTATION_PLAN §7.3）。

static var _fonts: Dictionary = {}
static var _shaders: Dictionary = {}
static var _tex: Dictionary = {}

const FADE_BOTTOM_SHADER := "shader_type canvas_item;
uniform float start_y = 0.75;
uniform float end_y = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.a *= 1.0 - smoothstep(start_y, end_y, UV.y);
	COLOR = c;
}"

## 敵タワー：色相 +160°、彩度 ×1.5、明度 ×0.92（IMPLEMENTATION_PLAN §0）。
const ENEMY_TINT_SHADER := "shader_type canvas_item;
uniform float hue_deg = 160.0;
uniform float sat = 1.5;
uniform float bright = 0.92;
uniform float alpha_mul = 1.0;
vec3 hue_rotate(vec3 c, float a) {
	float cs = cos(a);
	float sn = sin(a);
	mat3 m = mat3(
		vec3(0.213 + cs * 0.787 - sn * 0.213, 0.213 - cs * 0.213 + sn * 0.143, 0.213 - cs * 0.213 - sn * 0.787),
		vec3(0.715 - cs * 0.715 - sn * 0.715, 0.715 + cs * 0.285 + sn * 0.140, 0.715 - cs * 0.715 + sn * 0.715),
		vec3(0.072 - cs * 0.072 + sn * 0.928, 0.072 - cs * 0.072 - sn * 0.283, 0.072 + cs * 0.928 + sn * 0.072));
	return m * c;
}
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	vec3 h = hue_rotate(c.rgb, radians(hue_deg));
	float l = dot(h, vec3(0.2126, 0.7152, 0.0722));
	h = mix(vec3(l), h, sat) * bright;
	COLOR = vec4(clamp(h, 0.0, 1.0), c.a * alpha_mul);
}"


static func t(key: String, args: Array = []) -> String:
	return GameDataProvider.t(key, args)


static func data() -> GameData:
	return GameDataProvider.data


# ---------------------------------------------------------------- フォント

## 字間（letter-spacing）付きのフォント。
static func spaced(base: Font, px: int) -> Font:
	if px == 0:
		return base
	var key := "%d:%d" % [base.get_instance_id(), px]
	if not _fonts.has(key):
		var fv: FontVariation
		if base is FontVariation:
			fv = (base as FontVariation).duplicate()
		else:
			fv = FontVariation.new()
			fv.base_font = base
		fv.spacing_glyph = px
		_fonts[key] = fv
	return _fonts[key]


## Oswald（weight 指定・斜体）。en() の wght キーが文字列のため効かないので、タグ（int）で指定する。
static func en(weight: int = 700, italic: bool = true) -> Font:
	var key := "en:%d:%s" % [weight, italic]
	if not _fonts.has(key):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Oswald-Variable.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		if italic:
			fv.variation_transform = Transform2D(Vector2(1, 0.2), Vector2(0, 1), Vector2.ZERO)
		_fonts[key] = fv
	return _fonts[key]


## Cinzel 800（ロゴ・VICTORY）。
static func serif(weight: int = 800) -> Font:
	var key := "serif:%d" % weight
	if not _fonts.has(key):
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Cinzel-Variable.ttf")
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = fv
	return _fonts[key]


# ---------------------------------------------------------------- 配置

static func pos_tl(c: Control, x: float, y: float, w: float, h: float) -> Control:
	c.anchor_left = 0.0
	c.anchor_right = 0.0
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h
	return c


static func pos_tr(c: Control, right: float, y: float, w: float, h: float) -> Control:
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = -right - w
	c.offset_right = -right
	c.offset_top = y
	c.offset_bottom = y + h
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return c


static func pos_bl(c: Control, x: float, bottom: float, w: float, h: float) -> Control:
	c.anchor_left = 0.0
	c.anchor_right = 0.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = x
	c.offset_right = x + w
	c.offset_top = -bottom - h
	c.offset_bottom = -bottom
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return c


static func pos_br(c: Control, right: float, bottom: float, w: float, h: float) -> Control:
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -right - w
	c.offset_right = -right
	c.offset_top = -bottom - h
	c.offset_bottom = -bottom
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return c


## 横は中央基準（cx は中央からのずれ）、縦は top。
static func pos_tc(c: Control, cx: float, y: float, w: float, h: float) -> Control:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = cx - w / 2.0
	c.offset_right = cx + w / 2.0
	c.offset_top = y
	c.offset_bottom = y + h
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	return c


## 横は中央基準、縦は bottom。
static func pos_bc(c: Control, cx: float, bottom: float, w: float, h: float) -> Control:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = cx - w / 2.0
	c.offset_right = cx + w / 2.0
	c.offset_top = -bottom - h
	c.offset_bottom = -bottom
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return c


## 基準 1080 の中で縦位置を中央基準にする（16:10 で余白を上下に配る要素用）。cy は画面中央からのずれ。
static func pos_mid(c: Control, x: float, cy: float, w: float, h: float, from_right: bool = false) -> Control:
	c.anchor_top = 0.5
	c.anchor_bottom = 0.5
	c.offset_top = cy - h / 2.0
	c.offset_bottom = cy + h / 2.0
	if from_right:
		c.anchor_left = 1.0
		c.anchor_right = 1.0
		c.offset_left = -x - w
		c.offset_right = -x
	else:
		c.anchor_left = 0.0
		c.anchor_right = 0.0
		c.offset_left = x
		c.offset_right = x + w
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	return c


## 親の左上からの位置に置く（サイズは中身に合わせる）。
static func at(c: Control, x: float, y: float) -> Control:
	c.position = Vector2(x, y)
	return c


## 共通背景（TsBackground）を全面に敷く。
static func bg(root: Control) -> TsBackground:
	var b := TsBackground.new()
	root.add_child(b)
	fill(b)
	return b


static func fill(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0
	return c


# ---------------------------------------------------------------- 部品

static func label(parent: Node, text: String, font: Font, size: int, color: Color = TsColors.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", maxi(size, 18))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(l)
	return l


## 光る文字（text-shadow の代わりに影の輪郭を太らせる）。
static func glow(l: Label, color: Color, size: int = 12, offset: Vector2 = Vector2.ZERO) -> Label:
	l.add_theme_color_override("font_shadow_color", color)
	l.add_theme_constant_override("shadow_outline_size", size)
	l.add_theme_constant_override("shadow_offset_x", int(offset.x))
	l.add_theme_constant_override("shadow_offset_y", int(offset.y))
	return l


static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


static func image(parent: Node, path: String, stretch: TextureRect.StretchMode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = stretch
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(r)
	return r


## 高さを決めると幅は画像の縦横比から決まる。
static func aspect_w(path: String, h: float) -> float:
	var tx := tex(path)
	if tx == null:
		return h
	return h * float(tx.get_width()) / float(tx.get_height())


static func rect(parent: Node, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(r)
	return r


static func vbox(parent: Node, sep: int = 0) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(b)
	return b


static func hbox(parent: Node, sep: int = 0) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(b)
	return b


## 放射グラデーション（CSS の radial-gradient(ellipse) 相当）。
static func radial(parent: Node, color: Color, inner: float = 0.0) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	g.set_offset(0, inner)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(r)
	return r


static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]


static func fade_bottom(c: CanvasItem, start_y: float = 0.75) -> void:
	var m := ShaderMaterial.new()
	m.shader = shader(FADE_BOTTOM_SHADER)
	m.set_shader_parameter("start_y", start_y)
	c.material = m


static func enemy_tint(c: CanvasItem, alpha: float = 1.0) -> void:
	var m := ShaderMaterial.new()
	m.shader = shader(ENEMY_TINT_SHADER)
	m.set_shader_parameter("alpha_mul", alpha)
	c.material = m


static func ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		ignore_mouse(c)


## 平行四辺形ボタン（中身は子の HBox で自由に組む）。variant に合わせた文字色を返せるよう meta に入れる。
static func slab(parent: Node, variant: StringName) -> SlabButton:
	var b := SlabButton.new()
	b.variant = variant
	if parent:
		parent.add_child(b)
	return b


static func fg(variant: StringName) -> Color:
	match variant:
		&"gold":
			return TsColors.NAVY
		&"red":
			return Color.WHITE
		_:
			return TsColors.TEXT


## 英字（Oswald 斜体）＋和文（Dela）を横並びで中央に置いたスラブボタン。
static func slab_row(parent: Node, variant: StringName, en: String, jp: String, en_size: int = 46, jp_size: int = 20, icon_path: String = "") -> SlabButton:
	var b := slab(parent, variant)
	var row := hbox(b, 18)
	fill(row)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var col := fg(variant)
	if icon_path != "":
		var ic := image(row, icon_path)
		ic.custom_minimum_size = Vector2(26, 26)
		ic.modulate = col
	if en != "":
		var l := label(row, en, en(), en_size, col)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if jp != "":
		var j := label(row, jp, spaced(TsFonts.jp_display() if en != "" else TsFonts.body_bold(), 4 if en != "" else 2), jp_size, col)
		j.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return b


## 左上の「戻る」＋英字大見出し＋和文小見出し（IMPLEMENTATION_PLAN §7 共通）。戻るボタンを返す。
static func header(root: Control, title_en: String, sub: String) -> SlabButton:
	var back := slab_row(root, &"dark", "", t("common.back"), 46, 20, "res://assets/ui/icons/back.svg")
	pos_tl(back, -26, 44, 176, 64)
	var hl := label(root, title_en, en(), 64, TsColors.LIGHT)
	pos_tl(hl, 180, 30, 1000, 84)
	var sl := label(root, sub, spaced(TsFonts.jp_display(), 7), 18, TsColors.GOLD)
	pos_tl(sl, 180, 104, 1000, 30)
	return back


## 英字ラベル（.lbl：Oswald 斜体・字間 0.3em・金）。
static func lbl(parent: Node, text: String, size: int = 20, color: Color = TsColors.GOLD) -> Label:
	return label(parent, text, spaced(en(), int(size * 0.3)), size, color)


static func rank_tex_path(band: StringName) -> String:
	return "res://assets/ui/ranks/%s.png" % band


static func face_path(unit_id: StringName) -> String:
	return "res://assets/characters/%s/%s_face.png" % [unit_id, unit_id]


static func leader_asset(leader_id: StringName, file: String) -> String:
	var p := "res://assets/leaders/%s/%s.png" % [leader_id, file]
	if ResourceLoader.exists(p):
		return p
	return "res://assets/leaders/lumia/%s.png" % file


## 3 桁区切り。
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func signed(n: int) -> String:
	return ("+" if n > 0 else ("±" if n == 0 else "")) + num(n)


static func player_name() -> String:
	var n: String = str(SaveData.d.get("player", {}).get("displayName", ""))
	return n if n.strip_edges() != "" else t("ui.player_default")


# ---------------------------------------------------------------- フォーカス

## 隣接フォーカスを明示設定（null は設定しない）。
static func nb(c: Control, left: Control = null, up: Control = null, right: Control = null, down: Control = null) -> void:
	if left:
		c.focus_neighbor_left = c.get_path_to(left)
	if up:
		c.focus_neighbor_top = c.get_path_to(up)
	if right:
		c.focus_neighbor_right = c.get_path_to(right)
	if down:
		c.focus_neighbor_bottom = c.get_path_to(down)


## 縦一列に上下をつなぐ。
static func chain_v(list: Array) -> void:
	for i in list.size():
		var c: Control = list[i]
		nb(c, null, list[i - 1] if i > 0 else null, null, list[i + 1] if i + 1 < list.size() else null)


## 横一列に左右をつなぐ。
static func chain_h(list: Array) -> void:
	for i in list.size():
		var c: Control = list[i]
		nb(c, list[i - 1] if i > 0 else null, null, list[i + 1] if i + 1 < list.size() else null, null)


static func hint_bar(root: Control, items: Array) -> HintBar:
	var hb := HintBar.new()
	root.add_child(hb)
	hb.set_hints(items)
	return hb


# ---------------------------------------------------------------- 確認ダイアログ

## 画面上に確認パネルを出す。はい→on_yes、いいえ/Esc→閉じる。
static func confirm(root: Control, text: String, on_yes: Callable) -> Control:
	var prev := root.get_viewport().gui_get_focus_owner()
	var layer := ConfirmLayer.new()
	root.add_child(layer)
	fill(layer)
	var dim := rect(layer, Color(0, 0, 0, 0.6))
	fill(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := TsPanel.new()
	layer.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -150
	panel.offset_bottom = 150
	var v := vbox(panel, 36)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var l := label(v, text, TsFonts.body_bold(), 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := hbox(v, 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var no := slab_row(row, &"dark", "", t("common.no"), 30, 22)
	no.custom_minimum_size = Vector2(220, 72)
	var yes := slab_row(row, &"gold", "", t("common.yes"), 30, 22)
	yes.custom_minimum_size = Vector2(220, 72)
	chain_h([no, yes])
	nb(no, null, no, null, no)
	nb(yes, null, yes, null, yes)
	var close := func() -> void:
		layer.queue_free()
		if is_instance_valid(prev):
			prev.grab_focus()
	no.pressed.connect(close)
	yes.pressed.connect(func() -> void:
		layer.queue_free()
		on_yes.call())
	layer.on_cancel = close
	no.grab_focus()
	return layer


class ConfirmLayer extends Control:
	var on_cancel: Callable

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			AudioBus.play_se(&"ui_cancel")
			if on_cancel.is_valid():
				on_cancel.call()

	func _input(event: InputEvent) -> void:
		# 確認中は画面側のショートカット（Space 等）を通さない
		if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_SPACE:
			var f := get_viewport().gui_get_focus_owner()
			if f is BaseButton:
				(f as BaseButton).pressed.emit()
			get_viewport().set_input_as_handled()


## 放射光の背景（S08・S09）：縦グラデーション＋中心から伸びる光条。
class RaysBg extends Control:
	var center := Vector2(0.3, 0.45)
	var ray_color := Color(1.0, 0.945, 0.79, 0.07)
	var top_color := Color("#0A1527")
	var bottom_color := Color("#04070D")
	var ray_deg := 6.0
	var period_deg := 18.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([top_color, top_color, bottom_color, bottom_color]))
		var c := Vector2(w * center.x, h * center.y)
		var r := (w + h) * 1.5
		var a := 0.0
		while a < 360.0:
			var a0 := deg_to_rad(a - 90.0)
			var a1 := deg_to_rad(a + ray_deg - 90.0)
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r]), ray_color)
			a += period_deg


## 薄い金の背景の箱。
class NoteBoxPlain extends Control:
	var bg := Color(0.91, 0.78, 0.48, 0.08)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), bg)


## 上辺に色線のある枠（集計値など）。
class TopLine extends Control:
	var color := TsColors.ALLY

	func _draw() -> void:
		draw_rect(Rect2(0, 0, size.x, 2), color)
