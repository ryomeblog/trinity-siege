extends Control
## S06 配置（UI_SPEC S06、DESIGN §3.2）。自陣のマス目（18×13）にドラッグ＆ドロップで配置する。
## マウス：手札のカードをフィールドへドラッグ → 有効なマスで離すと配置。置いたユニットはドラッグで移動、
##   手札・フィールドの外へ離すと外す（コスト返却）。カードをクリックで選んでマスをクリックしても置ける。右クリックで外す。
## パッド／キー：LB/RB・1〜5＝手札、十字・矢印＝マスのカーソル、A/Enter＝置く、X＝カーソルのユニットを外す、Y＝全て外す、Start/Space＝BATTLE。

const CARD_SIZE := Vector2(156, 226)
## 手札は盤面の左に 2 列で並べる（戦闘と同じカメラで自陣の塔まで見えるように。BATTLE_REVIEW_CR_2）
const HAND_CARD := Vector2(94, 126)
const HAND_GAP := Vector2(12, 10)
const HAND_TOP := 350.0
const CARD_LIFT := 16.0
const LEFT_PANEL_WIDTH := 234.0
const DRAG_START := 8.0
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.85)
const DROP_LIFT := 28.0

var flow: MatchFlow
var controller: MatchController
var data: GameData
var placements: Array = []        # Array[Placement]（置いた順。group の番号はこの順）
var selected: int = -1            # 手札の番号 0..4
var edit_side: int = 0            # トレーニング：配置している陣営（0 = 自分、1 = 敵）。敵はカメラを反転して手前に置く
var _side_placements: Array = [[], []]
var _side_tabs: Array = []
var cursor: Vector2i = Vector2i(9, 8)
var cursor_visible: bool = false
var hover: Vector2i = Vector2i(-1, -1)
var hover_pos: Vector2 = Vector2.ZERO

var _bv: BattleViewport
var _grid: GridOverlay
var _hand: Control
var _cards: Array[GameCard] = []
var _enemy_cards: Array[GameCard] = []
var _info_enemy: bool = false
var _cost_num: Label
var _cost_of: Label
var _gems: Control
var _cost_box: Control
var _battle: SlabButton
var _clear: SlabButton
var _dialog: TsConfirmDialog
var _guide: GuideOverlay
var _drag_layer: Control
var _panel_tabs: Array[TsKit.SqButton] = []
var _panel_last: Control
var _panel_info: ScrollContainer
var _info_box: VBoxContainer
var _info_unit: StringName = &""
## 置けなかった理由（マスの近くに出す）：{"text", "cell", "t"}
var reason: Dictionary = {}
var _reject: Dictionary = {}      # cell key -> 残り秒（赤く点滅）
var _busy: bool = false
var initial_focus: Control

## ドラッグ：{"kind": &"hand"|&"field", "index": int, "unit": StringName, "start": Vector2, "active": bool, "cell": Vector2i, "card": GameCard}
var drag: Dictionary = {}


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
	initial_focus = _grid
	_grid.grab_focus()
	_select_first_affordable()
	_refresh()
	get_node("/root/AudioBus").play_bgm(&"bgm_place")
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_grid.queue_redraw()
	if GuideOverlay.should_show(&"s06", flow.mode, flow.is_first_guide, controller.current_round(), app.match_state):
		_start_guide()


# ---------------------------------------------------------------- build

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#04070D")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var bd := BattleViewport.make_backdrop(0.4)
	bd.anchor_left = 0.5
	bd.anchor_right = 0.5
	bd.offset_left = -640
	bd.offset_right = 640
	bd.offset_top = 0
	bd.offset_bottom = 260
	bd.modulate.a = 0.8
	add_child(bd)
	_bv = BattleViewport.new()
	_bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bv.offset_left = 32 + LEFT_PANEL_WIDTH
	_bv.offset_right = UnitDetail.PANEL_LEFT
	_bv.offset_top = 40
	_bv.offset_bottom = -64
	add_child(_bv)
	_bv.view.show_field([flow.controller.leader_id, flow.controller.lineup.leader_id])
	_bv.view.show_tower_bars(false)
	_grid = GridOverlay.new()
	_grid.screen = self
	_grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid.offset_left = _bv.offset_left
	_grid.offset_right = _bv.offset_right
	_grid.offset_top = _bv.offset_top
	_grid.offset_bottom = _bv.offset_bottom
	add_child(_grid)
	_build_left()
	_build_right()
	_battle = SlabButton.new()
	_battle.variant = &"gold"
	_battle.title_en = BattleView.txt("s06.battle")
	_battle.title_jp = BattleView.txt("s06.battle_sub")
	if _training():
		_battle.title_jp = BattleView.txt("s06.train_battle")
	_battle.en_size = 30
	_battle.jp_size = 36
	_anchor(_battle, 1, 1, Rect2(-380, -180, 320, 120))
	add_child(_battle)
	_battle.focus_mode = Control.FOCUS_NONE
	_battle.pressed.connect(_on_battle)
	if _training():
		# トレーニング：やめる（トレーニングの画面へ戻る。配置は残す）
		var quit := SlabButton.new()
		quit.variant = &"dark"
		quit.title_jp = BattleView.txt("s06.train_quit")
		quit.jp_size = 26
		_anchor(quit, 1, 1, Rect2(UnitDetail.PANEL_LEFT, -180, 340, 120))
		add_child(quit)
		quit.focus_mode = Control.FOCUS_NONE
		quit.pressed.connect(_quit_training)
	_build_cost()
	_build_hand()
	var hints := HintBar.new()
	add_child(hints)
	hints.offset_bottom = -4
	hints.set_hints([["lb", BattleView.txt("s06.hint_hand")], ["dpad", BattleView.txt("s06.hint_cursor")], ["a", BattleView.txt("s06.hint_place")],
		["x", BattleView.txt("s06.hint_remove")], ["y", BattleView.txt("s06.hint_clear")], ["select", BattleView.txt("s06.hint_info")], ["start", BattleView.txt("s06.hint_battle")]])
	_drag_layer = Control.new()
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_drag_layer)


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
	var panel := TsKit.frame_panel(22)
	var frame := panel.get_theme_stylebox("panel")
	frame.content_margin_top = 48
	panel.anchor_top = 0
	panel.anchor_bottom = 1
	panel.offset_left = 32
	panel.offset_right = 32 + LEFT_PANEL_WIDTH
	panel.offset_top = 32
	panel.offset_bottom = -32
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 13)
	panel.add_child(box)
	if _training():
		_build_side_tabs(box)
		return
	# ROUND
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 0)
	var heading := TsKit.lbl(BattleView.txt("s06.round"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rbox.add_child(heading)
	var rrow := HBoxContainer.new()
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rrow.add_theme_constant_override("separation", 6)
	var rn := TsKit.en(str(controller.current_round()), 64, TsColors.LIGHT)
	rrow.add_child(rn)
	var of5 := TsKit.en(BattleView.txt("s06.of5"), 32, Color(TsColors.TEXT, 0.5))
	of5.size_flags_vertical = Control.SIZE_SHRINK_END
	of5.custom_minimum_size.y = 0
	rrow.add_child(of5)
	rbox.add_child(rrow)
	box.add_child(rbox)
	# スコア
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 18)
	srow.add_child(_score_col(controller.wins[0], BattleView.txt("s06.you"), TsColors.ALLY))
	srow.add_child(TsKit.en("—", 36, Color(TsColors.TEXT, 0.4)))
	srow.add_child(_score_col(controller.wins[1], BattleView.txt("s06.rival"), TsColors.ENEMY_SOFT))
	box.add_child(srow)
	var rule_key := "s06.rule_normal" if flow.mode == &"normal" else "s06.rule_challenge"
	var rule := TsKit.label(BattleView.txt(rule_key), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(rule)


## トレーニング：左の手札を「自分」「敵」で切り替えるタブ。
func _build_side_tabs(box: VBoxContainer) -> void:
	var head := TsKit.lbl(BattleView.txt("s06.train_title"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	for side in 2:
		var b := SlabButton.new()
		b.variant = &"gold" if side == edit_side else &"dark"
		b.title_jp = BattleView.txt("s06.train_side_%d" % side)
		b.jp_size = 26
		b.custom_minimum_size = Vector2(0, 62)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_edit_side.bind(side))
		box.add_child(b)
		_side_tabs.append(b)


## トレーニング：配置する陣営を切り替える（手札・カメラの向き・マス目が入れ替わる）。
func _set_edit_side(side: int) -> void:
	if side == edit_side or not drag.is_empty():
		return
	get_node("/root/AudioBus").play_se(&"ui_card_select")
	_side_placements[edit_side] = placements.duplicate()
	flow.train_placements[edit_side] = placements.duplicate()
	edit_side = side
	controller = flow.controller if side == 0 else flow.enemy_controller
	placements = (_side_placements[side] as Array).duplicate()
	for i in _side_tabs.size():
		(_side_tabs[i] as SlabButton).variant = &"gold" if i == side else &"dark"
		(_side_tabs[i] as SlabButton).queue_redraw()
	if _hand:
		_hand.queue_free()
	_cards.clear()
	_build_hand()
	selected = -1
	_bv.view.set_flipped(side == 1)
	_select_first_affordable()
	if not controller.deck.is_empty():
		show_unit_info(controller.deck[maxi(selected, 0)])
	_refresh()


func _score_col(v: int, name: String, c: Color) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", -4)
	var n := TsKit.en(str(v), 40, c)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(n)
	var l := TsKit.label(name, TsKit.spaced(TsFonts.body(), 4), 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	return b


func _build_last_round() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var line := ColorRect.new()
	line.color = Color(TsColors.GOLD, 0.25)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	# 前のラウンド（トレーニングは前回の試行。ラウンドを選んで始めるので current_round とは関係ない）
	var hist: MatchController = flow.controller
	var r := hist.rounds.size() if _training() else controller.current_round() - 1
	if r < 1 or r > hist.rounds.size():
		var l := TsKit.label(BattleView.txt("s06.first_round"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(260, 0)
		box.add_child(l)
		return box
	var outcome := BattleView.txt("s08.%s_jp" % hist.rounds[r - 1]["result"])
	box.add_child(TsKit.label(BattleView.txt("s06.last_round_sub", [r, outcome]), TsFonts.body_bold(), 20, TsColors.ENEMY_SOFT))
	var opp: Array = Placement.list_from(hist.rounds[r - 1].get("opponentPlacements", [])) if _training() else controller.opponent_placements(r)
	var mm := MiniMap.new()
	mm.screen = self
	mm.placements = opp
	mm.custom_minimum_size = Vector2(260, 170)
	box.add_child(mm)
	var nl := TsKit.label(_summary(opp), TsFonts.body_bold(), 18)
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.custom_minimum_size = Vector2(260, 0)
	box.add_child(nl)
	var link := Button.new()
	link.flat = true
	link.text = BattleView.txt("s06.replay_link", [r])
	link.icon = load("res://assets/ui/icons/replay.svg")
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.add_theme_font_size_override("font_size", 18)
	link.add_theme_color_override("font_color", TsColors.GOLD)
	link.add_theme_color_override("font_hover_color", TsColors.LIGHT)
	link.add_theme_color_override("icon_normal_color", TsColors.GOLD)
	link.add_theme_color_override("icon_hover_color", TsColors.LIGHT)
	link.add_theme_constant_override("icon_max_width", 22)
	for st: String in ["normal", "hover", "pressed"]:
		link.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	link.focus_mode = Control.FOCUS_NONE
	link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link.pressed.connect(func() -> void:
		_save_draft()
		get_node("/root/App").goto(&"s12", {"current_match": true, "round": r}))
	box.add_child(link)
	return box


## 相手の配置の要約：「ナイト・スライム×10」。
func _summary(opp: Array) -> String:
	var counts := {}
	var order: Array = []
	for p: Placement in opp:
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
	return "・".join(parts)


func _short(id: StringName) -> String:
	var c: Dictionary = data.cards.get(id, {})
	return data.unit(id).name if data.unit(id) else str(c.get("name", String(id)))


func _build_right() -> void:
	var panel := UnitDetail.right_panel(self)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# タブ：LAST ROUND（敵デッキ・前ラウンド）／キャラ情報（S03 共通）
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	outer.add_child(tabs)
	for i in 2:
		var tb := TsKit.sq_button(BattleView.txt("s06.panel_tab.%d" % i), 132, 40, 18)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(_set_panel_tab.bind(i))
		tabs.add_child(tb)
		_panel_tabs.append(tb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(box)
	_panel_last = box
	_info_box = UnitDetail.scroll_box(outer)
	_panel_info = _info_box.get_parent().get_parent() as ScrollContainer
	_set_panel_tab(0)
	var content := UnitDetail.scroll_box(box)
	content.add_child(TsKit.label(BattleView.txt(_other_deck_key()), TsFonts.body_bold(), 22, TsColors.ENEMY_SOFT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	content.add_child(row)
	for unit: StringName in controller.lineup.deck:
		var card := GameCard.new()
		card.compact = true
		card.frame_tint = TsColors.ENEMY
		card.custom_minimum_size = HAND_CARD
		row.add_child(card)
		card.bind(unit)
		card.pressed.connect(show_unit_info.bind(unit, true))
		_enemy_cards.append(card)
	for k in _enemy_cards.size():
		var card := _enemy_cards[k]
		card.focus_neighbor_left = card.get_path_to(_enemy_cards[k - 1] if k > 0 else _grid)
		card.focus_neighbor_right = card.get_path_to(_enemy_cards[k + 1] if k + 1 < _enemy_cards.size() else _grid)
	if not _enemy_cards.is_empty():
		_grid.focus_neighbor_right = _grid.get_path_to(_enemy_cards[0])
	content.add_child(_build_last_round())
	var help := TsKit.label(BattleView.txt("s06.help"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.75))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(260, 0)
	box.add_child(help)
	_clear = SlabButton.new()
	_clear.variant = &"dark"
	_clear.title_jp = BattleView.txt("s06.clear_all")
	_clear.jp_size = 20
	_clear.custom_minimum_size = Vector2(0, 60)
	box.add_child(_clear)
	_clear.focus_mode = Control.FOCUS_NONE
	_clear.pressed.connect(_clear_all)


## 右パネルのタブ：0 = LAST ROUND、1 = キャラ情報。
func _set_panel_tab(i: int) -> void:
	for k in _panel_tabs.size():
		_panel_tabs[k].active = k == i
	if i == 1 and get_viewport().gui_get_focus_owner() is GameCard:
		_grid.grab_focus()
	_panel_last.visible = i == 0
	_panel_info.visible = i == 1
	if i == 1 and _info_unit == &"" and not controller.deck.is_empty():
		show_unit_info(controller.deck[maxi(selected, 0)])


## キャラ情報タブに unit の詳細を出して、タブを切り替える。
func show_unit_info(unit: StringName, enemy: bool = false) -> void:
	if unit != _info_unit or enemy != _info_enemy:
		_info_enemy = enemy
		_info_unit = unit
		for c in _info_box.get_children():
			_info_box.remove_child(c)
			c.queue_free()
		if enemy:
			_info_box.add_child(TsKit.label(BattleView.txt(_other_deck_key()), TsFonts.body_bold(), 18, TsColors.ENEMY_SOFT))
		UnitDetail.build(_info_box, unit)
		_panel_info.scroll_vertical = 0
	if not _panel_info.visible:
		_set_panel_tab(1)


## 残りコスト（手札と「布陣を確定」の近く）。
func _build_cost() -> void:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.1, 0.88)
	sb.border_color = Color(TsColors.GOLD, 0.55)
	sb.set_border_width_all(1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	pc.add_theme_stylebox_override("panel", sb)
	_anchor(pc, 1, 1, Rect2(UnitDetail.PANEL_LEFT, -180, 364, 120))
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(pc)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 4)
	pc.add_child(cbox)
	var crow := HBoxContainer.new()
	var cl := TsKit.label(BattleView.txt("s06.cost_left"), TsFonts.body_bold(), 20, TsColors.GOLD)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(cl)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(sp2)
	_cost_num = TsKit.en("0", 48, TsColors.TEXT)
	crow.add_child(_cost_num)
	_cost_of = TsKit.en(" / 0", 24, Color(TsColors.TEXT, 0.55))
	_cost_of.size_flags_vertical = Control.SIZE_SHRINK_END
	crow.add_child(_cost_of)
	cbox.add_child(crow)
	_gems = Control.new()
	_gems.custom_minimum_size = Vector2(0, 30)
	_gems.draw.connect(_draw_gems)
	_gems.resized.connect(_gems.queue_redraw)
	cbox.add_child(_gems)
	_cost_box = pc
	pc.visible = not _training()   # トレーニングはコスト制限なし


func _build_hand() -> void:
	_hand = Control.new()
	_hand.mouse_filter = Control.MOUSE_FILTER_PASS
	var n := controller.deck.size()
	var rows := int(ceil(n / 2.0))
	var w := HAND_CARD.x * 2.0 + HAND_GAP.x
	var h := rows * (HAND_CARD.y + CARD_LIFT) + (rows - 1) * HAND_GAP.y
	_anchor(_hand, 0, 0, Rect2(32.0 + (LEFT_PANEL_WIDTH - w) / 2.0, HAND_TOP, w, h))
	add_child(_hand)
	for i in n:
		var c := GameCard.new()
		c.compact = true
		c.focus_mode = Control.FOCUS_NONE
		var col := i % 2
		var row := i / 2
		var x := col * (HAND_CARD.x + HAND_GAP.x)
		if i == n - 1 and n % 2 == 1:
			x = (w - HAND_CARD.x) / 2.0   # 奇数枚の最後は中央に
		c.position = Vector2(x, row * (HAND_CARD.y + CARD_LIFT + HAND_GAP.y))
		c.size = Vector2(HAND_CARD.x, HAND_CARD.y + CARD_LIFT)
		_hand.add_child(c)
		c.bind(controller.deck[i], &"normal")
		c.button_mask = 0
		c.gui_input.connect(_on_card_input.bind(i))
		_cards.append(c)


func _draw_gems() -> void:
	var budget := controller.budget()
	var used := data.placement_cost(placements)
	var per_row := 15
	var gap := 3.0
	# 枠の内側の幅に収まる大きさにして、左右の余白が同じになるよう中央に置く
	var gw := minf(20.0, floorf((_gems.size.x - gap * (per_row - 1)) / per_row))
	var x0 := floorf((_gems.size.x - (per_row * gw + (per_row - 1) * gap)) / 2.0)
	var gh := gw * float(GameCard.GEM.get_height()) / GameCard.GEM.get_width()
	var rows := int(ceil(budget / float(per_row)))
	_gems.custom_minimum_size.y = rows * (gh + gap)
	var pending := 0
	if drag.get("active", false) and drag["kind"] == &"hand":
		var u := data.unit(drag["unit"])
		pending = u.cost if u else 0
	var rem := budget - used
	for i in budget:
		var r := Rect2(x0 + (i % per_row) * (gw + gap), (i / per_row) * (gh + gap), gw, gh)
		if i < rem - pending:
			_gems.draw_texture_rect(GameCard.GEM, r, false)
		elif i < rem:
			_gems.draw_texture_rect(GameCard.GEM, r, false, Color(1.0, 0.85, 0.5, 0.55))
		else:
			_gems.draw_texture_rect(GameCard.GEM, r, false, Color(0.25, 0.28, 0.35, 0.45))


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


## toggle：選択中のカードをもう一度押したら選択を外す（クリック・数字キー）。
func _select(i: int, toggle: bool = false) -> void:
	if i < 0 or i >= controller.deck.size():
		return
	if toggle and i == selected:
		selected = -1
		get_node("/root/AudioBus").play_se(&"ui_cancel")
		_refresh()
		return
	show_unit_info(controller.deck[i])
	var f0 := fp(controller.deck[i])
	cursor = Vector2i(mini(cursor.x, BattleGeometry.CELL_COLS - f0.x), mini(cursor.y, BattleGeometry.CELL_ROWS - f0.y))
	if not _affordable(i):
		get_node("/root/AudioBus").play_se(&"ui_denied")
		get_node("/root/Toast").show_message(BattleView.txt("s06.cost_over"))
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


## ユニットの占有範囲（幅 × 奥行き、マス。DESIGN §3.2）。
func fp(unit: StringName) -> Vector2i:
	var u := data.unit(unit)
	return Vector2i(u.footprint_w, u.footprint_h) if u else Vector2i.ONE


## マスを占有している配置の番号（なければ −1）。
func index_at(cell: Vector2i) -> int:
	for i in placements.size():
		var p: Placement = placements[i]
		var f := fp(p.unit_id)
		if cell.x >= p.cx and cell.x < p.cx + f.x and cell.y >= p.cy and cell.y < p.cy + f.y:
			return i
	return -1


## 1 マスの状態（表示用）：&"" = 空き、&"tower" = 置けないマス、&"occupied" = ほかの配置が占有（moving は除く）。
func cell_state(cell: Vector2i, moving: int = -1) -> StringName:
	if not BattleGeometry.cell_ok(cell.x, cell.y):
		return &"tower"
	var at := index_at(cell)
	if at >= 0 and at != moving:
		return &"occupied"
	return &""


## 左下のマス anchor に unit の占有範囲を置けるか。moving = 移動中の配置の番号（自分の占有は空きとみなし、コストは数えない）。
## 戻り値：&"" = 置ける、&"cell" = 置けない場所（範囲外・タワー）、&"overlap" = ほかのユニットと重なる、&"cost" = コスト不足。
func cell_status(anchor: Vector2i, unit: StringName, moving: int = -1) -> StringName:
	if anchor.x < 0:
		return &"cell"
	var f := fp(unit)
	if not BattleGeometry.footprint_ok(anchor.x, anchor.y, f.x, f.y):
		return &"cell"
	for c in BattleGeometry.footprint_cells(anchor.x, anchor.y, f.x, f.y):
		var at := index_at(c)
		if at >= 0 and at != moving:
			return &"overlap"
	if moving < 0:
		var u := data.unit(unit)
		if u == null or u.cost > remaining():
			return &"cost"
	return &""


func try_place(cell: Vector2i, unit: StringName = &"") -> bool:
	if unit == &"":
		if selected < 0:
			_reject_cell(cell)
			get_node("/root/Toast").show_message(BattleView.txt("s06.select_card"))
			return false
		unit = controller.deck[selected]
	var why := cell_status(cell, unit)
	if why != &"":
		_reject_cell(cell, why, unit)
		return false
	var cand: Array = placements.duplicate()
	cand.append(Placement.make(unit, cell.x, cell.y))
	var errs := controller.validate_placements(cand)
	if not errs.is_empty():
		_reject_cell(cell, _why_of(errs))
		return false
	placements = cand
	get_node("/root/AudioBus").play_se(&"ui_place")
	_changed()
	return true


func move_placement(i: int, cell: Vector2i) -> bool:
	if i < 0 or i >= placements.size():
		return false
	var p: Placement = placements[i]
	if cell == Vector2i(p.cx, p.cy):
		return true
	var why := cell_status(cell, p.unit_id, i)
	if why != &"":
		_reject_cell(cell, why, p.unit_id)
		return false
	var cand: Array = placements.duplicate()
	cand[i] = Placement.make(p.unit_id, cell.x, cell.y)
	var errs := controller.validate_placements(cand)
	if not errs.is_empty():
		_reject_cell(cell, _why_of(errs))
		return false
	placements = cand
	get_node("/root/AudioBus").play_se(&"ui_place")
	_changed()
	return true


## validate_placements のエラーを理由の種類へ。
func _why_of(errs: PackedStringArray) -> StringName:
	for e in errs:
		if e.contains("overlap"):
			return &"overlap"
		if e.contains("cost") or e.contains("budget"):
			return &"cost"
	return &"cell"


func remove_at(cell: Vector2i) -> void:
	_remove_index(index_at(cell))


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


func _reject_cell(cell: Vector2i, why: StringName = &"", unit: StringName = &"") -> void:
	if cell.x >= 0:
		var f := fp(unit) if unit != &"" else Vector2i.ONE
		for c in BattleGeometry.footprint_cells(cell.x, cell.y, f.x, f.y):
			_reject[c.x * 100 + c.y] = 0.6
		if why != &"":
			reason = {"text": BattleView.txt("s06.reason.%s" % why), "cell": cell, "t": 1.4}
	get_node("/root/AudioBus").play_se(&"ui_denied")


func _changed() -> void:
	_select_first_affordable()
	_save_draft()
	_refresh()


func _save_draft() -> void:
	if _training():
		_side_placements[edit_side] = placements.duplicate()
		flow.train_placements[edit_side] = placements.duplicate()
		return
	get_node("/root/App").match_state["s06_draft"] = {"round": controller.current_round(), "placements": Placement.list_to(placements)}


func _restore_draft() -> void:
	if _training():
		# トレーニング：前回の配置から始める（デッキにあるものだけ）
		for side in 2:
			var deck: Array = (flow.controller if side == 0 else flow.enemy_controller).deck
			_side_placements[side] = (flow.train_placements[side] as Array).filter(func(pl: Placement) -> bool: return deck.has(pl.unit_id))
		placements = (_side_placements[0] as Array).duplicate()
		return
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
		var dragging_this: bool = drag.get("active", false) and drag["kind"] == &"hand" and int(drag["index"]) == i
		c.bind(controller.deck[i], &"on" if i == selected else (&"normal" if ok else &"off"))
		c.lift = CARD_LIFT if i == selected else 0.0
		c.modulate.a = 0.35 if dragging_this else 1.0
		c.queue_redraw()
	_update_preview()
	_grid.queue_redraw()


func _update_preview() -> void:
	var shown: Array = placements
	if drag.get("active", false) and drag["kind"] == &"field":
		shown = placements.duplicate()
		shown.remove_at(int(drag["index"]))
	_bv.view.show_preview(shown, edit_side, _side_placements[1 - edit_side] if _training() else [])


# ---------------------------------------------------------------- battle

func _on_battle() -> void:
	if _busy or _dialog != null or (_guide != null and is_instance_valid(_guide)) or not drag.is_empty():
		return
	var nothing := placements.is_empty()
	if _training():
		nothing = placements.is_empty() and (_side_placements[1 - edit_side] as Array).is_empty()
	if nothing:
		_dialog = TsConfirmDialog.new()
		add_child(_dialog)
		_dialog.open(BattleView.txt("s06.confirm_empty"))
		var yes: bool = await _dialog.decided
		_dialog = null
		_grid.grab_focus()
		if not yes:
			return
	if not controller.validate_placements(placements).is_empty():
		get_node("/root/AudioBus").play_se(&"ui_denied")
		return
	_busy = true
	get_node("/root/AudioBus").play_se(&"ui_confirm")
	var app := get_node("/root/App")
	app.match_state.erase("s06_draft")
	if _training():
		_side_placements[edit_side] = placements.duplicate()
		flow.train_placements = [(_side_placements[0] as Array).duplicate(), (_side_placements[1] as Array).duplicate()]
		flow.controller.set_opponent_round(flow.controller.current_round(), Placement.list_to(_side_placements[1]))
		app.match_state["pending_placements"] = (_side_placements[0] as Array).duplicate()
		app.goto(&"s07")
		return
	app.match_state["pending_placements"] = placements.duplicate()
	app.goto(&"s07")


## 右パネルの相手側デッキの見出し（トレーニングで敵を配置しているときは、相手＝自分）。
func _other_deck_key() -> String:
	return "s06.enemy_deck"


func _quit_training() -> void:
	if _busy or not drag.is_empty():
		return
	_busy = true
	_save_draft()
	get_node("/root/AudioBus").play_se(&"ui_cancel")
	get_node("/root/App").goto(&"s13", {}, false)


func _training() -> bool:
	return flow != null and flow.mode == &"training"


# ---------------------------------------------------------------- drag & drop

func _blocked() -> bool:
	return _busy or _dialog != null or (_guide != null and is_instance_valid(_guide))


func _on_card_input(event: InputEvent, i: int) -> void:
	if _blocked():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		drag = {"kind": &"hand", "index": i, "unit": controller.deck[i], "start": get_global_mouse_position(), "active": false, "cell": Vector2i(-1, -1)}
		accept_event()


## フィールドで押した（GridOverlay から。pos はビューポートの座標）。置いたユニットならドラッグ開始、
## 空きマスなら選択中のカードを置く（ポインターが占有範囲の中心に来る位置）。
func field_pressed(cell: Vector2i, button: int, pos: Vector2 = Vector2.ZERO) -> void:
	if _blocked():
		return
	var at := index_at(cell)
	if button == MOUSE_BUTTON_RIGHT:
		if at >= 0:
			_remove_index(at)
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	if at >= 0:
		var p: Placement = placements[at]
		drag = {"kind": &"field", "index": at, "unit": p.unit_id, "start": get_global_mouse_position(), "active": false, "cell": cell}
	elif cell.x >= 0 and selected >= 0:
		var f := fp(controller.deck[selected])
		var anchor := PlacementGrid.anchor_at_screen(_bv.view.camera, pos, f.x, f.y, edit_side)
		cursor = anchor
		try_place(anchor)


func _input(event: InputEvent) -> void:
	if drag.is_empty():
		return
	if event is InputEventMouseMotion:
		var pos := get_global_mouse_position()
		if not drag["active"] and pos.distance_to(drag["start"]) >= DRAG_START:
			_begin_drag()
		if drag["active"]:
			_update_drag(pos)
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if drag["active"]:
			_drop(get_global_mouse_position())
		else:
			# 動かさずに離した：手札ならそのカードを選ぶ
			var d := drag
			drag = {}
			if d["kind"] == &"hand":
				_select(int(d["index"]), true)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and drag["active"]:
		get_viewport().set_input_as_handled()
		_cancel_drag()


func _begin_drag() -> void:
	drag["active"] = true
	cursor_visible = false
	var c := GameCard.new()
	c.compact = true
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size = CARD_SIZE * 0.8
	c.pivot_offset = c.size / 2.0
	_drag_layer.add_child(c)
	c.bind(drag["unit"], &"on")
	drag["card"] = c
	if drag["kind"] == &"hand":
		var i: int = drag["index"]
		if _affordable(i):
			selected = i
		get_node("/root/AudioBus").play_se(&"ui_card_select")
	else:
		get_node("/root/AudioBus").play_se(&"ui_hover")
	_refresh()


func _update_drag(pos: Vector2) -> void:
	var cell := _drop_cell(pos)
	if _over_hand(pos) or not _grid.get_global_rect().has_point(pos):
		cell = Vector2i(-1, -1)
	drag["cell"] = cell
	var c: GameCard = drag["card"]
	c.global_position = pos - c.size / 2.0
	# フィールドの上ではカードを消してゴースト（ユニットの姿）を出す
	c.visible = cell.x < 0
	if cell != hover:
		hover = cell
		if cell.x >= 0:
			get_node("/root/AudioBus").play_se(&"ui_hover")
	_gems.queue_redraw()
	_grid.queue_redraw()


## 置く先（占有範囲の左下のマス）：ポインターより少し上が占有範囲の中心に来る位置（手・カーソルで隠れないように）。
func _drop_cell(pos: Vector2) -> Vector2i:
	var local := _grid.get_global_transform().affine_inverse() * (pos - Vector2(0, DROP_LIFT))
	var f := fp(drag["unit"]) if not drag.is_empty() else Vector2i.ONE
	return PlacementGrid.anchor_at_screen(_bv.view.camera, local, f.x, f.y, edit_side)


func _over_hand(pos: Vector2) -> bool:
	return _hand.get_global_rect().grow(16).has_point(pos)


func _drop(pos: Vector2) -> void:
	var d := drag
	var cell: Vector2i = d["cell"]
	var ok := false
	if d["kind"] == &"hand":
		if cell.x >= 0:
			ok = try_place(cell, d["unit"])
	else:
		if cell.x >= 0:
			ok = move_placement(int(d["index"]), cell)
		elif _over_hand(pos) or _drop_cell(pos).x < 0:
			# 手札・自陣の外へ：外す（コスト返却）
			var card: GameCard = d["card"]
			drag = {}
			_remove_index(int(d["index"]))
			_fly_away(card)
			return
	var card2: GameCard = d["card"]
	drag = {}
	if ok:
		card2.queue_free()
	else:
		_snap_back(card2, d)
	_refresh()


func _cancel_drag() -> void:
	var d := drag
	drag = {}
	if d.has("card"):
		_snap_back(d["card"], d)
	_refresh()


## 離した場所が無効：元の位置（手札のカード／配置していたマス）へ戻るアニメーション。
func _snap_back(card: GameCard, d: Dictionary) -> void:
	card.visible = true
	var target: Vector2
	if d["kind"] == &"hand":
		var hc := _cards[int(d["index"])]
		target = hc.global_position + (hc.size - card.size) / 2.0
	else:
		var p: Placement = placements[int(d["index"])] if int(d["index"]) < placements.size() else null
		var pf := fp(p.unit_id) if p else Vector2i.ONE
		var sp := _grid.get_global_transform() * (_bv.view.camera.unproject_position(PlacementGrid.footprint_world(p.cx, p.cy, pf.x, pf.y, edit_side)) if p else Vector2.ZERO)
		target = sp - card.size / 2.0
	get_node("/root/AudioBus").play_se(&"ui_cancel")
	var tw := card.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "global_position", target, 0.22)
	tw.parallel().tween_property(card, "scale", Vector2(0.9, 0.9), 0.22)
	tw.tween_property(card, "modulate:a", 0.0, 0.08)
	tw.tween_callback(card.queue_free)


func _fly_away(card: GameCard) -> void:
	card.visible = true
	var tw := card.create_tween()
	tw.tween_property(card, "scale", Vector2(0.6, 0.6), 0.18)
	tw.parallel().tween_property(card, "modulate:a", 0.0, 0.18)
	tw.tween_callback(card.queue_free)
	_refresh()


# ---------------------------------------------------------------- input

func _process(delta: float) -> void:
	if not reason.is_empty():
		reason["t"] = float(reason["t"]) - delta
		if float(reason["t"]) <= 0.0:
			reason = {}
		_grid.queue_redraw()
	if _reject.is_empty():
		return
	for k in _reject.keys():
		_reject[k] = float(_reject[k]) - delta
		if float(_reject[k]) <= 0.0:
			_reject.erase(k)
	_grid.queue_redraw()


func reject_alpha(cell: Vector2i) -> float:
	var t: float = _reject.get(cell.x * 100 + cell.y, 0.0)
	if t <= 0.0:
		return 0.0
	return 0.5 + 0.5 * sin(t * 30.0)


func _unhandled_input(event: InputEvent) -> void:
	if handle_input(event):
		accept_event()


## キー・パッドの操作。処理したら true。配置グリッド（初期フォーカス）の _gui_input からも呼ぶ。
func handle_input(event: InputEvent) -> bool:
	if _blocked() or not drag.is_empty():
		return false
	for i in 5:
		if event.is_action_pressed("hand_%d" % (i + 1)):
			_select(i, true)
			return true
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK):
		_set_panel_tab(0 if _panel_info.visible else 1)
		if _panel_last.visible and not _enemy_cards.is_empty():
			_enemy_cards[0].grab_focus()
	elif event.is_action_pressed("ui_cancel") and get_viewport().gui_get_focus_owner() is GameCard:
		_grid.grab_focus()
	elif event.is_action_pressed("tab_prev"):
		_cycle(-1)
	elif event.is_action_pressed("tab_next"):
		_cycle(1)
	elif event.is_action_pressed("ui_left", true):
		_move_cursor(Vector2i(-1, 0))
	elif event.is_action_pressed("ui_right", true):
		var width := fp(controller.deck[selected]).x if selected >= 0 else 1
		if cursor_visible and cursor.x == BattleGeometry.CELL_COLS - width and _panel_last.visible and not _enemy_cards.is_empty():
			_enemy_cards[0].grab_focus()
		else:
			_move_cursor(Vector2i(1, 0))
	elif event.is_action_pressed("ui_up", true):
		_move_cursor(Vector2i(0, 1))
	elif event.is_action_pressed("ui_down", true):
		_move_cursor(Vector2i(0, -1))
	elif event.is_action_pressed("act_secondary"):
		cursor_visible = true
		remove_at(cursor)
	elif event.is_action_pressed("act_tertiary"):
		_clear_all()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_on_battle()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_on_battle()
	elif event.is_action_pressed("ui_accept"):
		if get_viewport().gui_get_focus_owner() is GameCard:
			return false
		cursor_visible = true
		try_place(cursor)
	elif event.is_action_pressed("ui_cancel") and cursor_visible:
		# 戻る：カーソル（置く予定のマス）を閉じる
		cursor_visible = false
		_grid.queue_redraw()
	else:
		return false
	return true


func _move_cursor(d: Vector2i) -> void:
	if not cursor_visible:
		cursor_visible = true
	else:
		var f := fp(controller.deck[selected]) if selected >= 0 else Vector2i.ONE
		cursor = Vector2i(clampi(cursor.x + d.x, 0, BattleGeometry.CELL_COLS - f.x), clampi(cursor.y + d.y, 0, BattleGeometry.CELL_ROWS - f.y))
		get_node("/root/AudioBus").play_se(&"ui_hover")
	hover = Vector2i(-1, -1)
	_grid.queue_redraw()


## ゴースト・射程の輪を出すユニット（ドラッグ中 → そのユニット、カーソル表示中 → 選択中のカード）。
func ghost_unit() -> StringName:
	if drag.get("active", false):
		return drag["unit"]
	if selected >= 0 and (cursor_visible or hover.x >= 0):
		return controller.deck[selected]
	return &""


func ghost_cell() -> Vector2i:
	if drag.get("active", false):
		return drag["cell"]
	if cursor_visible:
		return cursor
	if hover.x < 0 or selected < 0:
		return Vector2i(-1, -1)
	var f := fp(controller.deck[selected])
	return PlacementGrid.anchor_at_screen(_bv.view.camera, hover_pos, f.x, f.y, edit_side)


func ghost_moving() -> int:
	if drag.get("active", false) and drag["kind"] == &"field":
		return int(drag["index"])
	return -1


# ---------------------------------------------------------------- guide

func _start_guide() -> void:
	_guide = GuideOverlay.new()
	add_child(_guide)
	var grid_rect := func() -> Rect2:
		var poly := PlacementGrid.area_polygon(_bv.view.camera, edit_side)
		var r := Rect2(poly[0], Vector2.ZERO)
		for p in poly:
			r = r.expand(p)
		return Rect2(_grid.get_global_transform() * r.position, r.size)
	_guide.start([
		{"rect": func() -> Rect2: return _hand.get_global_rect(), "text": BattleView.txt("guide.s06_1")},
		{"rect": grid_rect, "text": BattleView.txt("guide.s06_2")},
		{"rect": func() -> Rect2: return _cost_box.get_global_rect(), "text": BattleView.txt("guide.s06_3")},
		{"rect": func() -> Rect2: return _battle.get_global_rect(), "text": BattleView.txt("guide.s06_4")},
	])
	var skipped: bool = await _guide.finished
	GuideOverlay.mark(&"s06", skipped, get_node("/root/SaveData").d, get_node("/root/App").match_state)
	get_node("/root/SaveData").save()
	_guide = null
	_grid.grab_focus()


# ---------------------------------------------------------------- grid overlay

## 自陣のマス目を 2D で重ね、クリック・ドラッグを受ける（座標は BattleViewport と同じ）。
## ドラッグ中・カーソル表示中：置けるマスはシアン、置けないマス（タワー・使用中・コスト不足）は赤。ゴーストと射程の輪。
class GridOverlay extends Control:
	var screen: Node
	var _sheets: Dictionary = {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL

	func _cam() -> Camera3D:
		return screen._bv.view.camera

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			if not screen.drag.is_empty():
				return
			var h: Vector2i = PlacementGrid.cell_at_screen(_cam(), event.position, screen.edit_side)
			screen.hover_pos = event.position
			queue_redraw()
			if h != screen.hover:
				screen.hover = h
				screen.cursor_visible = false
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h.x >= 0 else Control.CURSOR_ARROW
				if screen.index_at(h) >= 0:
					mouse_default_cursor_shape = Control.CURSOR_DRAG
				queue_redraw()
		elif event is InputEventMouseButton and event.pressed:
			var s: Vector2i = PlacementGrid.cell_at_screen(_cam(), event.position, screen.edit_side)
			if s.x >= 0:
				screen.field_pressed(s, event.button_index, event.position)
				accept_event()
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if screen.handle_input(event):
				accept_event()

	func _draw() -> void:
		var cam := _cam()
		if cam == null or not cam.is_inside_tree():
			return
		var unit: StringName = screen.ghost_unit()
		var gcell: Vector2i = screen.ghost_cell()
		var moving: int = screen.ghost_moving()
		var showing: bool = unit != &""
		var dragging: bool = screen.drag.get("active", false)
		# 敵陣：1 枚の半透明の面＋「敵配置は非公開」
		var enemy := PlacementGrid.area_polygon(cam, 1 - screen.edit_side)
		draw_colored_polygon(enemy, Color(TsColors.ENEMY, 0.12))
		_outline(enemy, Color(TsColors.ENEMY_SOFT, 0.35), 1.5)
		var ec := (enemy[0] + enemy[1] + enemy[2] + enemy[3]) / 4.0
		if not screen._training():
			_text(ec, BattleView.txt("s06.enemy_hidden"), 22, Color(1.0, 0.8, 0.85, 0.9))
		# 自陣の範囲
		var area := PlacementGrid.area_polygon(cam, screen.edit_side)
		draw_colored_polygon(area, Color(0.02, 0.06, 0.14, 0.28 if showing else 0.14))
		_outline(area, Color(TsColors.ALLY, 0.55 if showing else 0.3), 2.0)
		# マスの状態：置けないマスは赤、ほかのユニットが占有しているマスは金（どれだけ場所を使ったかを読ませる）
		for cx in BattleGeometry.CELL_COLS:
			for cy in BattleGeometry.CELL_ROWS:
				var cell := Vector2i(cx, cy)
				var poly := PlacementGrid.cell_polygon(cam, cx, cy, screen.edit_side, 0.04)
				var st: StringName = screen.cell_state(cell, moving if dragging else -1)
				if st == &"tower":
					if showing:
						draw_colored_polygon(poly, Color(TsColors.ENEMY, 0.2))
				elif st == &"occupied":
					draw_colored_polygon(poly, Color(TsColors.GOLD, 0.32))
					_outline(poly, Color(TsColors.GOLD, 0.45), 1.0)
				elif showing:
					draw_colored_polygon(poly, Color(TsColors.ALLY, 0.08))
					_outline(poly, Color(TsColors.ALLY, 0.3), 1.0)
				else:
					_outline(poly, Color(TsColors.ALLY, 0.16), 1.0)
				var rej: float = screen.reject_alpha(cell)
				if rej > 0.0:
					draw_colored_polygon(poly, Color(TsColors.ENEMY, 0.5 * rej))
		# 置いたユニットの占有範囲（外形を金で囲む）
		for i in screen.placements.size():
			if i == moving and dragging:
				continue
			var p: Placement = screen.placements[i]
			var f: Vector2i = screen.fp(p.unit_id)
			_outline(PlacementGrid.footprint_polygon(cam, p.cx, p.cy, f.x, f.y, screen.edit_side, 0.06), Color(TsColors.GOLD, 0.85), 2.0)
		# マウスのホバー（ドラッグしていない・カードを選んでいないとき）
		if not dragging and not showing and screen.hover.x >= 0 and not screen.cursor_visible:
			var hi: int = screen.index_at(screen.hover)
			if hi >= 0:
				var hp: Placement = screen.placements[hi]
				var hf: Vector2i = screen.fp(hp.unit_id)
				_outline(PlacementGrid.footprint_polygon(cam, hp.cx, hp.cy, hf.x, hf.y, screen.edit_side), Color(TsColors.LIGHT, 0.9), 2.5)
			else:
				_outline(PlacementGrid.cell_polygon(cam, screen.hover.x, screen.hover.y, screen.edit_side), Color(TsColors.LIGHT, 0.9), 2.5)
		# 置く予定の占有範囲（w×h マスをすべて：置けるならシアン、1 マスでも不可なら赤）・射程・ゴースト
		if showing and gcell.x >= 0:
			var why: StringName = screen.cell_status(gcell, unit, moving)
			var ok: bool = why == &""
			var u: UnitDef = screen.data.unit(unit)
			var f2: Vector2i = screen.fp(unit)
			var col := TsColors.ALLY if ok else TsColors.ENEMY
			for c in BattleGeometry.footprint_cells(gcell.x, gcell.y, f2.x, f2.y):
				if c.x < BattleGeometry.CELL_COLS and c.y < BattleGeometry.CELL_ROWS:
					var bad: bool = screen.cell_state(c, moving) != &""
					draw_colored_polygon(PlacementGrid.cell_polygon(cam, c.x, c.y, screen.edit_side, 0.04), Color(TsColors.ENEMY if bad or not ok else TsColors.ALLY, 0.45 if bad else 0.3))
			var fpoly := PlacementGrid.footprint_polygon(cam, gcell.x, gcell.y, f2.x, f2.y, screen.edit_side)
			_outline(fpoly, col, 3.5)
			if screen.cursor_visible:
				_outline(PlacementGrid.footprint_polygon(cam, gcell.x, gcell.y, f2.x, f2.y, screen.edit_side, -0.12), Color(TsColors.GOLD, 0.6), 2.0)
			var center := PlacementGrid.footprint_world(gcell.x, gcell.y, f2.x, f2.y, screen.edit_side)
			if u:
				var rr := float(u.range + u.radius) / 1000.0
				if u.range > 0 and u.count == 1:
					var ring := PlacementGrid.ring_screen(cam, center, rr)
					draw_colored_polygon(ring, Color(col, 0.08))
					draw_polyline(ring, Color(RING_COLOR, 0.8 if ok else 0.4), 2.0, true)
				_ghost(cam, u, gcell, ok)
			var tag_pos := cam.unproject_position(center) + Vector2(0, 18 + 14 * f2.y)
			var tag := BattleView.txt("s06.lane.%d" % PlacementGrid.lane_of(gcell.x + f2.x / 2))
			if f2.x * f2.y > 1:
				tag += "　" + BattleView.txt("s06.footprint", [f2.x, f2.y])
			_text(tag_pos, tag, 18, Color(TsColors.LIGHT, 0.95))
		elif screen.cursor_visible:
			_outline(PlacementGrid.cell_polygon(cam, screen.cursor.x, screen.cursor.y, screen.edit_side), TsColors.LIGHT, 4.0)
		# 置けなかった理由
		if not screen.reason.is_empty():
			var rc: Vector2i = screen.reason["cell"]
			var rp := PlacementGrid.cell_screen(cam, rc.x, rc.y, screen.edit_side) + Vector2(0, -90)
			var a := clampf(float(screen.reason["t"]) / 0.3, 0.0, 1.0)
			_text(rp, str(screen.reason["text"]), 24, Color(1.0, 0.75, 0.8, a), true)

	## ユニットの立ち絵（スプライトシートの idle 1 コマ目）を半透明で。召喚組はスポーン位置に並べる。
	func _ghost(cam: Camera3D, u: UnitDef, cell: Vector2i, ok: bool) -> void:
		var tex: Texture2D = _sheet(u.id)
		if tex == null:
			return
		var region := Rect2(0, 0, 256, 256)
		for sub in u.count:
			var p := BattleGeometry.spawn_pos(screen.edit_side, cell.x, cell.y, u.footprint_w, u.footprint_h, sub, u.count)
			var w := PlacementGrid.world_of(p.x, p.y)
			var foot := cam.unproject_position(w)
			var ppm := PlacementGrid.px_per_m(cam, w)
			var hpx := ppm * (1.3 if u.count > 1 else 2.6)
			var rect := Rect2(foot.x - hpx / 2.0, foot.y - hpx * 0.95, hpx, hpx)
			draw_texture_rect_region(tex, rect, region, Color(1, 1, 1, 0.8) if ok else Color(1, 0.45, 0.5, 0.6))

	func _sheet(id: StringName) -> Texture2D:
		if not _sheets.has(id):
			var path := "res://assets/characters/%s/%s_front.png" % [id, id]
			_sheets[id] = load(path) if ResourceLoader.exists(path) else null
		return _sheets[id]

	func _outline(poly: PackedVector2Array, c: Color, w: float) -> void:
		var o := poly.duplicate()
		o.append(poly[0])
		draw_polyline(o, c, w, true)

	## 中央揃えの文字（縁取り付き）。plate = 暗い下地を敷く。
	func _text(center: Vector2, s: String, size: int, c: Color, plate: bool = false) -> void:
		var f := TsFonts.body_bold()
		var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var pos := Vector2(center.x - ts.x / 2.0, center.y - f.get_height(size) / 2.0 + f.get_ascent(size))
		if plate:
			draw_rect(Rect2(center.x - ts.x / 2.0 - 14, center.y - f.get_height(size) / 2.0 - 6, ts.x + 28, f.get_height(size) + 12), Color(0.08, 0.02, 0.05, 0.85 * c.a))
		draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.7 * c.a))
		draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


## 前ラウンドの相手の配置（相手の自陣を上下反転して、こちらから見た向きで小さく表示）。
class MiniMap extends Control:
	var screen: Node
	var placements: Array = []
	var _faces: Array[Control] = []

	func _ready() -> void:
		# 顔は丸い顔アイコン（TsKit.face）を子として重ねる（_draw でテクスチャを描くと白く抜ける）
		for p: Placement in placements:
			var f := TsKit.face(p.unit_id, 20)
			add_child(f)
			_faces.append(f)
		resized.connect(_place_faces)
		_place_faces()

	func _place_faces() -> void:
		var cs := minf(size.x / BattleGeometry.CELL_COLS, size.y / BattleGeometry.CELL_ROWS)
		var off := Vector2((size.x - cs * BattleGeometry.CELL_COLS) / 2.0, 0)
		for i in _faces.size():
			var p: Placement = placements[i]
			var u := GameDataProvider.data.unit(p.unit_id)
			var fw: int = u.footprint_w if u else 1
			var fh: int = u.footprint_h if u else 1
			var c := off + Vector2((p.cx + fw * 0.5) * cs, (p.cy + fh * 0.5) * cs)
			var d := cs * 1.5
			_faces[i].custom_minimum_size = Vector2(d, d)
			_faces[i].position = c - Vector2(d, d) / 2.0
			_faces[i].size = Vector2(d, d)

	func _draw() -> void:
		var cols := BattleGeometry.CELL_COLS
		var rows := BattleGeometry.CELL_ROWS
		var cs := minf(size.x / cols, size.y / rows)
		var off := Vector2((size.x - cs * cols) / 2.0, 0)
		draw_rect(Rect2(off, Vector2(cs * cols, cs * rows)), Color(TsColors.ENEMY, 0.08))
		for cx in cols:
			for cy in rows:
				# 相手の cy = 0（メイン側）を上に
				var r := Rect2(off + Vector2(cx * cs, cy * cs), Vector2(cs, cs)).grow(-1)
				if not BattleGeometry.cell_ok(cx, cy):
					draw_rect(r, Color(TsColors.ENEMY, 0.28))
				else:
					draw_rect(r, Color(1, 1, 1, 0.04))
		draw_rect(Rect2(off, Vector2(cs * cols, cs * rows)), Color(TsColors.ENEMY_SOFT, 0.5), false, 1.5)
		for p: Placement in placements:
			var u := GameDataProvider.data.unit(p.unit_id)
			var fw: int = u.footprint_w if u else 1
			var fh: int = u.footprint_h if u else 1
			draw_rect(Rect2(off + Vector2(p.cx * cs, p.cy * cs), Vector2(fw * cs, fh * cs)).grow(-1), Color(TsColors.ENEMY, 0.45))
			var c := off + Vector2((p.cx + fw * 0.5) * cs, (p.cy + fh * 0.5) * cs)
			draw_circle(c, cs * 0.85, TsColors.ENEMY)
