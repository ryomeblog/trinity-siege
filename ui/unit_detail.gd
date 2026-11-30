class_name UnitDetail
extends RefCounted
## S03・S06 共通のユニット詳細欄（DESIGN_REVIEW_CR §3「ユニット詳細欄」）。
## 上から：カード（大）＋名前・コスト・役割 → 説明 → 対象・射程・範囲の図 → ステータスのタイル（アイコン＋項目＋値）→ 得意・苦手・相性。
## 値は UnitDef の整数を表示単位に戻す（距離 1/1000 タイル、時間 20 Tick/秒）。ヒーラーは回復を先頭、スライムは 1 体あたりと出現数を分ける。

const U = preload("res://scenes/s01_home/ui_build.gd")
const ICON_DIR := "res://assets/ui/icons/"
const PANEL_LEFT := -760.0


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


static func scroll_box(parent: Container) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box := U.vbox(scroll, 12)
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
	gc.show_role = false
	gc.custom_minimum_size = Vector2(132, 175)
	head.add_child(gc)
	gc.bind(uid, &"normal")
	var names := U.vbox(head, 2)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(names, u.name_en, U.spaced(U.en(), 4), 18, accent.lightened(0.35))
	var jn := U.label(names, u.name, TsFonts.jp_display(), 34)
	jn.autowrap_mode = TextServer.AUTOWRAP_OFF
	var rrow := U.hbox(names, 10)
	var ri := U.image(rrow, GameCard.role_icon_path(uid))
	ri.custom_minimum_size = Vector2(30, 30)
	var rl := U.label(rrow, str(card.get("role", "")), TsFonts.body_bold(), 22, TsColors.GOLD)
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var desc := U.label(names, str(card.get("description", "")), TsFonts.body(), 18, Color(TsColors.TEXT, 0.9))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 対象・射程・範囲（図＋文字）
	var trow := U.hbox(parent, 18)
	var dg := Diagram.new()
	dg.unit = u
	dg.custom_minimum_size = Vector2(250, 104)
	trow.add_child(dg)
	var tcol := U.vbox(trow, 4)
	tcol.alignment = BoxContainer.ALIGNMENT_CENTER
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kv(tcol, U.t("s03.stat.target"), U.t("s03.target.%s" % u.target_mode))
	_kv(tcol, U.t("s03.stat.range"), U.t("s03.tiles", ["%.1f" % (float(u.range) / Fx.ONE)]))
	_kv(tcol, U.t("s03.stat.area"), _area(u))

	# ステータスのタイル（3 列）
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for t: Array in tiles(u):
		grid.add_child(_tile(t[0], t[1], t[2]))
	var footprint := Footprint.new()
	footprint.unit = u
	var footprint_tile := _stat_panel()
	footprint_tile.add_child(footprint)
	grid.add_child(footprint_tile)

	# 得意・苦手・相性
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 10)
	parent.add_child(sw)
	_note(sw, U.t("s03.strong"), str(card.get("strong", "—")), TsColors.ALLY)
	_note(sw, U.t("s03.weak"), str(card.get("weak", "—")), TsColors.ENEMY_SOFT)
	var combo := U.hbox(parent, 10)
	var ct := U.label(combo, U.t("s03.combo"), TsFonts.body_bold(), 18, TsColors.GOLD)
	ct.custom_minimum_size = Vector2(70, 0)
	var cl := U.label(combo, str(card.get("combo", "—")), TsFonts.body(), 18)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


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
	out.append(["stat_count", U.t("s03.stat.count"), U.t("s03.bodies", [u.count])])
	out.append(["stat_resist", U.t("s03.stat.resist"), U.t("s03.resist_val", [u.phys_resist, u.magic_resist])])
	return out


static func _area(u: UnitDef) -> String:
	if u.splash_radius > 0:
		return U.t("s03.area_splash", ["%.1f" % (float(u.splash_radius) / Fx.ONE)])
	if u.arrows > 1:
		return U.t("s03.area_multi", [u.arrows])
	return U.t("s03.area_single")


static func _kv(parent: Node, k: String, v: String) -> void:
	var r := U.hbox(parent, 12)
	var kl := U.label(r, k, TsFonts.body(), 18, Color(TsColors.TEXT, 0.65))
	kl.custom_minimum_size = Vector2(80, 0)
	var vl := U.label(r, v, TsFonts.body_bold(), 18)
	vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func _stat_panel() -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.15, 0.85)
	sb.border_color = Color(TsColors.GOLD, 0.25)
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(196, 0)
	return pc


static func _tile(icon: String, k: String, v: String) -> Control:
	var pc := _stat_panel()
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	pc.add_child(r)
	var ic := U.image(r, ICON_DIR + icon + ".png")
	ic.custom_minimum_size = Vector2(40, 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := U.vbox(r, -4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(col, k, TsFonts.body(), 18, Color(TsColors.TEXT, 0.65))
	var vl := U.label(col, v, U.en(), 22)
	vl.add_theme_font_override("font", TsFonts.body_bold())
	vl.clip_text = true
	return pc


static func _note(parent: Node, title: String, body: String, edge: Color) -> void:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(edge.r, edge.g, edge.b, 0.1)
	sb.border_color = edge
	sb.border_width_left = 3
	sb.content_margin_left = 12
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pc)
	var v := U.vbox(pc, 0)
	U.label(v, title, TsFonts.body_bold(), 18, edge)
	var l := U.label(v, body, TsFonts.body(), 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


class Footprint extends Control:
	var unit: UnitDef

	func _draw() -> void:
		var dimensions := Vector2(unit.footprint_w, unit.footprint_h)
		var cell := floorf(minf(26.0, minf(size.x / dimensions.x, size.y / dimensions.y)))
		GameCard.draw_footprint(self, unit, (size + dimensions * cell) / 2.0, cell)


## 対象・射程・範囲の簡単な図（情報図。左にユニット、右へ射程の線、先に対象、範囲攻撃は円、複数対象は点）。
class Diagram extends Control:
	var unit: UnitDef

	func _draw() -> void:
		if unit == null:
			return
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.08, 0.15, 0.85))
		draw_rect(Rect2(0, 0, w, h), Color(TsColors.GOLD, 0.25), false, 1.0)
		# 縮尺：最大 7 タイル = 幅の 75%
		var px := (w * 0.75) / 7.0
		var y := h * 0.55
		var x0 := 28.0
		var col := TsColors.HEAL if unit.target_mode == &"allies" else TsColors.ALLY
		draw_line(Vector2(12, y), Vector2(w - 12, y), Color(1, 1, 1, 0.08), 18.0)
		var rng := maxf(float(unit.range) / Fx.ONE, 0.6) * px
		var tx := x0 + rng + 14.0
		# 射程
		draw_dashed_line(Vector2(x0, y - 22), Vector2(tx - 12, y - 22), Color(col, 0.8), 2.0, 6.0)
		draw_line(Vector2(tx - 12, y - 28), Vector2(tx - 12, y - 16), Color(col, 0.8), 2.0)
		# ユニット
		draw_circle(Vector2(x0, y), 11.0, col)
		var ic: Texture2D = load(GameCard.role_icon_path(unit.id))
		if ic:
			draw_texture_rect(ic, Rect2(x0 - 9, y - 9, 18, 18), false, TsColors.NAVY)
		# 対象
		var tcol := TsColors.HEAL if unit.target_mode == &"allies" else TsColors.ENEMY_SOFT
		if unit.splash_radius > 0:
			var sr := float(unit.splash_radius) / Fx.ONE * px
			draw_circle(Vector2(tx + 10, y), sr, Color(TsColors.MAGIC, 0.22))
			draw_arc(Vector2(tx + 10, y), sr, 0, TAU, 40, Color(TsColors.MAGIC, 0.8), 1.5, true)
			for k in 3:
				draw_circle(Vector2(tx + 10 + (k - 1) * sr * 0.55, y + (k % 2) * 8.0 - 4.0), 6.0, tcol)
		elif unit.arrows > 1:
			for k in 3:
				draw_circle(Vector2(tx + k * 16.0, y + (k - 1) * 14.0), 6.0, tcol)
		elif unit.target_mode == &"buildings":
			var tex: Texture2D = load(ICON_DIR + "stat_target_building.png")
			draw_texture_rect(tex, Rect2(tx - 6, y - 18, 36, 36), false)
		else:
			draw_circle(Vector2(tx, y), 8.0, tcol)
		if unit.count > 1:
			for k in mini(unit.count, 6):
				draw_circle(Vector2(x0 - 14 + (k % 3) * 7.0, y + 18 + (k / 3) * 7.0), 3.0, col)
