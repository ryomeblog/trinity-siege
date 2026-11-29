extends ScreenBase
## S03 デッキ編成（UI_SPEC S03 / wireframes #s03）。6 種から 5 種を選ぶ。選択順に 1〜5。

const U = preload("res://scenes/s01_home/ui_build.gd")
const DECK_SIZE := 5
const TILTS := [-1.2, 0.8, -0.4, 1.0, -0.8, 0.6]

var btn_back: SlabButton
var btn_save: SlabButton
var cards: Array[CardView] = []
var unit_ids: Array[StringName] = []
var picked: Array[StringName] = []
var detail: TsPanel
var detail_box: VBoxContainer
var count_label: Label
var slots: Array[DeckSlot] = []
var shown: StringName = &""


func _build() -> void:
	AudioBus.play_bgm(&"bgm_deck")
	var d := U.data()
	var ld := d.leader(StringName(str(SaveData.d.get("leaderId", "lumia"))))
	unit_ids = ld.allowed_unit_ids.duplicate() if ld else d.unit_order.duplicate()
	for u in SaveData.d.get("deck", []):
		if unit_ids.has(StringName(u)) and not picked.has(StringName(u)) and picked.size() < DECK_SIZE:
			picked.append(StringName(u))

	U.bg(self)
	btn_back = U.header(self, "DECK", U.t("s03.title_jp"))
	btn_back.pressed.connect(_cancel)

	# カード 3×2
	var cw := (1190.0 - 56.0) / 3.0
	for i in unit_ids.size():
		var cv := CardView.new()
		add_child(cv)
		var col := i % 3
		var row := i / 3
		U.pos_tl(cv, 72 + col * (cw + 28), 180 + row * (345 + 26), cw, 345)
		cv.pivot_offset = Vector2(cw / 2.0, 345 / 2.0)
		cv.rotation_degrees = TILTS[i % TILTS.size()]
		cv.pressed.connect(_toggle.bind(unit_ids[i]))
		cv.mouse_entered.connect(_show_detail.bind(unit_ids[i]))
		cv.focus_entered.connect(_show_detail.bind(unit_ids[i]))
		cards.append(cv)

	# 詳細パネル
	detail = TsPanel.new()
	add_child(detail)
	detail.anchor_left = 1.0
	detail.anchor_right = 1.0
	detail.anchor_bottom = 1.0
	detail.offset_left = -72 - 540
	detail.offset_right = -72
	detail.offset_top = 150
	detail.offset_bottom = -190
	detail_box = U.vbox(detail, 16)

	# デッキ帯（下端）
	var bar := U.hbox(self, 14)
	U.pos_bl(bar, 72, 44, 1190, 120)
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	var cnt := U.vbox(bar, -6)
	cnt.custom_minimum_size = Vector2(150, 0)
	cnt.alignment = BoxContainer.ALIGNMENT_CENTER
	count_label = U.label(cnt, "", U.en(), 46)
	U.label(cnt, U.t("s03.selected"), U.spaced(TsFonts.body(), 3), 18, Color(TsColors.TEXT, 0.7))
	for i in DECK_SIZE:
		var s := DeckSlot.new()
		s.custom_minimum_size = Vector2(150, 100)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_child(s)
		slots.append(s)

	btn_save = U.slab_row(self, &"gold", "SAVE", U.t("s03.save_jp"), 48, 20)
	U.pos_br(btn_save, 72, 56, 540, 100)
	btn_save.pressed.connect(_save)

	# フォーカス：カード 3×2（十字）→ 下で SAVE
	for i in cards.size():
		var c := cards[i]
		var col := i % 3
		var row := i / 3
		var left: Control = cards[i - 1] if col > 0 else null
		var right: Control = cards[i + 1] if col < 2 and i + 1 < cards.size() else btn_save
		var up: Control = cards[i - 3] if row > 0 else btn_back
		var down: Control = cards[i + 3] if i + 3 < cards.size() else btn_save
		U.nb(c, left, up, right, down)
	U.nb(btn_save, cards[cards.size() - 1], cards[mini(2, cards.size() - 1)], null, null)
	U.nb(btn_back, null, null, cards[0], cards[0])
	initial_focus = cards[0]

	_refresh()
	_show_detail(picked[0] if not picked.is_empty() else unit_ids[0])
	U.hint_bar(self, [["a", U.t("s03.hint_pick")], ["x", U.t("s03.hint_detail")], ["b", U.t("hint.back")]])


func _toggle(uid: StringName) -> void:
	if picked.has(uid):
		picked.erase(uid)
		AudioBus.play_se(&"ui_remove")
	elif picked.size() < DECK_SIZE:
		picked.append(uid)
		AudioBus.play_se(&"ui_card_select")
	else:
		AudioBus.play_se(&"ui_denied")
	_refresh()
	_show_detail(uid)


func _refresh() -> void:
	var full := picked.size() == DECK_SIZE
	for i in cards.size():
		var uid := unit_ids[i]
		var n := picked.find(uid) + 1
		cards[i].bind(uid, &"on" if n > 0 else (&"off" if full else &"normal"), n)
	count_label.text = "%d / %d" % [picked.size(), DECK_SIZE]
	for i in slots.size():
		slots[i].bind(picked[i] if i < picked.size() else &"")
	btn_save.disabled = not full


func _show_detail(uid: StringName) -> void:
	if uid == shown:
		return
	shown = uid
	for c in detail_box.get_children():
		c.queue_free()
	var d := U.data()
	var u := d.unit(uid)
	var card: Dictionary = d.cards.get(uid, {})
	if u == null:
		return
	var accent := TsColors.MAGIC if u.damage_type == &"magic" else (TsColors.HEAL if u.damage_type == &"none" else TsColors.ALLY)
	var head := U.hbox(detail_box, 18)
	var face := FaceRing.new()
	face.texture = U.tex(U.face_path(uid))
	face.ring = accent
	face.custom_minimum_size = Vector2(96, 96)
	head.add_child(face)
	var names := U.vbox(head, -2)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(names, u.name_en, U.spaced(U.en(), 4), 18, accent.lightened(0.35))
	var jn := U.label(names, u.name, TsFonts.jp_display(), 32)
	jn.autowrap_mode = TextServer.AUTOWRAP_OFF
	var cost := U.vbox(head, -8)
	cost.alignment = BoxContainer.ALIGNMENT_CENTER
	U.label(cost, str(u.cost), U.en(), 56, TsColors.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.label(cost, "COST", U.spaced(TsFonts.body(), 3), 18).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var desc := U.label(detail_box, str(card.get("description", "")), TsFonts.body(), 18)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(450, 0)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 0)
	detail_box.add_child(grid)
	for kv: Array in _stats(u):
		var cell := StatCell.new()
		cell.custom_minimum_size = Vector2(209, 46)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var k := U.label(cell, kv[0], TsFonts.body(), 18)
		U.pos_tl(k, 0, 10, 120, 30)
		var v := U.label(cell, kv[1], U.en(), 22)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.anchor_left = 0.0
		v.anchor_right = 1.0
		v.offset_left = 80
		v.offset_right = -2
		v.offset_top = 4
		v.offset_bottom = 40

	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 12)
	detail_box.add_child(sw)
	_note_box(sw, U.t("s03.strong"), str(card.get("strong", "—")), TsColors.ALLY, TsColors.ALLY)
	_note_box(sw, U.t("s03.weak"), str(card.get("weak", "—")), TsColors.ENEMY, TsColors.ENEMY_SOFT)
	var combo := NoteBox.new()
	combo.bg = Color(TsColors.GOLD, 0.08)
	combo.edge = Color(0, 0, 0, 0)
	detail_box.add_child(combo)
	var cv := U.vbox(combo, 2)
	U.fill(cv)
	cv.offset_left = 16
	cv.offset_top = 12
	cv.offset_right = -16
	U.label(cv, U.t("s03.combo"), TsFonts.body_bold(), 18, TsColors.GOLD)
	var cl := U.label(cv, str(card.get("combo", "—")), TsFonts.body(), 18)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	combo.custom_minimum_size = Vector2(0, 100)


func _note_box(parent: Node, title: String, body: String, edge: Color, title_col: Color) -> void:
	var nbx := NoteBox.new()
	nbx.bg = Color(edge.r, edge.g, edge.b, 0.1)
	nbx.edge = edge
	nbx.custom_minimum_size = Vector2(0, 112)
	nbx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(nbx)
	var v := U.vbox(nbx, 2)
	U.fill(v)
	v.offset_left = 16
	v.offset_top = 10
	v.offset_right = -10
	U.label(v, title, U.spaced(TsFonts.body(), 4), 18, title_col)
	var l := U.label(v, body, TsFonts.body(), 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## ステータス 8 項目（UnitDef の整数を表示単位に戻す：距離 1/1000 タイル、時間は 20 Tick/秒）。
func _stats(u: UnitDef) -> Array:
	var cnt := ("×%d" % u.count) if u.count > 1 else ""
	var out: Array = []
	out.append([U.t("s03.stat.hp"), "%d%s" % [u.hp, cnt]])
	if u.target_mode == &"allies":
		out.append([U.t("s03.stat.heal"), "%d" % u.heal])
	else:
		var times := ("×%d" % u.arrows) if u.arrows > 1 else cnt
		out.append([U.t("s03.stat.atk"), "%d%s %s" % [u.atk, times, U.t("dmg.%s" % u.damage_type)]])
	out.append([U.t("s03.stat.interval"), "%.1fs" % (float(u.interval_ticks) / Fx.TPS)])
	var sp := float(u.speed) * Fx.TPS / Fx.ONE
	out.append([U.t("s03.stat.speed"), ("%.1f" % sp) if absf(sp * 10.0 - roundf(sp * 10.0)) < 0.01 else ("%.2f" % sp)])
	out.append([U.t("s03.stat.range"), "%.1f" % (float(u.range) / Fx.ONE)])
	var area := U.t("s03.area_single")
	if u.splash_radius > 0:
		area = "r %.1f" % (float(u.splash_radius) / Fx.ONE)
	elif u.target_count > 1:
		area = U.t("s03.area_multi", [u.target_count])
	out.append([U.t("s03.stat.area"), area])
	out.append([U.t("s03.stat.phys"), "%d%%" % u.phys_resist])
	out.append([U.t("s03.stat.magic"), "%d%%" % u.magic_resist])
	return out


func _save() -> void:
	if picked.size() != DECK_SIZE:
		AudioBus.play_se(&"ui_denied")
		return
	AudioBus.play_se(&"ui_confirm")
	SaveData.d["deck"] = picked.map(func(s: StringName) -> String: return String(s))
	SaveData.save()
	App.home()


func _primary() -> void:
	_save()


func _secondary() -> void:
	detail.visible = not detail.visible


## デッキ帯の 1 枠（カード絵の上 25% 付近を切り抜き、下に短い名前）。
class DeckSlot extends Control:
	var uid: StringName = &""
	var _tex: Texture2D
	var _name := ""

	func bind(id: StringName) -> void:
		uid = id
		_tex = null
		_name = ""
		if id != &"":
			_tex = load("res://assets/cards/card_%s.png" % id)
			_name = str(GameDataProvider.data.cards.get(id, {}).get("short", id))
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var poly := PackedVector2Array([Vector2(14, 0), Vector2(w, 0), Vector2(w - 14, h), Vector2(0, h)])
		if _tex == null:
			var line := poly.duplicate()
			line.append(poly[0])
			draw_colored_polygon(poly, Color(1, 1, 1, 0.04))
			draw_polyline(line, Color(TsColors.GOLD, 0.35), 1.5)
			return
		var ts := _tex.get_size()
		var sc := w / ts.x
		var src_h := h / sc
		var src := Rect2(0, (ts.y - src_h) * 0.25, ts.x, src_h)
		var uvs := PackedVector2Array()
		for p in poly:
			uvs.append(Vector2((src.position.x + p.x / sc) / ts.x, (src.position.y + p.y / sc) / ts.y))
		draw_colored_polygon(poly, Color.WHITE, uvs, _tex)
		draw_rect(Rect2(4, h - 28, w - 8, 28), Color(0.02, 0.03, 0.06, 0.8))
		var f := TsFonts.body_bold()
		var sw := f.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(f, Vector2((w - sw) / 2.0, h - 8), _name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TsColors.TEXT)


## 丸い顔アイコン＋色付きの輪。
class FaceRing extends Control:
	var texture: Texture2D
	var ring := TsColors.MAGIC

	func _draw() -> void:
		var r := minf(size.x, size.y) / 2.0
		var c := size / 2.0
		draw_circle(c, r, Color("#1a2240"))
		if texture:
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			for i in 48:
				var a := TAU * i / 48.0
				var v := Vector2(cos(a), sin(a))
				pts.append(c + v * (r - 2))
				uvs.append(Vector2(0.5, 0.5) + v * 0.5)
			draw_colored_polygon(pts, Color.WHITE, uvs, texture)
		draw_arc(c, r - 1, 0, TAU, 64, ring, 2.0, true)


## ステータスの 1 行（下線）。
class StatCell extends Control:
	func _draw() -> void:
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color(1, 1, 1, 0.12), 1.0)


## 得意・苦手・組み合わせの箱。
class NoteBox extends Control:
	var bg := Color(1, 1, 1, 0.05)
	var edge := TsColors.ALLY

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		if edge.a > 0.0:
			draw_rect(Rect2(0, 0, 3, size.y), edge)
