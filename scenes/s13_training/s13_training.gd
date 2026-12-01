extends ScreenBase
## S13 トレーニング（自分で検証する場）。VS 画面（S05）と同じ構図：左＝自分、右＝敵のリーダーとデッキ。
## リーダー（立ち絵・名前）を押すと S02、デッキを押すと S03 でその陣営だけを編集する（自分のリーダー・デッキの設定は変えない）。
## START で S06（左の手札を自分／敵で切り替えて両方を配置、コスト制限なし）→ S07 戦闘 → S08 の NEXT でここへ戻る。
## ランク・称号・履歴には残さない（MatchFlow.start_training）。選択は App.match_state["training"]。

const U = preload("res://scenes/s01_home/ui_build.gd")
const CARD := Vector2(126, 167)
const BAND_W := 760.0
const BAND_H := 250.0

var btn_back: SlabButton
var btn_start: SlabButton
var _state: Dictionary
var _leader_btns: Array[SlabButton] = []
var _cards: Array = [[], []]       # [side] -> Array[GameCard]
var _rows: Array[HBoxContainer] = []
var _warn: Array[Label] = []


func _build() -> void:
	AudioBus.play_bgm(&"bgm_vs")
	_state = MatchFlow.training_state()
	# S08 から戻ったとき：直前の配置を引き継ぐ
	var flow: Variant = App.match_state.get("flow")
	if flow is MatchFlow and (flow as MatchFlow).mode == &"training":
		_state["placements"] = (flow as MatchFlow).train_placements.duplicate()

	var bgc := U.image(self, "res://assets/ui/bg/bg_vs.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bgc)

	# 立ち絵（押すとリーダー選択）
	for side in 2:
		var lid := StringName(str(_state["leaders"][side]))
		var path := U.leader_asset(lid, "pose_vs")
		var w := U.aspect_w(path, 960)
		var art := U.image(self, path)
		if side == 0:
			U.pos_bl(art, 40, 0, w, 960)
		else:
			U.pos_br(art, 40, 0, w, 960)
			art.flip_h = true
			art.modulate = Color(0.78, 0.7, 0.72)
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_child(hit)
		if side == 0:
			U.pos_bl(hit, 40 + w * 0.2, 300, w * 0.6, 600)
		else:
			U.pos_br(hit, 40 + w * 0.2, 300, w * 0.6, 600)
		hit.pressed.connect(_edit_leader.bind(side))

	var vs := U.label(self, "VS", U.en(), 300, TsColors.LIGHT)
	U.glow(vs, Color(TsColors.GOLD, 0.6), 30)
	U.pos_mid(vs, 740, -30, 460, 460)
	vs.pivot_offset = Vector2(230, 230)
	vs.rotation_degrees = -8.0

	var title := U.label(self, U.t("s13.title_jp"), U.spaced(TsFonts.jp_display(), 8), 28, TsColors.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.glow(title, Color(0, 0, 0, 0.85), 10)
	U.pos_tc(title, 0, 36, 600, 44)

	# 上：陣営とリーダー（押すとリーダー選択）
	var d := U.data()
	for side in 2:
		var col := TsColors.ALLY if side == 0 else TsColors.ENEMY_SOFT
		var box := U.vbox(self, 4)
		if side == 0:
			U.pos_tl(box, 72, 60, 640, 180)
		else:
			U.pos_tr(box, 72, 60, 640, 180)
		var sl := U.label(box, U.t("s13.side_%d" % side), TsFonts.jp_display(), 30, col)
		var lid2 := StringName(str(_state["leaders"][side]))
		var lb := SlabButton.new()
		lb.variant = &"dark"
		lb.title_jp = d.leader(lid2).name if d.leader(lid2) else String(lid2)
		lb.jp_size = 34
		lb.custom_minimum_size = Vector2(360, 76)
		lb.pressed.connect(_edit_leader.bind(side))
		box.add_child(lb)
		var hint := U.label(box, U.t("s13.leader_hint"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.85))
		if side == 1:
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lb.size_flags_horizontal = Control.SIZE_SHRINK_END
		else:
			lb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_leader_btns.append(lb)

	# 下：デッキ（押すとデッキ編成）
	for side in 2:
		_rows.append(_deck_band(side))
		_fill_row(side)

	btn_back = U.slab_row(self, &"dark", "", U.t("common.back"), 46, 20, "res://assets/ui/icons/back.svg")
	U.pos_bl(btn_back, 72, 64, 220, 84)
	btn_back.pressed.connect(_cancel)
	btn_start = U.slab_row(self, &"gold", "START", U.t("s13.start"), 60, 20)
	U.pos_br(btn_start, 72, 56, 620, 116)
	btn_start.pressed.connect(_start)
	btn_start.disabled = not _ready_to_start()

	_link_focus()
	initial_focus = btn_start
	U.hint_bar(self, [["a", U.t("hint.accept")], ["b", U.t("hint.back")]])


## 帯（暗い板＋上辺の色線）・見出し・カードの列。押すとその陣営のデッキ編成へ。
func _deck_band(side: int) -> HBoxContainer:
	var enemy := side == 1
	var col := TsColors.ENEMY_SOFT if enemy else TsColors.ALLY
	var band_pc := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.03, 0.06, 0.88) if enemy else Color(0.03, 0.05, 0.09, 0.88)
	bsb.border_color = col
	bsb.border_width_top = 3
	bsb.content_margin_left = 24
	bsb.content_margin_right = 24
	bsb.content_margin_top = 12
	bsb.content_margin_bottom = 14
	band_pc.add_theme_stylebox_override("panel", bsb)
	band_pc.mouse_filter = Control.MOUSE_FILTER_STOP
	band_pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	band_pc.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_edit_deck(side))
	add_child(band_pc)
	if enemy:
		U.pos_br(band_pc, 0, 196, BAND_W, BAND_H)
	else:
		U.pos_bl(band_pc, 0, 196, BAND_W, BAND_H)
	var rd := U.vbox(band_pc, 8)
	var rh := U.hbox(rd, 16)
	if enemy:
		rh.alignment = BoxContainer.ALIGNMENT_END
	var hl := U.label(rh, U.t("s13.deck_%d" % side), TsFonts.body_bold(), 24, col)
	var hint := U.label(rh, U.t("s13.deck_hint"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.85))
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var w := U.label(rh, "", TsFonts.body_bold(), 18, TsColors.ENEMY_SOFT)
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_warn.append(w)
	if enemy:
		rh.move_child(hl, rh.get_child_count() - 1)
	var row := U.hbox(rd, 12)
	row.alignment = BoxContainer.ALIGNMENT_END if enemy else BoxContainer.ALIGNMENT_BEGIN
	row.custom_minimum_size = Vector2(0, CARD.y)
	return row


func _fill_row(side: int) -> void:
	var row: HBoxContainer = _rows[side]
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	_cards[side] = []
	for u: Variant in _state["decks"][side]:
		var cv := GameCard.new()
		cv.compact = true
		cv.custom_minimum_size = CARD
		row.add_child(cv)
		cv.bind(StringName(str(u)), &"normal")
		cv.focus_mode = Control.FOCUS_ALL
		cv.pressed.connect(_edit_deck.bind(side))
		_cards[side].append(cv)
	var n: int = (_state["decks"][side] as Array).size()
	_warn[side].text = "" if _deck_ok(side) else U.t("s13.need_five_side", [n])


func _deck_ok(side: int) -> bool:
	var deck: Array = _state["decks"][side]
	var ld := U.data().leader(StringName(str(_state["leaders"][side])))
	if deck.size() != 5 or ld == null:
		return false
	for u: Variant in deck:
		if not ld.allowed_unit_ids.has(StringName(str(u))):
			return false
	return true


func _ready_to_start() -> bool:
	return _deck_ok(0) and _deck_ok(1)


func _edit_leader(side: int) -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s02", {"training_side": side})


func _edit_deck(side: int) -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s03", {"training_side": side})


func _start() -> void:
	if not _ready_to_start():
		AudioBus.play_se(&"ui_denied")
		Toast.show_message(U.t("s13.need_five"))
		return
	AudioBus.play_se(&"ui_confirm")
	var flow := MatchFlow.start_training(_state)
	var pl: Array = _state.get("placements", [[], []])
	flow.train_placements = [(pl[0] as Array).duplicate(), (pl[1] as Array).duplicate()]
	App.goto(&"s06")


func _primary() -> void:
	_start()


func _cancel() -> void:
	AudioBus.play_se(&"ui_cancel")
	App.match_state = {}
	App.home()


## フォーカス：上でリーダー（左右）、中でデッキのカード（左右に一列）、下で 戻る・START。
func _link_focus() -> void:
	U.chain_h(_leader_btns)
	var cards: Array = []
	cards.append_array(_cards[0])
	cards.append_array(_cards[1])
	U.chain_h([btn_back, btn_start])
	if not cards.is_empty():
		U.chain_h(cards)
	for i in 2:
		var lb: SlabButton = _leader_btns[i]
		var row: Array = _cards[i]
		var first: Control = row[0] if not row.is_empty() else (btn_back if i == 0 else btn_start)
		lb.focus_neighbor_bottom = lb.get_path_to(first)
		for c: GameCard in row:
			c.focus_neighbor_top = c.get_path_to(lb)
			c.focus_neighbor_bottom = c.get_path_to(btn_back if i == 0 else btn_start)
	var r0: Array = _cards[0]
	var r1: Array = _cards[1]
	btn_back.focus_neighbor_top = btn_back.get_path_to(r0[0] if not r0.is_empty() else _leader_btns[0])
	btn_start.focus_neighbor_top = btn_start.get_path_to(r1[r1.size() - 1] if not r1.is_empty() else _leader_btns[1])
