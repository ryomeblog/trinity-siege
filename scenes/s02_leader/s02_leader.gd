extends ScreenBase
## S02 リーダー選択（UI_SPEC S02 / wireframes #s02）。

const U = preload("res://scenes/s01_home/ui_build.gd")

var btn_back: SlabButton
var btn_decide: SlabButton
var leader_buttons: Array[SlabButton] = []
var selected: StringName = &"lumia"


func _build() -> void:
	AudioBus.play_bgm(&"bgm_deck")
	var d := U.data()
	selected = StringName(str(SaveData.d.get("leaderId", "lumia")))
	if d.leader(selected) == null or not d.leader(selected).enabled:
		selected = &"lumia"

	U.bg(self)
	var mc := MagicCircle.new()
	mc.tint = Color(1, 1, 1, 0.45)
	add_child(mc)
	U.pos_tl(mc, 540, 120, 860, 860)

	# 背景の大きな名前（下端）
	var big := U.label(self, String(selected).to_upper(), U.spaced(U.serif(), 14), 140, Color(TsColors.GOLD, 0.10))
	U.pos_bl(big, 560, 24, 900, 180)

	# 立ち絵（下端アンカー）
	var art_path := U.leader_asset(selected, "keyart")
	var aw := U.aspect_w(art_path, 970)
	var halo := U.radial(self, Color(1.0, 0.88, 0.55, 0.26))
	U.pos_bl(halo, 730 + aw / 2.0 - 420, 80, 840, 880)
	var art := U.image(self, art_path)
	U.pos_bl(art, 730, 0, aw, 970)
	U.fade_bottom(art, 0.75)

	btn_back = U.header(self, "SELECT LEADER", U.t("s02.title_jp"))
	btn_back.pressed.connect(_cancel)

	# リーダー一覧（有効なリーダー＋COMING SOON）
	var list := U.vbox(self, 14)
	U.pos_tl(list, 72, 230, 430, 600)
	for lid: StringName in d.leader_order:
		var ld := d.leader(lid)
		var b: SlabButton
		if ld.enabled:
			b = U.slab(list, &"gold" if lid == selected else &"dark")
			b.custom_minimum_size = Vector2(430, 112)
			var row := U.hbox(b, 18)
			U.fill(row)
			row.offset_left = 40
			var face := U.image(row, U.leader_asset(lid, "face"))
			face.custom_minimum_size = Vector2(78, 78)
			face.material = _circle_mat()
			var col := U.vbox(row, -4)
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			var fgc := U.fg(b.variant)
			U.label(col, String(lid).to_upper(), U.serif(), 26, fgc)
			U.label(col, U.t("s02.leader_line", [ld.name, U.t("s02.%s.title" % lid)]), TsFonts.body_bold(), 18, fgc)
			b.pressed.connect(_select.bind(lid))
		else:
			b = U.slab(list, &"dark")
			b.custom_minimum_size = Vector2(430, 84)
			var row2 := U.hbox(b, 18)
			U.fill(row2)
			row2.offset_left = 40
			var sil := U.image(row2, "res://assets/leaders/%s/silhouette.png" % lid)
			sil.custom_minimum_size = Vector2(56, 70)
			var col2 := U.vbox(row2, -2)
			col2.alignment = BoxContainer.ALIGNMENT_CENTER
			U.label(col2, String(lid).to_upper().replace("_", " "), U.serif(500), 18, Color(TsColors.TEXT, 0.5))
			U.label(col2, "COMING SOON", U.spaced(TsFonts.body(), 3), 18, Color(TsColors.TEXT, 0.5))
			b.pressed.connect(func() -> void: AudioBus.play_se(&"ui_denied"))
		leader_buttons.append(b)

	# 右パネル
	var panel := TsPanel.new()
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -72 - 540
	panel.offset_right = -72
	panel.offset_top = 160
	panel.offset_bottom = -180
	var pv := U.vbox(panel, 22)
	_fill_panel(pv, selected)

	btn_decide = U.slab_row(self, &"gold", "DECIDE", U.t("s02.decide_jp"), 48, 20)
	U.pos_br(btn_decide, 72, 60, 540, 100)
	btn_decide.pressed.connect(_decide)

	# フォーカス：一覧（上下）→ 右で DECIDE
	U.chain_v(leader_buttons)
	for b2 in leader_buttons:
		U.nb(b2, null, null, btn_decide, null)
	U.nb(leader_buttons[0], null, btn_back, null, null)
	U.nb(btn_back, null, null, btn_decide, leader_buttons[0])
	U.nb(btn_decide, leader_buttons[0], btn_back, null, null)
	initial_focus = leader_buttons[0]

	U.hint_bar(self, [["a", U.t("hint.accept")], ["b", U.t("hint.back")]])


func _fill_panel(pv: VBoxContainer, lid: StringName) -> void:
	var d := U.data()
	var ld := d.leader(lid)
	var top := U.vbox(pv, 6)
	U.label(top, U.t("s02.%s.title" % lid), U.spaced(TsFonts.body(), 6), 18, TsColors.ALLY)
	U.label(top, ld.name, TsFonts.jp_display(), 48)
	var desc := U.label(top, str(d.cards.get(lid, {}).get("description", "")), TsFonts.body(), 18, Color(TsColors.TEXT, 0.85))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(440, 0)

	var tw := U.vbox(pv, 10)
	U.lbl(tw, "TOWERS", 18)
	var grid := U.hbox(tw, 10)
	var kinds := [[ld.side_tower_id, "side", TsColors.GOLD], [ld.center_tower_id, "center", TsColors.ALLY], [ld.main_tower_id, "main", TsColors.MAGIC]]
	for k: Array in kinds:
		var td := d.tower(k[0])
		var box := TowerBox.new()
		box.accent = k[2]
		box.custom_minimum_size = Vector2(140, 200)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(box)
		var bv := U.vbox(box, 0)
		U.fill(bv)
		bv.offset_top = 10
		var img := U.image(bv, "res://assets/towers/%s_intact.png" % k[1])
		img.custom_minimum_size = Vector2(0, 90)
		for line: Array in [[U.t("s02.tower.%s" % k[1]), TsFonts.body(), Color(TsColors.TEXT, 0.7)],
				[U.t("s02.tower_type.%s" % k[1]), TsFonts.body_bold(), TsColors.TEXT],
				[_tower_spec(td, String(k[1])), U.en(500), Color(TsColors.TEXT, 0.7)]]:
			var l := U.label(bv, line[0], line[1], 18, line[2])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var uv := U.vbox(pv, 10)
	var uh := U.hbox(uv, 14)
	U.lbl(uh, "UNITS", 18)
	U.label(uh, U.t("s02.units_count", [ld.allowed_unit_ids.size()]), U.en(500), 18, Color(TsColors.TEXT, 0.7))
	var ug := GridContainer.new()
	ug.columns = 3
	ug.add_theme_constant_override("h_separation", 10)
	ug.add_theme_constant_override("v_separation", 10)
	uv.add_child(ug)
	for uid: StringName in ld.allowed_unit_ids:
		var cell := U.hbox(ug, 8)
		cell.custom_minimum_size = Vector2(140, 0)
		var f := U.image(cell, U.face_path(uid))
		f.custom_minimum_size = Vector2(60, 60)
		f.material = _circle_mat()
		U.label(cell, str(d.cards.get(uid, {}).get("short", uid)), TsFonts.body(), 18).vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _tower_spec(td: TowerDef, kind: String) -> String:
	if td == null:
		return "—"
	var sec := "%.1fs" % (float(td.interval_ticks) / Fx.TPS)
	if kind == "main":
		return U.t("s02.tower_all_lanes", [sec])
	return "%s %s" % [U.t("dmg.%s" % td.damage_type), sec]


static func _circle_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = U.shader("shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float d = distance(UV, vec2(0.5));
	c.a *= 1.0 - smoothstep(0.47, 0.5, d);
	COLOR = c;
}")
	return m


func _select(lid: StringName) -> void:
	selected = lid
	_decide()


func _decide() -> void:
	AudioBus.play_se(&"ui_confirm")
	SaveData.d["leaderId"] = String(selected)
	SaveData.save()
	App.goto(&"s03")


func _primary() -> void:
	_decide()


## タワー枠（上辺に色線、薄い背景）。
class TowerBox extends Control:
	var accent := TsColors.GOLD

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(accent.r, accent.g, accent.b, 0.09))
		draw_rect(Rect2(0, 0, size.x, 2), accent)
