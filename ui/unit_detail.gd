class_name UnitDetail
extends RefCounted
## S03・S06 共通のユニット詳細欄（DESIGN_REVIEW_CR §3「ユニット詳細欄」）。
## 上から：カード（大）＋名前・コスト・クラス → 説明 → 使い方リプレイ（UnitDemo）→ ステータスのタイル（アイコン＋項目＋値、最後は占有マス）
## → 相性の良いユニット（ミニカード、cards.csv の synergy_units）。
## 値は UnitDef の整数を表示単位に戻す（距離 1/1000 タイル、時間 20 Tick/秒）。ヒーラーは回復を先頭、スライムは 1 体あたりと出現数を分ける。

const U = preload("res://scenes/s01_home/ui_build.gd")
const ICON_DIR := "res://assets/ui/icons/"
const PANEL_LEFT := -760.0
const DEMO_H := 230.0


static func right_panel(parent: Control) -> PanelContainer:
	var panel := TsKit.frame_panel(44)
	parent.add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = PANEL_LEFT
	panel.offset_right = -60
	panel.offset_top = 40
	panel.offset_bottom = -200
	return panel


const SCROLL_GAP := 20        # 内容とスクロールバーの間（バーがタイルの枠に重ならない）
const SCROLL_SHIFT := 16      # 枠のパネルに直接入れるとき、スクロールバーを枠の右寄りへずらす量


static func scroll_box(parent: Container) -> VBoxContainer:
	if parent is PanelContainer:
		var sb := (parent as PanelContainer).get_theme_stylebox("panel").duplicate() as StyleBox
		sb.content_margin_right = maxf(16.0, sb.content_margin_right - SCROLL_SHIFT)
		parent.add_theme_stylebox_override("panel", sb)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_right", SCROLL_GAP)
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(mc)
	var box := U.vbox(mc, 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


static func build(parent: VBoxContainer, uid: StringName) -> void:
	var d := U.data()
	var u := d.unit(uid)
	var card: Dictionary = d.cards.get(uid, {})
	if u == null:
		return
	var accent := TsColors.MAGIC if u.damage_type == &"magic" else (TsColors.HEAL if u.damage_type == &"none" else TsColors.ALLY)
	# 見出し：カード＋名前・役割
	var head := U.hbox(parent, 20)
	var gc := GameCard.new()
	gc.focus_mode = Control.FOCUS_NONE
	gc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gc.custom_minimum_size = Vector2(110, 146)
	head.add_child(gc)
	gc.bind(uid, &"normal")
	var names := U.vbox(head, 2)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(names, u.name_en, U.spaced(U.en(), 4), 18, accent.lightened(0.35))
	var jn := U.label(names, u.name, TsFonts.jp_display(), 34)
	jn.autowrap_mode = TextServer.AUTOWRAP_OFF
	var rrow := U.hbox(names, 10)
	# クラス（アイコン＋クラス名）
	var cls := str(card.get("class", ""))
	if cls != "":
		var ri := U.image(rrow, GameCard.class_icon_path(cls))
		ri.custom_minimum_size = Vector2(32, 32)
	var rl := U.label(rrow, U.t("class.%s" % cls) if cls != "" else str(card.get("role", "")), TsFonts.body_bold(), 22, TsColors.GOLD)
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 説明は RichTextLabel（Label の折り返しは最小幅が本文の幅になり、パネルを押し広げて枠が欠けるため）
	var desc := RichTextLabel.new()
	desc.text = str(card.get("description", ""))
	desc.fit_content = true
	desc.scroll_active = false
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.add_theme_font_override("normal_font", TsFonts.body())
	desc.add_theme_font_size_override("normal_font_size", 18)
	desc.add_theme_color_override("default_color", Color(TsColors.TEXT, 0.9))
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(desc)

	# 使い方リプレイ（開いたら自動で再生・繰り返し）
	if UnitDemo.has_demo(uid):
		var demo := UnitDemo.new()
		demo.unit_id = uid
		demo.custom_minimum_size = Vector2(0, DEMO_H)
		demo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(demo)

	# ステータスのタイル（3 列。列幅はパネルに合わせて伸縮し、はみ出さない）
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(grid)
	for t: Array in tiles(u):
		grid.add_child(_tile(t[0], t[1], t[2]))
	var footprint_tile := _stat_panel()
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 6)
	footprint_tile.add_child(fr)
	var footprint := Footprint.new()
	footprint.unit = u
	footprint.custom_minimum_size = Vector2(0, 52)
	footprint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fr.add_child(footprint)
	if u.count > 1:
		var cn := U.label(fr, U.t("s03.bodies", [u.count]), TsFonts.body_bold(), 22)
		cn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(footprint_tile)

	# 相性の良いユニット（ミニカード）
	var syn: Array = card.get("synergy", [])
	if not syn.is_empty():
		var srow := U.hbox(parent, 12)
		var sl := U.label(srow, U.t("s03.synergy"), TsFonts.body_bold(), 18, TsColors.GOLD)
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.custom_minimum_size = Vector2(110, 0)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		for sid: Variant in syn:
			if d.unit(StringName(str(sid))) == null:
				continue
			var mc := GameCard.new()
			mc.compact = true
			mc.focus_mode = Control.FOCUS_NONE
			mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mc.custom_minimum_size = Vector2(86, 114)
			mc.show_class = false
			srow.add_child(mc)
			mc.bind(StringName(str(sid)), &"normal")


## タワーの詳細：見出し（タワーの絵・種類・役割・説明）→ 使い方リプレイ（data/unit_demos.json の tower_<kind>）→ ステータスのタイル。
static func build_tower(parent: VBoxContainer, td: TowerDef, kind: String) -> void:
	if td == null:
		return
	var head := U.hbox(parent, 20)
	var img := U.image(head, ICON_DIR + "tower_%s.png" % kind)
	img.custom_minimum_size = Vector2(110, 110)
	img.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var names := U.vbox(head, 2)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(names, U.t("s02.tower.%s" % kind), TsFonts.jp_display(), 34)
	U.label(names, U.t("s02.tower_role.%s" % kind), TsFonts.body_bold(), 22, TsColors.GOLD)
	var desc := RichTextLabel.new()
	desc.text = U.t("s02.tower_desc.%s" % kind)
	desc.fit_content = true
	desc.scroll_active = false
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.add_theme_font_override("normal_font", TsFonts.body())
	desc.add_theme_font_size_override("normal_font_size", 18)
	desc.add_theme_color_override("default_color", Color(TsColors.TEXT, 0.9))
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(desc)
	var demo_id := StringName("tower_%s" % kind)
	if UnitDemo.has_demo(demo_id):
		var demo := UnitDemo.new()
		demo.unit_id = demo_id
		demo.custom_minimum_size = Vector2(0, DEMO_H)
		demo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(demo)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(grid)
	for t: Array in tower_tiles(td):
		grid.add_child(_tile(t[0], t[1], t[2]))


static func tower_tiles(td: TowerDef) -> Array:
	var area := U.t("s03.area_single")
	if td.splash_radius > 0:
		area = U.t("s03.area_splash", ["%.1f" % (float(td.splash_radius) / Fx.ONE)])
	elif td.target_count > 1:
		area = U.t("s03.area_multi", [td.target_count])
	return [
		["stat_hp", U.t("s03.stat.hp"), "%d" % td.hp],
		["stat_atk_magic" if td.damage_type == &"magic" else "stat_atk_phys", U.t("s03.stat.atk"), "%d %s" % [td.atk, U.t("dmg.%s" % td.damage_type)]],
		["stat_interval", U.t("s03.stat.interval"), U.t("s03.sec", ["%.1f" % (float(td.interval_ticks) / Fx.TPS)])],
		["stat_range", U.t("s03.stat.range"), "%.1f" % (float(td.range) / Fx.ONE)],
		["stat_target_ground", U.t("s03.stat.target"), U.t("s02.tower_target")],
		["stat_area", U.t("s03.stat.area"), area],
	]


## タイル：[アイコン名, 項目, 値]。ヒーラーは回復を先頭、スライムは 1 体あたりの値と出現数を別に。
static func tiles(u: UnitDef) -> Array:
	var out: Array = []
	var per := U.t("s03.per_body") if u.count > 1 else ""
	if u.target_mode == &"allies":
		out.append(["stat_heal", U.t("s03.stat.heal"), "%d" % u.heal])
	out.append(["stat_hp", U.t("s03.stat.hp") + per, "%d" % u.hp])
	if u.target_mode != &"allies":
		var times := (" ×%d%s" % [u.arrows, U.t("s03.arrows")]) if u.arrows > 1 else ""
		out.append(["stat_atk_magic" if u.damage_type == &"magic" else "stat_atk_phys", U.t("s03.stat.atk") + per,
			"%d %s%s" % [u.atk, U.t("dmg.%s" % u.damage_type), times]])
	out.append(["stat_interval", U.t("s03.stat.interval"), U.t("s03.sec", ["%.1f" % (float(u.interval_ticks) / Fx.TPS)])])
	var sp := float(u.speed) * Fx.TPS / Fx.ONE
	out.append(["stat_speed", U.t("s03.stat.speed"), ("%.1f" % sp) if absf(sp * 10.0 - roundf(sp * 10.0)) < 0.01 else ("%.2f" % sp)])
	out.append(["stat_range", U.t("s03.stat.range"), "%.1f" % (float(u.range) / Fx.ONE)])
	var tgt_icon := "stat_target_building" if u.target_mode == &"buildings" else ("stat_target_ally" if u.target_mode == &"allies" else "stat_target_ground")
	out.append([tgt_icon, U.t("s03.stat.target"), U.t("s03.target_short.%s" % u.target_mode)])
	out.append(["stat_area", U.t("s03.stat.area"), _area(u)])
	out.append(["stat_resist", U.t("s03.stat.resist"), U.t("s03.resist_val", [u.phys_resist, u.magic_resist])])
	return out


static func _area(u: UnitDef) -> String:
	if u.splash_radius > 0:
		return U.t("s03.area_splash", ["%.1f" % (float(u.splash_radius) / Fx.ONE)])
	if u.arrows > 1:
		return U.t("s03.area_multi", [u.arrows])
	return U.t("s03.area_single")


static func _stat_panel() -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.15, 0.85)
	# 枠は 2px（1px だとウィンドウを縮めたとき 1 画素を割り、スクロール位置によって線が消える）
	sb.border_color = Color(TsColors.GOLD, 0.22)
	sb.set_border_width_all(2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return pc


static func _tile(icon: String, k: String, v: String) -> Control:
	var pc := _stat_panel()
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	pc.add_child(r)
	var ip := ICON_DIR + icon + ".png"
	var ic := U.image(r, ip if ResourceLoader.exists(ip) else ICON_DIR + "role_area.png")
	ic.custom_minimum_size = Vector2(40, 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := U.vbox(r, -4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kl := U.label(col, k, TsFonts.body(), 18, Color(TsColors.TEXT, 0.65))
	kl.clip_text = true
	var vl := U.label(col, v, U.en(), 22)
	vl.add_theme_font_override("font", TsFonts.body_bold())
	vl.clip_text = true
	return pc


class Footprint extends Control:
	var unit: UnitDef

	func _draw() -> void:
		var dimensions := Vector2(unit.footprint_w, unit.footprint_h)
		var cell := floorf(minf(26.0, minf(size.x / dimensions.x, size.y / dimensions.y)))
		GameCard.draw_footprint(self, unit, (size + dimensions * cell) / 2.0, cell)


## キャラ情報のモーダル（S05 VS のデッキのカード・S02 のユニットから）。B・Esc・閉じる・外側クリックで閉じる。
static func open_modal(root: Control, uid: StringName, heading: String, heading_col: Color) -> Control:
	return open_modal_with(root, heading, heading_col, func(box: VBoxContainer) -> void: build(box, uid))


## タワーの情報のモーダル（S02 のタワーから）。
static func open_tower_modal(root: Control, td: TowerDef, kind: String, heading: String) -> Control:
	return open_modal_with(root, heading, TsColors.GOLD, func(box: VBoxContainer) -> void: build_tower(box, td, kind))


## モーダルの枠（見出し・閉じる・スクロール欄）。中身は fill(box) で作る。
static func open_modal_with(root: Control, heading: String, heading_col: Color, fill: Callable) -> Control:
	var prev := root.get_viewport().gui_get_focus_owner()
	var layer := U.ConfirmLayer.new()
	root.add_child(layer)
	U.fill(layer)
	var dim := U.rect(layer, Color(0.01, 0.02, 0.05, 0.72))
	U.fill(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := TsKit.frame_panel(44)
	layer.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -350
	panel.offset_right = 350
	panel.offset_top = -440
	panel.offset_bottom = 440
	var outer := U.vbox(panel, 10)
	var hrow := U.hbox(outer, 12)
	var hl := U.label(hrow, heading, TsFonts.body_bold(), 20, heading_col)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var close_btn := U.slab_row(hrow, &"dark", "", U.t("common.close"), 30, 20)
	close_btn.custom_minimum_size = Vector2(160, 56)
	U.nb(close_btn, close_btn, close_btn, close_btn, close_btn)
	var box := scroll_box(outer)
	fill.call(box)
	var close := func() -> void:
		layer.queue_free()
		if is_instance_valid(prev):
			prev.grab_focus()
	close_btn.pressed.connect(close)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close.call())
	layer.on_cancel = close
	close_btn.grab_focus()
	return layer
