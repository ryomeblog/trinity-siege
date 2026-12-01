extends ScreenBase
## S02 リーダー選択（UI_SPEC S02 / wireframes #s02）。

const U = preload("res://scenes/s01_home/ui_build.gd")

var btn_back: SlabButton
var btn_decide: SlabButton
var leader_buttons: Array[SlabButton] = []
var selected: StringName = &"lumia"
var _return_to: StringName = &""   # 決定後にデッキ編成を経て戻る画面（S11・S05 から）。空ならホーム
var _train_side: int = -1   # トレーニング（S13）から：その陣営のリーダーを選ぶ（自分のリーダー設定は変えない）


func _build() -> void:
	AudioBus.play_bgm(&"bgm_deck")
	var d := U.data()
	selected = StringName(str(SaveData.d.get("leaderId", "lumia")))
	_train_side = int(App.params.get("training_side", -1))
	_return_to = StringName(str(App.params.get("return_to", "")))
	if _train_side >= 0:
		selected = StringName(str(MatchFlow.training_state()["leaders"][_train_side]))
	if d.leader(selected) == null or not d.leader(selected).enabled:
		selected = &"lumia"

	# 背景は codex の画像（assets/ui/bg/bg_leader.jpg）
	var bg := U.image(self, "res://assets/ui/bg/bg_leader.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)

	# 立ち絵（下端アンカー）
	var art_path := U.leader_asset(selected, "keyart")
	var aw := U.aspect_w(art_path, 970)
	var art := U.image(self, art_path)
	U.pos_bl(art, 730, 0, aw, 970)
	U.fade_bottom(art, 0.75)

	btn_back = U.header(self, "SELECT LEADER", U.t("s13.edit_leader_%d" % _train_side) if _train_side >= 0 else U.t("s02.title_jp"))
	btn_back.pressed.connect(_cancel)

	# リーダー一覧：選べるリーダー（大きく）＋未解放のリーダーは 1 つの小さな枠にまとめる
	var list := U.vbox(self, 18)
	U.pos_tl(list, 72, 230, 440, 600)
	var locked: Array[StringName] = []
	for lid: StringName in d.leader_order:
		var ld := d.leader(lid)
		if not ld.enabled:
			locked.append(lid)
			continue
		var b := U.slab(list, &"gold" if lid == selected else &"dark")
		b.custom_minimum_size = Vector2(440, 128)
		var row := U.hbox(b, 18)
		U.fill(row)
		row.offset_left = 40
		var face := U.image(row, U.leader_asset(lid, "face"))
		face.custom_minimum_size = Vector2(92, 92)
		face.material = _circle_mat()
		var col := U.vbox(row, -4)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var fgc := U.fg(b.variant)
		U.label(col, ld.name, TsFonts.jp_display(), 34, fgc)
		U.label(col, U.t("s02.%s.title" % lid), TsFonts.body_bold(), 20, fgc)
		b.pressed.connect(_select.bind(lid))
		leader_buttons.append(b)
	if not locked.is_empty():
		var lp := TsKit.frame_panel(42, 0.85)
		list.add_child(lp)
		var lv := U.vbox(lp, 8)
		var lh := U.hbox(lv, 10)
		var lock := U.image(lh, "res://assets/ui/icons/tower_lock.png")
		lock.custom_minimum_size = Vector2(26, 26)
		U.label(lh, U.t("s02.coming_soon", [locked.size()]), TsFonts.body_bold(), 18, Color(TsColors.TEXT, 0.7))
		var sr := U.hbox(lv, 12)
		for lid in locked:
			var sil := U.image(sr, "res://assets/leaders/%s/silhouette.png" % lid)
			sil.custom_minimum_size = Vector2(64, 80)
			sil.modulate = Color(1, 1, 1, 0.55)
			sil.tooltip_text = d.leader(lid).name

	# 右パネル
	var panel := TsKit.frame_panel(44)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -72 - 540
	panel.offset_right = -72
	panel.offset_top = 160
	panel.offset_bottom = -180
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 20)
	panel.add_child(pv)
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
	var kinds := [[ld.side_tower_id, "side"], [ld.center_tower_id, "center"], [ld.main_tower_id, "main"]]
	for k: Array in kinds:
		var td := d.tower(k[0])
		var box := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.08, 0.15, 0.85)
		sb.border_color = Color(TsColors.GOLD, 0.3)
		sb.set_border_width_all(1)
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		box.add_theme_stylebox_override("panel", sb)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 押すとタワーの使い方リプレイと性能（ユニットの詳細と同じ形のモーダル）
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box.gui_input.connect(_on_tower_input.bind(td, String(k[1])))
		grid.add_child(box)
		var bv := U.vbox(box, 2)
		# 役割は黒い（象牙の）シルエットで読ませる
		var img := U.image(bv, "res://assets/ui/icons/tower_%s.png" % k[1])
		img.custom_minimum_size = Vector2(0, 76)
		for line: Array in [[U.t("s02.tower.%s" % k[1]), TsFonts.body(), Color(TsColors.TEXT, 0.7), 18],
				[U.t("s02.tower_role.%s" % k[1]), TsFonts.body_bold(), TsColors.GOLD, 22],
				[_tower_spec(td, String(k[1])), TsFonts.body(), Color(TsColors.TEXT, 0.75), 18]]:
			var l := U.label(bv, line[0], line[1], line[3], line[2])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# UNITS：パネルの残りの高さで縦にスクロールする（ユニットが増えても枠からはみ出さない）
	var uv := U.vbox(pv, 10)
	uv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	U.lbl(uv, "UNITS", 18)
	var us := ScrollContainer.new()
	us.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	us.size_flags_vertical = Control.SIZE_EXPAND_FILL
	uv.add_child(us)
	var um := MarginContainer.new()
	um.add_theme_constant_override("margin_right", UnitDetail.SCROLL_GAP)
	um.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	us.add_child(um)
	var ug := GridContainer.new()
	ug.columns = 2
	ug.add_theme_constant_override("h_separation", 10)
	ug.add_theme_constant_override("v_separation", 10)
	ug.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	um.add_child(ug)
	for uid: StringName in ld.allowed_unit_ids:
		# 押すとユニットの詳細（モーダル）
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "pressed", "focus", "disabled"]:
			hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var hv := StyleBoxFlat.new()
		hv.bg_color = Color(TsColors.GOLD, 0.12)
		hit.add_theme_stylebox_override("hover", hv)
		hit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hit.pressed.connect(_open_unit.bind(uid))
		ug.add_child(hit)
		var cell := U.hbox(hit, 8)
		U.fill(cell)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := U.image(cell, U.face_path(uid))
		f.custom_minimum_size = Vector2(52, 52)
		f.material = _circle_mat()
		# 正式名。幅に収まらなければ略称の手前で 2 行に分ける（GameCard と同じ規則）
		var nm := d.unit(uid).name if d.unit(uid) else str(uid)
		var lines := GameCard.name_lines(nm, str(d.cards.get(uid, {}).get("short", "")), TsFonts.body(), 18, 150.0, 18)
		var nl := U.label(cell, "\n".join(lines), TsFonts.body(), 18)
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hit.custom_minimum_size = Vector2(0, maxf(56.0, cell.get_combined_minimum_size().y))


func _on_tower_input(ev: InputEvent, td: TowerDef, kind: String) -> void:
	if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		AudioBus.play_se(&"ui_card_select")
		UnitDetail.open_tower_modal(self, td, kind, U.t("s02.tower_heading"))


func _open_unit(uid: StringName) -> void:
	AudioBus.play_se(&"ui_card_select")
	UnitDetail.open_modal(self, uid, U.t("s02.unit_heading"), TsColors.ALLY)


func _tower_spec(td: TowerDef, kind: String) -> String:
	if td == null:
		return "—"
	var sec := "%.1fs" % (float(td.interval_ticks) / Fx.TPS)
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
	if _train_side >= 0:
		var st := MatchFlow.training_state()
		st["leaders"][_train_side] = String(selected)
		var ld := U.data().leader(selected)
		st["decks"][_train_side] = (st["decks"][_train_side] as Array).filter(func(u: Variant) -> bool: return ld != null and ld.allowed_unit_ids.has(StringName(str(u))))
		App.back()
		return
	SaveData.d["leaderId"] = String(selected)
	SaveData.save()
	App.goto(&"s03", {"return_to": String(_return_to)} if _return_to != &"" else {})


func _primary() -> void:
	_decide()
