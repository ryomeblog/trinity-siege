extends Control
## S06 配置（UI_SPEC S06、wireframes #s06、IMPLEMENTATION_PLAN §7・§7.2）。
## 手札を選ぶ → 自陣の枠（3 レーン×前中後）をクリックで配置。右クリックで外す。同じ枠に複数置ける。
## パッド：LB/RB＝手札、十字＝3×3 の枠、A＝置く、X＝枠の最後を外す、Y＝全て外す、Start＝BATTLE。

var flow: MatchFlow
var controller: MatchController
var data: GameData
var placements: Array = []        # Array[Placement]（置いた順）
var selected: int = -1            # 手札の番号 0..4
var cursor: Vector2i = Vector2i(1, 0)
var cursor_visible: bool = false
var hover: Vector2i = Vector2i(-1, -1)

var _bv: BattleViewport
var _slots: SlotOverlay
var _hand: HBoxContainer
var _cards: Array[CardView] = []
var _deployed: VBoxContainer
var _cost_num: Label
var _cost_of: Label
var _gems: Control
var _cost_box: Control
var _battle: SlabButton
var _clear: SlabButton
var _dialog: TsConfirmDialog
var _guide: GuideOverlay
var _reject: Dictionary = {}      # slot key -> 残り秒（赤く点滅）
var _busy: bool = false
var initial_focus: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var app := get_node("/root/App")
	if not app.match_state.has("flow"):
		MatchFlow.start_normal()
	flow = app.match_state["flow"]
	controller = flow.controller
	data = flow.data
	_restore_draft()
	_build()
	initial_focus = _slots
	_slots.grab_focus()
	_select_first_affordable()
	_refresh()
	get_node("/root/AudioBus").play_bgm(&"bgm_place")
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_slots.queue_redraw()
	if GuideOverlay.should_show(&"s06", flow.mode, flow.is_first_guide, controller.current_round(), app.match_state):
		_start_guide()


# ---------------------------------------------------------------- build

func _build() -> void:
	var bg := TsBackground.new()
	bg.glow_center = Vector2(0.5, 0.6)
	bg.glow_color = Color(0.91, 0.78, 0.48, 0.12)
	bg.glow2_color = Color(0, 0, 0, 0)
	bg.top_color = Color("#0A1120")
	bg.bottom_color = Color("#04070D")
	bg.shafts = false
	add_child(bg)
	var bd := BattleViewport.make_backdrop(0.4)
	bd.anchor_left = 0.5
	bd.anchor_right = 0.5
	bd.offset_left = -540
	bd.offset_right = 540
	bd.offset_top = 0
	bd.offset_bottom = 300
	bd.modulate.a = 0.8
	add_child(bd)
	_bv = BattleViewport.new()
	_bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bv)
	_bv.view.show_field([controller.leader_id, controller.lineup.leader_id])
	_bv.view.show_tower_bars(false)
	_slots = SlotOverlay.new()
	_slots.screen = self
	_slots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_slots)
	_build_left()
	_build_right()
	_battle = SlabButton.new()
	_battle.variant = &"gold"
	_battle.title_en = BattleView.txt("s06.battle")
	_battle.title_jp = BattleView.txt("s06.battle_sub")
	_battle.en_size = 72
	_battle.jp_size = 18
	_anchor(_battle, 1, 1, Rect2(-460, -240, 420, 200))
	add_child(_battle)
	_battle.focus_mode = Control.FOCUS_NONE
	_battle.pressed.connect(_on_battle)
	_build_hand()
	var hints := HintBar.new()
	add_child(hints)
	hints.offset_bottom = -248
	hints.set_hints([["lb", BattleView.txt("s06.hint_hand")], ["dpad", ""], ["a", BattleView.txt("s06.hint_place")],
		["x", BattleView.txt("s06.hint_remove")], ["y", BattleView.txt("s06.hint_clear")], ["start", BattleView.txt("s06.hint_battle")]])


## anchor：0=左/上、1=右/下。r は基準の (offset_left, offset_top, w, h)。
func _anchor(c: Control, ax: int, ay: int, r: Rect2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


func _build_left() -> void:
	var panel := TsPanel.new()
	panel.anchor_top = 0
	panel.anchor_bottom = 1
	panel.offset_left = 40
	panel.offset_right = 460
	panel.offset_top = 40
	panel.offset_bottom = -40
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.add_theme_stylebox_override("panel", _margins(34))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	panel.add_child(box)
	# ROUND
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 0)
	rbox.add_child(TsKit.lbl(BattleView.txt("s06.round")))
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 6)
	var rn := TsKit.en(str(controller.current_round()), 120, TsColors.LIGHT)
	rrow.add_child(rn)
	var of5 := TsKit.en(BattleView.txt("s06.of5"), 44, Color(TsColors.TEXT, 0.5))
	of5.size_flags_vertical = Control.SIZE_SHRINK_END
	of5.custom_minimum_size.y = 0
	rrow.add_child(of5)
	rbox.add_child(rrow)
	box.add_child(rbox)
	# スコア
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 18)
	srow.add_child(_score_col(controller.wins[0], BattleView.txt("s06.you"), TsColors.ALLY))
	var dash := TsKit.en("—", 36, Color(TsColors.TEXT, 0.4))
	srow.add_child(dash)
	srow.add_child(_score_col(controller.wins[1], BattleView.txt("s06.rival"), TsColors.ENEMY_SOFT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(sp)
	var rule := TsKit.label(BattleView.txt("s06.rule_normal" if flow.mode == &"normal" else "s06.rule_challenge"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
	srow.add_child(rule)
	box.add_child(srow)
	# COST
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 12)
	var crow := HBoxContainer.new()
	var cl := TsKit.lbl(BattleView.txt("s06.cost"))
	cl.size_flags_vertical = Control.SIZE_SHRINK_END
	crow.add_child(cl)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(sp2)
	_cost_num = TsKit.en("0", 54, TsColors.TEXT)
	crow.add_child(_cost_num)
	_cost_of = TsKit.en(" / 0", 26, Color(TsColors.TEXT, 0.55))
	_cost_of.size_flags_vertical = Control.SIZE_SHRINK_END
	crow.add_child(_cost_of)
	cbox.add_child(crow)
	_gems = Control.new()
	_gems.custom_minimum_size = Vector2(352, 34)
	_gems.draw.connect(_draw_gems)
	cbox.add_child(_gems)
	cbox.add_child(TsKit.label(BattleView.txt("s06.cost_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.65)))
	box.add_child(cbox)
	_cost_box = cbox
	# LAST ROUND
	box.add_child(_build_last_round())


func _margins(m: float) -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = m
	s.content_margin_right = m
	s.content_margin_top = m
	s.content_margin_bottom = m
	return s


func _score_col(v: int, name: String, c: Color) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", -4)
	var n := TsKit.en(str(v), 56, c)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(n)
	var l := TsKit.label(name, TsKit.spaced(TsFonts.body(), 4), 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	return b


func _build_last_round() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var line := ColorRect.new()
	line.color = Color(TsColors.GOLD, 0.25)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	var r := controller.current_round() - 1
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(TsKit.label(BattleView.txt("s06.last_round"), TsKit.spaced(TsFonts.en(), 4), 20, TsColors.ENEMY_SOFT))
	if r >= 1:
		var sub := TsKit.label(BattleView.txt("s06.last_round_sub", [r]), TsFonts.en_regular(), 18, Color(TsColors.TEXT, 0.75))
		sub.size_flags_vertical = Control.SIZE_SHRINK_END
		head.add_child(sub)
	box.add_child(head)
	if r < 1:
		var l := TsKit.label(BattleView.txt("s06.first_round"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(340, 0)
		box.add_child(l)
		return box
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 8)
	var opp: Array = controller.opponent_placements(r)
	for lane in 3:
		var cell := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(TsColors.ENEMY, 0.12)
		sb.content_margin_left = 10
		sb.content_margin_right = 8
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		cell.add_theme_stylebox_override("panel", sb)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2(110, 0)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.add_child(TsKit.label(BattleView.txt("lane.%d" % lane), TsFonts.body(), 18, Color(TsColors.TEXT, 0.6)))
		var names := _lane_summary(opp, lane)
		var nl := TsKit.label(names, TsFonts.body_bold(), 18)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(nl)
		cell.add_child(v)
		grid.add_child(cell)
	box.add_child(grid)
	var link := Button.new()
	link.flat = true
	link.text = BattleView.txt("s06.replay_link", [r])
	link.icon = load("res://assets/ui/icons/replay.svg")
	link.expand_icon = false
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.add_theme_font_size_override("font_size", 18)
	link.add_theme_color_override("font_color", TsColors.GOLD)
	link.add_theme_color_override("font_hover_color", TsColors.LIGHT)
	link.add_theme_color_override("icon_normal_color", TsColors.GOLD)
	link.add_theme_color_override("icon_hover_color", TsColors.LIGHT)
	link.add_theme_constant_override("icon_max_width", 22)
	link.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	link.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	link.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	link.focus_mode = Control.FOCUS_NONE
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.pressed.connect(func() -> void:
		_save_draft()
		get_node("/root/App").goto(&"s12", {"current_match": true, "round": r}))
	box.add_child(link)
	return box


## レーンの要約：「ナイト」「スライム×10」「なし」。
func _lane_summary(opp: Array, lane: int) -> String:
	var counts := {}
	var order: Array = []
	for p: Placement in opp:
		if p.lane != lane:
			continue
		if not counts.has(p.unit_id):
			order.append(p.unit_id)
		var u := data.unit(p.unit_id)
		counts[p.unit_id] = int(counts.get(p.unit_id, 0)) + (u.count if u else 1)
	if order.is_empty():
		return BattleView.txt("s06.none")
	var parts: Array = []
	for id in order:
		var c: int = counts[id]
		parts.append(_short(id) + ("×%d" % c if c > 1 else ""))
	return "\n".join(parts)


func _short(id: StringName) -> String:
	var c: Dictionary = data.cards.get(id, {})
	return str(c.get("short", data.unit(id).name if data.unit(id) else String(id)))


func _build_right() -> void:
	var panel := TsPanel.new()
	_anchor(panel, 1, 0, Rect2(-460, 40, 420, 740))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.add_theme_stylebox_override("panel", _margins(34))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(TsKit.lbl(BattleView.txt("s06.deployed")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_deployed = VBoxContainer.new()
	_deployed.add_theme_constant_override("separation", 10)
	_deployed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_deployed)
	var help := TsKit.label(BattleView.txt("s06.help"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.75))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(350, 0)
	box.add_child(help)
	_clear = SlabButton.new()
	_clear.variant = &"dark"
	_clear.title_jp = BattleView.txt("s06.clear_all")
	_clear.jp_size = 20
	_clear.custom_minimum_size = Vector2(0, 64)
	box.add_child(_clear)
	_clear.focus_mode = Control.FOCUS_NONE
	_clear.pressed.connect(_clear_all)


func _build_hand() -> void:
	_hand = HBoxContainer.new()
	_hand.add_theme_constant_override("separation", 12)
	_hand.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(_hand, 0, 1, Rect2(0, -188, 920, 170))
	_hand.anchor_left = 0.5
	_hand.anchor_right = 0.5
	_hand.offset_left = -460
	_hand.offset_right = 460
	add_child(_hand)
	var i := 0
	for id: StringName in controller.deck:
		var c := CardView.new()
		c.compact = true
		c.custom_minimum_size = Vector2(174, 140)
		c.size_flags_vertical = Control.SIZE_SHRINK_END
		c.clip_contents = true
		var num := TsKit.label(str(i + 1), TsFonts.en(), 18)
		num.position = Vector2(8, 4)
		var nb := ColorRect.new()
		nb.color = Color(0.02, 0.03, 0.06, 0.7)
		nb.position = Vector2(6, 6)
		nb.size = Vector2(24, 26)
		nb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(nb)
		num.position = Vector2(12, 5)
		c.add_child(num)
		c.pressed.connect(_select.bind(i))
		_hand.add_child(c)
		c.bind(id, &"normal")
		c.focus_mode = Control.FOCUS_NONE
		_cards.append(c)
		i += 1


func _draw_gems() -> void:
	var budget := controller.budget()
	var used := data.placement_cost(placements)
	var per_row := 11
	var gw := 26.0
	var gh := 34.0
	var gap := 6.0
	var rows := int(ceil(budget / float(per_row)))
	_gems.custom_minimum_size.y = rows * (gh + gap)
	for i in budget:
		var x := (i % per_row) * (gw + gap)
		var y := (i / per_row) * (gh + gap)
		var pts := PackedVector2Array([Vector2(x + gw / 2, y), Vector2(x + gw, y + gh * 0.3), Vector2(x + gw, y + gh * 0.7),
			Vector2(x + gw / 2, y + gh), Vector2(x, y + gh * 0.7), Vector2(x, y + gh * 0.3)])
		if i < used:
			_gems.draw_polygon(pts, PackedColorArray([Color(TsColors.TEXT, 0.12)]))
		else:
			_gems.draw_polygon(pts, PackedColorArray([TsColors.LIGHT, TsColors.GOLD, TsColors.GOLD, TsColors.GOLD_DARK, TsColors.GOLD, TsColors.LIGHT]))


# ---------------------------------------------------------------- state

func remaining() -> int:
	return controller.budget() - data.placement_cost(placements)


func _select_first_affordable() -> void:
	if selected >= 0 and selected < controller.deck.size() and _affordable(selected):
		return
	selected = -1
	for i in controller.deck.size():
		if _affordable(i):
			selected = i
			return


func _affordable(i: int) -> bool:
	var u := data.unit(controller.deck[i])
	return u != null and u.cost <= remaining()


func _select(i: int) -> void:
	if i < 0 or i >= controller.deck.size():
		return
	if not _affordable(i):
		get_node("/root/AudioBus").play_se(&"ui_denied")
		return
	selected = i
	get_node("/root/AudioBus").play_se(&"ui_card_select")
	_refresh()


func _cycle(dir: int) -> void:
	var n := controller.deck.size()
	var i := selected
	for k in n:
		i = (i + dir + n) % n
		if _affordable(i):
			_select(i)
			return


func slot_units(lane: int, row: int) -> Array:
	var out: Array = []
	for p: Placement in placements:
		if p.lane == lane and p.row == row:
			out.append(p)
	return out


func try_place(lane: int, row: int) -> bool:
	if selected < 0:
		_reject_slot(lane, row)
		get_node("/root/Toast").show_message(BattleView.txt("s06.select_card"))
		return false
	var cand: Array = placements.duplicate()
	cand.append(Placement.make(controller.deck[selected], lane, row))
	if not controller.validate_placements(cand).is_empty():
		_reject_slot(lane, row)
		return false
	placements = cand
	get_node("/root/AudioBus").play_se(&"ui_place")
	if not _affordable(selected):
		_select_first_affordable()
	_changed()
	return true


func remove_last(lane: int, row: int) -> void:
	for i in range(placements.size() - 1, -1, -1):
		var p: Placement = placements[i]
		if p.lane == lane and p.row == row:
			placements.remove_at(i)
			get_node("/root/AudioBus").play_se(&"ui_remove")
			_changed()
			return


func _remove_index(i: int) -> void:
	if i >= 0 and i < placements.size():
		placements.remove_at(i)
		get_node("/root/AudioBus").play_se(&"ui_remove")
		_changed()


func _clear_all() -> void:
	if placements.is_empty():
		return
	placements.clear()
	get_node("/root/AudioBus").play_se(&"ui_remove")
	_changed()


func _reject_slot(lane: int, row: int) -> void:
	_reject[lane * 3 + row] = 0.6
	get_node("/root/AudioBus").play_se(&"ui_denied")


func _changed() -> void:
	_select_first_affordable()
	_save_draft()
	_refresh()


func _save_draft() -> void:
	get_node("/root/App").match_state["s06_draft"] = {"round": controller.current_round(), "placements": Placement.list_to(placements)}


func _restore_draft() -> void:
	var d: Dictionary = get_node("/root/App").match_state.get("s06_draft", {})
	if int(d.get("round", 0)) == controller.current_round():
		placements = Placement.list_from(d.get("placements", []))


func _refresh() -> void:
	var rem := remaining()
	_cost_num.text = str(rem)
	_cost_of.text = " / %d" % controller.budget()
	_gems.queue_redraw()
	for i in _cards.size():
		var c := _cards[i]
		var ok := _affordable(i)
		c.disabled = not ok
		c.bind(controller.deck[i], &"on" if i == selected else (&"normal" if ok else &"off"))
		c.custom_minimum_size = Vector2(174, 170 if i == selected else 140)
		c.modulate = Color(1, 1, 1) if ok else Color(0.55, 0.55, 0.6)
	_rebuild_deployed()
	_bv.view.show_preview(placements)
	_slots.queue_redraw()


func _rebuild_deployed() -> void:
	for c in _deployed.get_children():
		c.queue_free()
	if placements.is_empty():
		_deployed.add_child(TsKit.label(BattleView.txt("s06.deployed_empty"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.5)))
		return
	for i in placements.size():
		var p: Placement = placements[i]
		var u := data.unit(p.unit_id)
		var item := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(TsColors.GOLD, 0.1)
		sb.content_margin_left = 14
		sb.content_margin_right = 10
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		item.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		item.add_child(row)
		row.add_child(TsKit.face(p.unit_id, 52))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(TsKit.label(BattleView.txt("s06.slot_pos", [BattleView.txt("lane.%d" % p.lane), BattleView.txt("row.%d" % p.row)]), TsFonts.body(), 18, Color(TsColors.TEXT, 0.65)))
		var nm := TsKit.label(u.name if u else String(p.unit_id), TsFonts.body_bold(), 18)
		nm.clip_text = true
		v.add_child(nm)
		row.add_child(v)
		var cost := TsKit.en(str(u.cost if u else 0), 24, TsColors.GOLD)
		cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cost)
		var x := TextureButton.new()
		x.texture_normal = load("res://assets/ui/icons/close.svg")
		x.ignore_texture_size = true
		x.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		x.custom_minimum_size = Vector2(30, 30)
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		x.modulate = Color(1, 1, 1, 0.7)
		x.focus_mode = Control.FOCUS_NONE
		x.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		x.pressed.connect(_remove_index.bind(i))
		row.add_child(x)
		_deployed.add_child(item)


# ---------------------------------------------------------------- battle

func _on_battle() -> void:
	if _busy or _dialog != null or (_guide != null and is_instance_valid(_guide)):
		return
	if placements.is_empty():
		_dialog = TsConfirmDialog.new()
		add_child(_dialog)
		_dialog.open(BattleView.txt("s06.confirm_empty"))
		var yes: bool = await _dialog.decided
		_dialog = null
		_slots.grab_focus()
		if not yes:
			return
	if not controller.validate_placements(placements).is_empty():
		get_node("/root/AudioBus").play_se(&"ui_denied")
		return
	_busy = true
	get_node("/root/AudioBus").play_se(&"ui_confirm")
	var app := get_node("/root/App")
	app.match_state["pending_placements"] = placements.duplicate()
	app.match_state.erase("s06_draft")
	app.goto(&"s07")


# ---------------------------------------------------------------- input

func _process(delta: float) -> void:
	if _reject.is_empty():
		return
	for k in _reject.keys():
		_reject[k] = float(_reject[k]) - delta
		if float(_reject[k]) <= 0.0:
			_reject.erase(k)
	_slots.queue_redraw()


func reject_alpha(lane: int, row: int) -> float:
	var t: float = _reject.get(lane * 3 + row, 0.0)
	if t <= 0.0:
		return 0.0
	return 0.5 + 0.5 * sin(t * 30.0)


func _unhandled_input(event: InputEvent) -> void:
	if handle_input(event):
		accept_event()


## キー・パッドの操作。処理したら true。配置グリッド（初期フォーカス）の _gui_input からも呼ぶ。
func handle_input(event: InputEvent) -> bool:
	if _busy or _dialog != null or (_guide != null and is_instance_valid(_guide)):
		return false
	for i in 5:
		if event.is_action_pressed("hand_%d" % (i + 1)):
			_select(i)
			return true
	if event.is_action_pressed("tab_prev"):
		_cycle(-1)
	elif event.is_action_pressed("tab_next"):
		_cycle(1)
	elif event.is_action_pressed("ui_left", true):
		_move_cursor(Vector2i(-1, 0))
	elif event.is_action_pressed("ui_right", true):
		_move_cursor(Vector2i(1, 0))
	elif event.is_action_pressed("ui_up", true):
		_move_cursor(Vector2i(0, -1))
	elif event.is_action_pressed("ui_down", true):
		_move_cursor(Vector2i(0, 1))
	elif event.is_action_pressed("act_secondary"):
		cursor_visible = true
		remove_last(cursor.x, cursor.y)
	elif event.is_action_pressed("act_tertiary"):
		_clear_all()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_on_battle()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_on_battle()
	elif event.is_action_pressed("ui_accept"):
		cursor_visible = true
		try_place(cursor.x, cursor.y)
	else:
		return false
	return true


func _move_cursor(d: Vector2i) -> void:
	if not cursor_visible:
		cursor_visible = true
	else:
		cursor = Vector2i(clampi(cursor.x + d.x, 0, 2), clampi(cursor.y + d.y, 0, 2))
		get_node("/root/AudioBus").play_se(&"ui_hover")
	_slots.queue_redraw()


func slot_clicked(slot: Vector2i, button: int) -> void:
	if _busy or _dialog != null:
		return
	cursor = slot
	if button == MOUSE_BUTTON_LEFT:
		try_place(slot.x, slot.y)
	elif button == MOUSE_BUTTON_RIGHT:
		remove_last(slot.x, slot.y)


# ---------------------------------------------------------------- guide

func _start_guide() -> void:
	_guide = GuideOverlay.new()
	add_child(_guide)
	var slots_rect := func() -> Rect2:
		var r := Rect2()
		var first := true
		for lane in 3:
			for row in 3:
				for p in _bv.view.slot_polygon(lane, row):
					if first:
						r = Rect2(p, Vector2.ZERO)
						first = false
					else:
						r = r.expand(p)
		return r
	_guide.start([
		{"rect": func() -> Rect2: return _hand.get_global_rect(), "text": BattleView.txt("guide.s06_1")},
		{"rect": slots_rect, "text": BattleView.txt("guide.s06_2")},
		{"rect": func() -> Rect2: return _cost_box.get_global_rect(), "text": BattleView.txt("guide.s06_3")},
		{"rect": func() -> Rect2: return _battle.get_global_rect(), "text": BattleView.txt("guide.s06_4")},
	])
	var skipped: bool = await _guide.finished
	GuideOverlay.mark(&"s06", skipped, get_node("/root/SaveData").d, get_node("/root/App").match_state)
	get_node("/root/SaveData").save()
	_guide = null
	_slots.grab_focus()


# ---------------------------------------------------------------- slots overlay

## 3D の配置枠を 2D で描き、クリックを受ける（座標は BattleViewport と同じ）。
class SlotOverlay extends Control:
	var screen: Node

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL

	func _gui_input(event: InputEvent) -> void:
		var bv: BattleView = screen._bv.view
		if event is InputEventMouseMotion:
			var h: Vector2i = bv.pick_slot(event.position)
			if h != screen.hover:
				screen.hover = h
				screen.cursor_visible = false
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h.x >= 0 else Control.CURSOR_ARROW
				queue_redraw()
		elif event is InputEventMouseButton and event.pressed:
			var s: Vector2i = bv.pick_slot(event.position)
			if s.x >= 0:
				screen.slot_clicked(s, event.button_index)
				accept_event()
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if screen.handle_input(event):
				accept_event()

	func _draw() -> void:
		var bv: BattleView = screen._bv.view
		if bv == null or bv.camera == null:
			return
		var font := TsFonts.body_bold()
		# 敵陣（非公開）
		for lane in 3:
			for row in 3:
				var poly := bv.slot_polygon(lane, row, 1)
				draw_colored_polygon(poly, Color(0.47, 0.04, 0.12, 0.5))
				_hatch(poly)
				_outline(poly, Color(1.0, 0.42, 0.53, 0.8), 2.0)
				_text_center(poly, "?", TsFonts.en(), 28, Color(1.0, 0.56, 0.64, 0.75))
		# 自陣
		for lane in 3:
			for row in 3:
				var poly := bv.slot_polygon(lane, row, 0)
				var units: Array = screen.slot_units(lane, row)
				var cur: bool = (screen.cursor_visible and screen.cursor == Vector2i(lane, row)) or screen.hover == Vector2i(lane, row)
				var rej: float = screen.reject_alpha(lane, row)
				if units.is_empty():
					draw_colored_polygon(poly, Color(0.03, 0.08, 0.16, 0.62))
					_dashed(poly, TsColors.ALLY, 3.0)
					_text_center(poly, BattleView.txt("s06.slot_empty", [BattleView.txt("row.%d" % row)]), font, 20, Color("#E6F8FF"))
				else:
					draw_colored_polygon(poly, Color(TsColors.GOLD, 0.2))
					_outline(poly, TsColors.GOLD, 2.0)
					var p0: Placement = units[0]
					var s: String = screen._short(p0.unit_id)
					_text_center(poly, s, font, 20, TsColors.LIGHT)
					if units.size() > 1:
						var br := Rect2(poly[1].x - 30, poly[1].y - 14, 30, 28)
						draw_rect(br, TsColors.GOLD)
						var t := str(units.size())
						var ts := TsFonts.en().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
						draw_string(TsFonts.en(), Vector2(br.position.x + (30 - ts.x) / 2, br.position.y + 23), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, TsColors.NAVY)
				if cur:
					_outline(poly, TsColors.LIGHT, 4.0)
					for k in 3:
						_outline(_grow(poly, 3.0 + k * 3.0), Color(TsColors.GOLD, 0.35 - k * 0.1), 3.0)
				if rej > 0.0:
					draw_colored_polygon(poly, Color(TsColors.ENEMY, 0.45 * rej))
					_outline(poly, Color(TsColors.ENEMY, rej), 4.0)

	func _center(poly: PackedVector2Array) -> Vector2:
		var c := Vector2.ZERO
		for p in poly:
			c += p
		return c / poly.size()

	func _grow(poly: PackedVector2Array, d: float) -> PackedVector2Array:
		var c := _center(poly)
		var out := PackedVector2Array()
		for p in poly:
			out.append(p + (p - c).normalized() * d)
		return out

	func _outline(poly: PackedVector2Array, c: Color, w: float) -> void:
		var o := poly.duplicate()
		o.append(poly[0])
		draw_polyline(o, c, w, true)

	func _dashed(poly: PackedVector2Array, c: Color, w: float) -> void:
		for i in poly.size():
			draw_dashed_line(poly[i], poly[(i + 1) % poly.size()], c, w, 8.0)

	func _hatch(poly: PackedVector2Array) -> void:
		var r := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			r = r.expand(p)
		var x := r.position.x - r.size.y
		while x < r.end.x:
			var seg := Geometry2D.clip_polyline_with_polygon(PackedVector2Array([Vector2(x, r.end.y), Vector2(x + r.size.y, r.position.y)]), poly)
			for s in seg:
				draw_polyline(s, Color(0.24, 0.02, 0.06, 0.5), 5.0)
			x += 14.0

	func _text_center(poly: PackedVector2Array, s: String, f: Font, size: int, c: Color) -> void:
		var ctr := _center(poly)
		var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var pos := Vector2(ctr.x - ts.x / 2.0, ctr.y - f.get_height(size) / 2.0 + f.get_ascent(size))
		draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.6))
		draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)
