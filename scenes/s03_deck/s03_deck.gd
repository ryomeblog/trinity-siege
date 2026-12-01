extends ScreenBase
## S03 デッキ編成（UI_SPEC S03、DESIGN_REVIEW_CR §3「デッキ編成」「ユニット詳細欄」）。
## 上の大きな 5 枠 = デッキ（= 配置画面 S06 の手札の並び）。下の帯 = 手持ちのカード（一度に 8 枚。それ以上は横にスクロール）。
## マウス：カードをクリックで採用／解除（満枠なら入れ替え先の枠を選ぶ）。ドラッグ＆ドロップ：帯 → 枠で採用・入れ替え、
##   枠 → 枠で並べ替え、枠 → デッキの外（帯など）で外す。ホイールで帯をスクロール。
## パッド：十字＝カード／枠の移動（フォーカスで詳細を表示。帯はフォーカスに合わせてスクロール）、LB/RB＝帯を 8 枚ずつ送る、
##   A＝採用（満枠なら入れ替え先の枠へ）、X＝外す、枠で A＝並べ替えの開始／入れ替え先の決定、B＝取り消し（なければ戻る）。

const U = preload("res://scenes/s01_home/ui_build.gd")
const DECK_SIZE := 5
const SLOT := Vector2(196, 262)       # デッキの枠（大）
const CARD := Vector2(110, 146)       # 帯のカード（小）
const STRIP_VISIBLE := 8
const DRAG_START := 8.0

var btn_back: SlabButton
var btn_save: SlabButton
var cards: Array[GameCard] = []
var unit_ids: Array[StringName] = []
var picked: Array[StringName] = []      # 採用順 = 手札順
var saved: Array[StringName] = []
var detail_box: VBoxContainer
var count_label: Label
var mode_label: Label
var slots: Array[GameCard] = []
var shown: StringName = &""
## 入れ替え待ち：満枠で未採用のカードを選んだ（&"" でなし）
var swap_from: StringName = &""
## 並べ替え待ち：枠を選んだ（−1 でなし）
var move_from: int = -1
var drag: Dictionary = {}
var _drag_layer: Control
var _bar: Control                      # デッキの範囲（ここから外へ出すと外す）
var _strip: ScrollContainer


var _return_to: StringName = &""   # 保存後に戻る画面（S11・S05 から）。空ならホーム
var _train_side: int = -1   # トレーニング（S13）から：その陣営のデッキを編集する（自分のデッキは変えない）

func _build() -> void:
	AudioBus.play_bgm(&"bgm_deck")
	var d := U.data()
	_train_side = int(App.params.get("training_side", -1))
	_return_to = StringName(str(App.params.get("return_to", "")))
	var lead_id := str(SaveData.d.get("leaderId", "lumia"))
	var src: Array = SaveData.d.get("deck", [])
	if _train_side >= 0:
		var st := MatchFlow.training_state()
		lead_id = str(st["leaders"][_train_side])
		src = st["decks"][_train_side]
	var ld := d.leader(StringName(lead_id))
	unit_ids = ld.allowed_unit_ids.duplicate() if ld else d.unit_order.duplicate()
	for u in src:
		if unit_ids.has(StringName(u)) and not picked.has(StringName(u)) and picked.size() < DECK_SIZE:
			picked.append(StringName(u))
	saved = picked.duplicate()

	var bg := U.image(self, "res://assets/ui/bg/bg_deck.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)
	btn_back = U.header(self, "DECK", U.t("s13.edit_deck_%d" % _train_side) if _train_side >= 0 else U.t("s03.title_jp"))
	btn_back.pressed.connect(_cancel)

	# デッキ（上・大きな 5 枠）
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	U.pos_tl(_bar, 72, 220, 1060, 380)
	var dh := U.hbox(_bar, 16)
	U.pos_tl(dh, 6, 0, 1050, 40)
	U.lbl(dh, "DECK")
	count_label = U.label(dh, "", U.en(), 30)
	U.label(dh, U.t("s03.hand_order"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.75)).size_flags_vertical = Control.SIZE_SHRINK_END
	for i in DECK_SIZE:
		var sl := GameCard.new()
		_bar.add_child(sl)
		U.pos_tl(sl, i * (SLOT.x + 22), 56, SLOT.x, SLOT.y)
		sl.button_mask = 0
		sl.pressed.connect(func() -> void: _gui_activate(sl))
		sl.gui_input.connect(_on_slot_input.bind(i))
		sl.focus_entered.connect(_on_slot_focus.bind(i))
		slots.append(sl)
	mode_label = U.label(_bar, "", TsFonts.body_bold(), 20, TsColors.LIGHT)
	mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	U.pos_tl(mode_label, 6, 56 + SLOT.y + 16, 1050, 40)

	# 手持ちのカード（下の帯。一度に 8 枚、それ以上は横スクロール）
	var sh := U.hbox(self, 16)
	U.pos_bl(sh, 78, 26 + CARD.y + 40, 900, 40)
	U.lbl(sh, "CARDS")
	U.label(sh, U.t("s03.pickup_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7)).size_flags_vertical = Control.SIZE_SHRINK_END
	_strip = ScrollContainer.new()
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip.follow_focus = true
	add_child(_strip)
	U.pos_bl(_strip, 72, 26, STRIP_VISIBLE * (CARD.x + 22) + 12, CARD.y + 30)
	_strip.gui_input.connect(_on_strip_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_strip.add_child(row)
	var lead := Control.new()
	lead.custom_minimum_size = Vector2(4, CARD.y + 16)
	row.add_child(lead)
	for i in unit_ids.size():
		var cv := GameCard.new()
		cv.compact = true
		cv.custom_minimum_size = CARD + Vector2(0, 12)
		cv.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(cv)
		cv.button_mask = 0
		cv.pressed.connect(func() -> void: _gui_activate(cv))
		cv.gui_input.connect(_on_card_input.bind(i))
		cv.mouse_entered.connect(_show_detail.bind(unit_ids[i]))
		cv.focus_entered.connect(_on_card_focus.bind(i))
		cards.append(cv)

	# 詳細パネル（右）
	detail_box = UnitDetail.scroll_box(UnitDetail.right_panel(self))

	btn_save = U.slab_row(self, &"gold", "SAVE", U.t("s03.save_jp"), 48, 22)
	U.pos_br(btn_save, 60, 60, 520, 104)
	btn_save.pressed.connect(_save)

	_drag_layer = Control.new()
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drag_layer)
	U.fill(_drag_layer)

	# フォーカス：上の 5 枠（左右）⇔ 下の帯（左右。右端で SAVE）
	for i in DECK_SIZE:
		var down_card: Control = cards[mini(i, cards.size() - 1)]
		U.nb(slots[i], slots[i - 1] if i > 0 else null, btn_back, slots[i + 1] if i + 1 < DECK_SIZE else btn_save, down_card)
	for i in cards.size():
		var up_slot: Control = slots[mini(i, DECK_SIZE - 1)]
		U.nb(cards[i], cards[i - 1] if i > 0 else null, up_slot, cards[i + 1] if i + 1 < cards.size() else btn_save, null)
	U.nb(btn_save, cards[cards.size() - 1], slots[DECK_SIZE - 1], null, null)
	U.nb(btn_back, null, null, slots[0], slots[0])
	initial_focus = cards[0]

	_refresh()
	_show_detail(picked[0] if not picked.is_empty() else unit_ids[0])
	U.hint_bar(self, [["a", U.t("s03.hint_pick")], ["x", U.t("s03.hint_remove")], ["b", U.t("hint.back")]])


# ---------------------------------------------------------------- 状態

func _refresh() -> void:
	var full := picked.size() == DECK_SIZE
	for i in cards.size():
		var uid := unit_ids[i]
		var n := picked.find(uid) + 1
		cards[i].adopted = n > 0
		var st: StringName = &"on" if uid == shown or uid == swap_from else &"normal"
		cards[i].bind(uid, st)
	count_label.text = "%d / %d" % [picked.size(), DECK_SIZE]
	for i in slots.size():
		var id: StringName = picked[i] if i < picked.size() else &""
		var st: StringName = &"on" if (swap_from != &"" or i == move_from) else &"normal"
		slots[i].bind(id, st)
	var dirty := picked != saved
	btn_save.disabled = not full or not dirty
	_set_save_label(U.t("s03.save_jp") if dirty or not full else U.t("s03.saved_jp"))
	if swap_from != &"":
		mode_label.text = U.t("s03.swap_pick", [_short(swap_from)])
	elif move_from >= 0:
		mode_label.text = U.t("s03.move_pick")
	elif not full:
		mode_label.text = U.t("s03.need_more", [DECK_SIZE - picked.size()])
	else:
		mode_label.text = ""


func _set_save_label(s: String) -> void:
	# slab_row の日本語ラベル（2 つ目の Label）を差し替える
	var labels: Array = btn_save.find_children("*", "Label", true, false)
	if labels.size() >= 2:
		(labels[1] as Label).text = s


func _short(uid: StringName) -> String:
	var d := U.data()
	var u := d.unit(uid)
	return u.name if u else str(d.cards.get(uid, {}).get("name", String(uid)))


## 採用（満枠なら入れ替え待ちに入る）。
func _adopt(uid: StringName) -> void:
	if picked.has(uid):
		return
	if picked.size() < DECK_SIZE:
		picked.append(uid)
		AudioBus.play_se(&"ui_card_select")
		_cancel_modes()
	else:
		swap_from = uid
		move_from = -1
		AudioBus.play_se(&"ui_hover")
		if InputHints.is_pad:
			slots[0].grab_focus()
	_refresh()
	_show_detail(uid)


func _remove(uid: StringName) -> void:
	if not picked.has(uid):
		return
	picked.erase(uid)
	AudioBus.play_se(&"ui_remove")
	_cancel_modes()
	_refresh()


## マウスのクリック：採用 ↔ 解除。
func _toggle(uid: StringName) -> void:
	if picked.has(uid):
		_remove(uid)
	else:
		_adopt(uid)


## 枠 i に uid を入れる（入っていたカードは外れる。uid が別の枠にあれば入れ替え）。
func _put(i: int, uid: StringName) -> void:
	var at := picked.find(uid)
	if i >= picked.size():
		if at < 0 and picked.size() < DECK_SIZE:
			picked.append(uid)
		elif at >= 0:
			picked.remove_at(at)
			picked.append(uid)
	elif at >= 0:
		var tmp := picked[i]
		picked[i] = uid
		picked[at] = tmp
	else:
		picked[i] = uid
	AudioBus.play_se(&"ui_place")
	_cancel_modes()
	_refresh()
	_show_detail(uid)


func _cancel_modes() -> void:
	swap_from = &""
	move_from = -1


## 帯：ホイールで横にスクロール。
func _on_strip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var step := int(CARD.x + 22)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_LEFT:
			_strip.scroll_horizontal -= step
			_strip.accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
			_strip.scroll_horizontal += step
			_strip.accept_event()


## LB/RB：帯を 8 枚ずつ送る（フォーカスも移す）。
func _tab(dir: int) -> void:
	var f := get_viewport().gui_get_focus_owner()
	var ci := cards.find(f)
	var ni := clampi((ci if ci >= 0 else 0) + dir * STRIP_VISIBLE, 0, cards.size() - 1)
	cards[ni].grab_focus()
	AudioBus.play_se(&"ui_hover")


func _on_card_focus(i: int) -> void:
	_show_detail(unit_ids[i])
	_refresh()


func _on_slot_focus(i: int) -> void:
	if i < picked.size():
		_show_detail(picked[i])


# ---------------------------------------------------------------- 入力（パッド・キー）

func _primary() -> void:
	_save()


func _gui_activate(c: Control) -> bool:
	var ci := cards.find(c)
	if ci >= 0:
		var uid := unit_ids[ci]
		if picked.has(uid):
			AudioBus.play_se(&"ui_denied")
			Toast.show_message(U.t("s03.x_to_remove"))
		else:
			_adopt(uid)
		return true
	var si := slots.find(c)
	if si >= 0:
		if swap_from != &"":
			_put(si, swap_from)
			cards[unit_ids.find(picked[si])].grab_focus()
		elif move_from >= 0:
			if move_from < picked.size():
				_put(si, picked[move_from])
		elif si < picked.size():
			move_from = si
			AudioBus.play_se(&"ui_card_select")
			_refresh()
		return true
	return false


func _secondary() -> void:
	var f := get_viewport().gui_get_focus_owner()
	var ci := cards.find(f)
	if ci >= 0:
		_remove(unit_ids[ci])
		return
	var si := slots.find(f)
	if si >= 0 and si < picked.size():
		_remove(picked[si])


func _cancel() -> void:
	if swap_from != &"" or move_from >= 0:
		_cancel_modes()
		AudioBus.play_se(&"ui_cancel")
		_refresh()
		return
	super._cancel()


func _save() -> void:
	if picked.size() != DECK_SIZE:
		AudioBus.play_se(&"ui_denied")
		return
	AudioBus.play_se(&"ui_confirm")
	if _train_side >= 0:
		MatchFlow.training_state()["decks"][_train_side] = picked.map(func(s: StringName) -> String: return String(s))
		saved = picked.duplicate()
		App.back()
		return
	SaveData.d["deck"] = picked.map(func(s: StringName) -> String: return String(s))
	SaveData.save()
	saved = picked.duplicate()
	_refresh()
	if _return_to != &"":
		App.back_to(_return_to)
		return
	App.home()


# ---------------------------------------------------------------- マウス・ドラッグ＆ドロップ

func _on_card_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		drag = {"from": &"card", "index": i, "unit": unit_ids[i], "start": get_global_mouse_position(), "active": false}
		accept_event()


func _on_slot_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and i < picked.size():
			_remove(picked[i])
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if swap_from != &"":
				_put(i, swap_from)
			elif i < picked.size():
				drag = {"from": &"slot", "index": i, "unit": picked[i], "start": get_global_mouse_position(), "active": false}
			accept_event()


func _input(event: InputEvent) -> void:
	super._input(event)
	if drag.is_empty():
		return
	if event is InputEventMouseMotion:
		var pos := get_global_mouse_position()
		if not drag["active"] and pos.distance_to(drag["start"]) >= DRAG_START:
			_begin_drag()
		if drag["active"]:
			var c: GameCard = drag["card"]
			c.global_position = pos - c.size / 2.0
			var hs := _slot_at(pos)
			for k in slots.size():
				slots[k].state = &"on" if k == hs else &"normal"
				slots[k].queue_redraw()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		var d := drag
		drag = {}
		if not d["active"]:
			if d["from"] == &"card":
				_toggle(d["unit"])
			return
		_drop(d, get_global_mouse_position())


func _begin_drag() -> void:
	drag["active"] = true
	var c := GameCard.new()
	c.compact = true
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size = CARD * 1.25
	_drag_layer.add_child(c)
	c.bind(drag["unit"], &"on")
	drag["card"] = c
	AudioBus.play_se(&"ui_card_select")
	_show_detail(drag["unit"])


func _slot_at(pos: Vector2) -> int:
	for k in slots.size():
		if slots[k].get_global_rect().grow(10).has_point(pos):
			return k
	return -1


func _over_bar(pos: Vector2) -> bool:
	return _bar.get_global_rect().has_point(pos)


func _drop(d: Dictionary, pos: Vector2) -> void:
	var c: GameCard = d["card"]
	var k := _slot_at(pos)
	var uid: StringName = d["unit"]
	if k >= 0:
		_put(k, uid)
		c.queue_free()
		return
	if d["from"] == &"card" and _over_bar(pos) and picked.size() < DECK_SIZE:
		_put(picked.size(), uid)
		c.queue_free()
		return
	if d["from"] == &"slot" and not _over_bar(pos):
		_remove(uid)
		var tw := c.create_tween()
		tw.tween_property(c, "modulate:a", 0.0, 0.15)
		tw.tween_callback(c.queue_free)
		return
	# 元へ戻る
	var target: Control = cards[unit_ids.find(uid)] if d["from"] == &"card" else slots[int(d["index"])]
	AudioBus.play_se(&"ui_cancel")
	var tw2 := c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_property(c, "global_position", target.global_position + (target.size - c.size) / 2.0, 0.2)
	tw2.tween_property(c, "modulate:a", 0.0, 0.08)
	tw2.tween_callback(c.queue_free)
	_refresh()


# ---------------------------------------------------------------- 詳細欄

func _show_detail(uid: StringName) -> void:
	if uid == shown:
		return
	shown = uid
	for c in detail_box.get_children():
		detail_box.remove_child(c)
		c.queue_free()
	UnitDetail.build(detail_box, uid)
	(detail_box.get_parent() as ScrollContainer).scroll_vertical = 0
	if is_inside_tree():
		_refresh()
