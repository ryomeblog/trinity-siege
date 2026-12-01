extends ScreenBase
## S13 トレーニング（自分で検証する場）。自分と敵のリーダー・デッキ・ラウンド（コスト）を選び、
## S06 で自分 → 敵の順に配置して、S07 で自動戦闘を見る。S08 の NEXT でここへ戻る（選択と配置は残る）。
## ランク・称号・履歴には残さない（MatchFlow.start_training）。

const U = preload("res://scenes/s01_home/ui_build.gd")
const CARD := Vector2(124, 164)

var btn_back: SlabButton
var btn_start: SlabButton
var _leaders: Array = [&"lumia", &"lumia"]
var _decks: Array = [[], []]
var _round: int = 1
var _cards: Array = [[], []]        # [side] -> Array[GameCard]（GameData.unit_order の順）
var _leader_btns: Array = [[], []]  # [side] -> Array[SlabButton]
var _round_btns: Array[SlabButton] = []
var _count_l: Array[Label] = []
var _prev_placements: Array = [[], []]


func _build() -> void:
	AudioBus.play_bgm(&"bgm_title")
	var d := U.data()
	_load_setup()
	var bg := U.image(self, "res://assets/ui/bg/bg_leader.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)
	var dim := U.rect(self, Color(0.02, 0.03, 0.06, 0.55))
	U.fill(dim)
	btn_back = U.header(self, "TRAINING", U.t("s13.title_jp"))
	btn_back.pressed.connect(_cancel)
	var note := U.label(self, U.t("s13.note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.8))
	U.pos_tl(note, 180, 140, 1600, 30)

	# 左＝自分、右＝敵
	for side in 2:
		var panel := TsKit.frame_panel(36)
		add_child(panel)
		if side == 0:
			U.pos_tl(panel, 72, 190, 870, 640)
		else:
			U.pos_tr(panel, 72, 190, 870, 640)
		var v := U.vbox(panel, 14)
		var col := TsColors.ALLY if side == 0 else TsColors.ENEMY_SOFT
		var head := U.hbox(v, 16)
		U.label(head, U.t("s13.side_%d" % side), TsFonts.jp_display(), 34, col)
		var cl := U.label(head, "", TsFonts.body_bold(), 20, Color(TsColors.TEXT, 0.8))
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_count_l.append(cl)
		# リーダー
		U.label(v, U.t("s13.leader"), TsFonts.body_bold(), 20, TsColors.GOLD)
		var lrow := U.hbox(v, 12)
		for lid: StringName in d.leader_order:
			var ld := d.leader(lid)
			if ld == null or not ld.enabled:
				continue
			var b := U.slab_row(lrow, &"dark", "", ld.name, 30, 22)
			b.custom_minimum_size = Vector2(220, 60)
			b.pressed.connect(_pick_leader.bind(side, lid))
			b.set_meta("leader", lid)
			_leader_btns[side].append(b)
		# デッキ（使えるユニットから 5 体）
		U.label(v, U.t("s13.deck"), TsFonts.body_bold(), 20, TsColors.GOLD)
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 6)
		v.add_child(grid)
		for uid: StringName in d.unit_order:
			var c := GameCard.new()
			c.compact = true
			c.custom_minimum_size = CARD
			grid.add_child(c)
			c.bind(uid, &"normal")
			c.pressed.connect(_toggle.bind(side, uid))
			_cards[side].append(c)

	# ラウンド（コスト）
	var rrow := U.hbox(self, 12)
	U.pos_bc(rrow, 0, 196, 1100, 70)
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	var rl := U.label(rrow, U.t("s13.round"), TsFonts.body_bold(), 22, TsColors.GOLD)
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for r in range(1, 6):
		var b := U.slab_row(rrow, &"dark", "", U.t("s13.round_item", [r, d.round_cost(r)]), 30, 20)
		b.custom_minimum_size = Vector2(150, 64)
		b.pressed.connect(_pick_round.bind(r))
		_round_btns.append(b)

	btn_start = U.slab_row(self, &"gold", "START", U.t("s13.start"), 54, 20)
	U.pos_br(btn_start, 72, 60, 520, 104)
	btn_start.pressed.connect(_start)

	_link_focus()
	initial_focus = btn_start
	_refresh()
	U.hint_bar(self, [["a", U.t("hint.accept")], ["b", U.t("hint.back")]])


## 前回のトレーニングの選択があれば引き継ぐ。なければ自分のリーダー・デッキを両側に。
func _load_setup() -> void:
	var flow: Variant = App.match_state.get("flow")
	if flow is MatchFlow and (flow as MatchFlow).mode == &"training" and not (flow as MatchFlow).train_setup.is_empty():
		var st: Dictionary = (flow as MatchFlow).train_setup
		_leaders = [StringName(str(st["leaders"][0])), StringName(str(st["leaders"][1]))]
		_decks = [(st["decks"][0] as Array).map(func(x: Variant) -> StringName: return StringName(str(x))),
			(st["decks"][1] as Array).map(func(x: Variant) -> StringName: return StringName(str(x)))]
		_round = int(st.get("round", 1))
		_prev_placements = (flow as MatchFlow).train_placements.duplicate()
		return
	var lid := StringName(str(SaveData.d.get("leaderId", "lumia")))
	var deck: Array = SaveData.deck()
	if deck.size() != 5:
		deck = U.data().unit_order.slice(0, 5)
	_leaders = [lid, lid]
	_decks = [deck.duplicate(), deck.duplicate()]


func _allowed(side: int, uid: StringName) -> bool:
	var ld := U.data().leader(_leaders[side])
	return ld != null and ld.allowed_unit_ids.has(uid)


func _pick_leader(side: int, lid: StringName) -> void:
	AudioBus.play_se(&"ui_card_select")
	_leaders[side] = lid
	_decks[side] = (_decks[side] as Array).filter(func(u: StringName) -> bool: return _allowed(side, u))
	_refresh()


func _toggle(side: int, uid: StringName) -> void:
	var deck: Array = _decks[side]
	if deck.has(uid):
		deck.erase(uid)
		AudioBus.play_se(&"ui_cancel")
	elif deck.size() >= 5 or not _allowed(side, uid):
		AudioBus.play_se(&"ui_denied")
		return
	else:
		deck.append(uid)
		AudioBus.play_se(&"ui_card_select")
	_refresh()


func _pick_round(r: int) -> void:
	AudioBus.play_se(&"ui_card_select")
	_round = r
	_refresh()


func _refresh() -> void:
	for side in 2:
		for c: GameCard in _cards[side]:
			var on: bool = (_decks[side] as Array).has(c.unit_id)
			c.adopted = on
			c.disabled = not _allowed(side, c.unit_id)
			c.state = &"on" if on else &"normal"
			c.queue_redraw()
		for b: SlabButton in _leader_btns[side]:
			b.variant = &"gold" if b.get_meta("leader") == _leaders[side] else &"dark"
			b.queue_redraw()
		_count_l[side].text = U.t("s13.count", [(_decks[side] as Array).size()])
	for i in _round_btns.size():
		_round_btns[i].variant = &"gold" if i + 1 == _round else &"dark"
		_round_btns[i].queue_redraw()
	btn_start.disabled = not _ready_to_start()


func _ready_to_start() -> bool:
	return (_decks[0] as Array).size() == 5 and (_decks[1] as Array).size() == 5


func _start() -> void:
	if not _ready_to_start():
		AudioBus.play_se(&"ui_denied")
		Toast.show_message(U.t("s13.need_five"))
		return
	AudioBus.play_se(&"ui_confirm")
	var flow := MatchFlow.start_training({"leaders": [String(_leaders[0]), String(_leaders[1])],
		"decks": [(_decks[0] as Array).map(func(u: StringName) -> String: return String(u)), (_decks[1] as Array).map(func(u: StringName) -> String: return String(u))],
		"round": _round})
	flow.train_placements = _prev_placements.duplicate()
	App.goto(&"s06")


func _primary() -> void:
	_start()


func _cancel() -> void:
	AudioBus.play_se(&"ui_cancel")
	App.match_state.erase("flow")
	App.home()


## フォーカス：上から 戻る → 自分（リーダー・デッキ）／敵 → ラウンド → START。
func _link_focus() -> void:
	var cards0: Array = _cards[0]
	var cards1: Array = _cards[1]
	var row: Array = []
	row.append_array(cards0)
	row.append_array(cards1)
	U.chain_h(row)
	var lead: Array = []
	lead.append_array(_leader_btns[0])
	lead.append_array(_leader_btns[1])
	U.chain_h(lead)
	U.chain_h(_round_btns)
	for b: SlabButton in lead:
		b.focus_neighbor_top = b.get_path_to(btn_back)
		b.focus_neighbor_bottom = b.get_path_to(cards0[0] if (_leader_btns[0] as Array).has(b) else cards1[0])
	for c: GameCard in row:
		c.focus_neighbor_top = c.get_path_to(lead[0] if cards0.has(c) else lead[lead.size() - 1])
		c.focus_neighbor_bottom = c.get_path_to(_round_btns[0] if cards0.has(c) else _round_btns[_round_btns.size() - 1])
	for b: SlabButton in _round_btns:
		b.focus_neighbor_top = b.get_path_to(cards0[0])
		b.focus_neighbor_bottom = b.get_path_to(btn_start)
	_round_btns[_round_btns.size() - 1].focus_neighbor_right = _round_btns[_round_btns.size() - 1].get_path_to(btn_start)
	btn_start.focus_neighbor_top = btn_start.get_path_to(_round_btns[_round_btns.size() - 1])
	btn_start.focus_neighbor_left = btn_start.get_path_to(_round_btns[_round_btns.size() - 1])
	btn_back.focus_neighbor_bottom = btn_back.get_path_to(lead[0])
