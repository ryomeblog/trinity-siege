extends ScreenBase
## S10 設定（UI_SPEC S10 / wireframes #s10）。項目は Settings.set_value で即時反映・自動保存。
## LB/RB（Q/E）＝カテゴリ、上下＝項目、左右＝値の変更。

const U = preload("res://scenes/s01_home/ui_build.gd")
const NAME_MAX := 12

## カテゴリ：[英字, 和文キー, アイコン]
const TABS := [
	["SOUND", "s10.tab.sound", "sound"],
	["DISPLAY", "s10.tab.display", "settings"],
	["EFFECTS", "s10.tab.effects", "challenge"],
	["GAME", "s10.tab.game", "speed"],
	["ACCOUNT", "s10.tab.account", "deck"],
]

var btn_back: SlabButton
var btn_reset: SlabButton
var tab_buttons: Array[SlabButton] = []
var tab := 0
var content: VBoxContainer
var items: Array[Control] = []
var _last_row: RowLine


func _build() -> void:
	AudioBus.play_bgm(&"bgm_deck")
	var bg := U.image(self, "res://assets/ui/bg/bg_settings.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)
	btn_back = U.header(self, "SETTINGS", U.t("s10.title_jp"))
	btn_back.pressed.connect(_cancel)

	var cats := U.vbox(self, 10)
	U.pos_tl(cats, 0, 200, 470, 460)
	for i in TABS.size():
		var b := TabButton.new()
		b.custom_minimum_size = Vector2(470, 84)
		cats.add_child(b)
		b.setup(TABS[i][0], U.t(TABS[i][1]), "res://assets/ui/icons/%s.svg" % TABS[i][2])
		b.pressed.connect(_set_tab.bind(i))
		tab_buttons.append(b)

	content = U.vbox(self, 0)
	content.anchor_right = 1.0
	content.offset_left = 570
	content.offset_right = -72
	content.offset_top = 190
	content.offset_bottom = 900

	btn_reset = U.slab_row(self, &"dark", "", U.t("s10.reset"), 46, 18)
	U.pos_br(btn_reset, 72, 56, 260, 80)
	btn_reset.pressed.connect(_reset)

	_set_tab(0)
	U.hint_bar(self, [["lb", ""], ["rb", U.t("s10.hint_tab")], ["dpad", U.t("s10.hint_change")], ["b", U.t("hint.back")]])


func _set_tab(i: int) -> void:
	tab = posmod(i, TABS.size())
	for k in tab_buttons.size():
		tab_buttons[k].variant = &"gold" if k == tab else &"dark"
		tab_buttons[k].on = k == tab
	_build_rows()
	if is_inside_tree() and not items.is_empty():
		items[0].grab_focus()


func _build_rows() -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	items.clear()
	var hl := U.lbl(content, TABS[tab][0])
	hl.custom_minimum_size = Vector2(0, 40)
	match tab:
		0:
			_slider("master", "s10.master")
			_slider("bgm", "s10.bgm")
			_slider("se", "s10.se")
			_choice("muteInactive", "s10.mute_inactive", [[true, "s10.mute"], [false, "s10.play"]])
		1:
			_choice("windowMode", "s10.window_mode", [["fullscreen", "s10.fullscreen"], ["windowed", "s10.windowed"]])
			_choice("windowSize", "s10.window_size", [[[1280, 720], "1280×720"], [[1280, 800], "1280×800"], [[1600, 900], "1600×900"], [[1920, 1080], "1920×1080"]])
			_choice("vsync", "s10.vsync", [[true, "s10.on"], [false, "s10.off"]])
			_choice("fpsCap", "s10.fps_cap", [[30, "30"], [60, "60"], [120, "120"], [144, "144"], [0, "s10.unlimited"]])
		2:
			_choice("quality", "s10.quality", [["high", "s10.q_high"], ["standard", "s10.q_standard"], ["low", "s10.q_low"]])
			_choice("cutin", "s10.cutin", [[true, "s10.on"], [false, "s10.off"]])
			_choice("shake", "s10.shake", [["on", "s10.on"], ["weak", "s10.weak"], ["off", "s10.off"]])
			_choice("damageNumbers", "s10.damage_numbers", [[true, "s10.on"], [false, "s10.off"]])
			var rn := U.label(content, U.t("s10.reduce_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.8))
			rn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rn.custom_minimum_size = Vector2(0, 70)
			rn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		3:
			_choice("defaultSpeed", "s10.default_speed", [[1, "1×"], [2, "2×"], [4, "4×"]])
			_cache_row()
		4:
			_name_row()
	# フォーカス：上下で項目、先頭の上は戻る、末尾の下は初期値に戻す。左はカテゴリ。
	U.chain_v(items)
	if not items.is_empty():
		U.nb(items[0], null, btn_back, null, null)
		U.nb(items[items.size() - 1], null, null, null, btn_reset)
		for it in items:
			if it is LineEdit:
				U.nb(it, tab_buttons[tab], null, null, null)
		U.nb(btn_reset, null, items[items.size() - 1], null, null)
		U.nb(btn_back, null, null, items[0], items[0])
		U.chain_v(tab_buttons)
		for tb in tab_buttons:
			U.nb(tb, null, null, items[0], null)
		U.nb(tab_buttons[0], null, btn_back, null, null)
		U.nb(btn_reset, tab_buttons[tab], null, null, null)
		initial_focus = items[0]


## 1 行：日本語の項目名（主ラベル）・操作・現在値を同じ行に揃える。フォーカス中は行全体に枠。
func _row(label_key: String) -> HBoxContainer:
	var r := RowLine.new()
	r.custom_minimum_size = Vector2(0, 92)
	content.add_child(r)
	_last_row = r
	var h := U.hbox(r, 30)
	U.fill(h)
	h.offset_left = 18
	h.offset_right = -12
	var l := U.label(h, U.t(label_key), TsFonts.body_bold(), 24)
	l.custom_minimum_size = Vector2(330, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return h


func _slider(key: String, label_key: String) -> void:
	var h := _row(label_key)
	var s := ValueSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(600, 64)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var v := U.label(h, "", U.en(), 24)
	v.custom_minimum_size = Vector2(80, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_last_row.watch(s)
	s.value = int(Settings.get_value(key))
	v.text = str(s.value)
	s.changed_value.connect(func(nv: int) -> void:
		v.text = str(nv)
		Settings.set_value(key, nv)
		AudioBus.play_se(&"ui_hover"))
	items.append(s)


func _choice(key: String, label_key: String, opts: Array) -> void:
	var h := _row(label_key)
	var o := OptionStrip.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size = Vector2(600, 64)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(o)
	var labels: Array[String] = []
	var cur: Variant = Settings.get_value(key)
	var sel := 0
	for i in opts.size():
		var t: String = str(opts[i][1])
		labels.append(U.t(t) if t.begins_with("s10.") else t)
		if _same(opts[i][0], cur):
			sel = i
	_last_row.watch(o)
	o.labels = labels
	o.selected = sel
	o.changed_index.connect(func(idx: int) -> void:
		Settings.set_value(key, opts[idx][0])
		AudioBus.play_se(&"ui_click"))
	items.append(o)


static func _same(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		var aa: Array = a
		var bb: Array = b
		return aa.size() == bb.size() and int(aa[0]) == int(bb[0]) and int(aa[1]) == int(bb[1])
	if typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT:
		return (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT) and int(a) == int(b)
	return a == b


func _name_row() -> void:
	var h := _row("s10.display_name")
	var le := LineEdit.new()
	le.max_length = NAME_MAX
	le.text = str(SaveData.d["player"].get("displayName", ""))
	le.placeholder_text = U.t("s10.name_placeholder")
	le.custom_minimum_size = Vector2(520, 64)
	le.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	le.add_theme_font_override("font", TsFonts.body_bold())
	le.add_theme_font_size_override("font_size", 24)
	h.add_child(le)
	_last_row.watch(le)
	var save_name := func(_t: String = "") -> void:
		var n := le.text.strip_edges()
		if n != str(SaveData.d["player"].get("displayName", "")):
			SaveData.d["player"]["displayName"] = n
			SaveData.save()
			Toast.show_message(U.t("s10.name_saved"))
	le.text_submitted.connect(save_name)
	le.focus_exited.connect(save_name)
	items.append(le)
	var note := U.label(content, U.t("s10.name_note", [NAME_MAX]), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
	note.custom_minimum_size = Vector2(0, 50)
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## キャッシュ削除：お気に入り以外の通常対戦の履歴を消す（確認ダイアログを挟む）。
func _cache_row() -> void:
	var h := _row("s10.cache")
	var b := U.slab_row(h, &"dark", "", U.t("s10.cache_clear"), 30, 22, "res://assets/ui/icons/trash.svg")
	b.custom_minimum_size = Vector2(300, 64)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_last_row.watch(b)
	items.append(b)
	var note := U.label(content, U.t("s10.cache_note", [SaveData.cache_history_count()]), TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(0, 50)
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.pressed.connect(func() -> void:
		var n := SaveData.cache_history_count()
		if n == 0:
			Toast.show_message(U.t("s10.cache_empty"))
			return
		U.confirm(self, U.t("s10.cache_confirm", [n]), func() -> void:
			var done := SaveData.clear_history_cache()
			Toast.show_message(U.t("s10.cache_cleared", [done]))
			note.text = U.t("s10.cache_note", [SaveData.cache_history_count()])
			b.grab_focus()))


func _reset() -> void:
	U.confirm(self, U.t("s10.reset_confirm"), func() -> void:
		var def: Dictionary = SaveData.defaults()["settings"]
		for k: String in def:
			if Settings.get_value(k) != def[k]:
				Settings.set_value(k, def[k])
		_build_rows()
		if not items.is_empty():
			items[0].grab_focus())


func _tab(dir: int) -> void:
	AudioBus.play_se(&"ui_click")
	_set_tab(tab + dir)


func _cancel() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit:
		f.release_focus()
	AudioBus.play_se(&"ui_cancel")
	App.back()


## カテゴリのボタン（右下を斜めに切る）。
class TabButton extends SlabButton:
	var on := false:
		set(v):
			on = v
			_restyle()
	var _icon: TextureRect
	var _en: Label
	var _jp: Label

	func setup(en_text: String, jp_text: String, icon_path: String) -> void:
		var U2 := preload("res://scenes/s01_home/ui_build.gd")
		var row := U2.hbox(self, 14)
		U2.fill(row)
		row.offset_left = 40
		_icon = U2.image(row, icon_path)
		_icon.custom_minimum_size = Vector2(30, 30)
		_jp = U2.label(row, jp_text, TsFonts.body_bold(), 28)
		_jp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_en = U2.label(row, en_text, U2.en(), 18)
		_en.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_restyle()

	func _restyle() -> void:
		if _en == null:
			return
		var U2 := preload("res://scenes/s01_home/ui_build.gd")
		var c := TsColors.NAVY if on else TsColors.TEXT
		_icon.modulate = c
		_en.add_theme_color_override("font_color", c)
		_en.add_theme_color_override("font_color", Color(c, 0.7))
		_jp.add_theme_color_override("font_color", c)
		queue_redraw()


## 項目の行：下線。操作部品にフォーカスがあるときは、行全体に暗い面＋金の枠＋左の金帯（フォーカスの位置を強く示す）。
class RowLine extends Control:
	var _item: Control

	func watch(c: Control) -> void:
		_item = c
		c.focus_entered.connect(queue_redraw)
		c.focus_exited.connect(queue_redraw)

	func _draw() -> void:
		if _item and _item.has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.1, 0.75))
			draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), TsColors.GOLD, false, 2.0)
			draw_rect(Rect2(0, 0, 6, size.y), TsColors.GOLD)
		else:
			draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color(1, 1, 1, 0.12), 1.0)


## 音量スライダー（金の線＋菱形のつまみ）。左右で ±5、マウスでドラッグ。
class ValueSlider extends Control:
	signal changed_value(v: int)
	var value := 50:
		set(v):
			value = clampi(v, 0, 100)
			queue_redraw()
	var _drag := false

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _set_from_x(x: float) -> void:
		var nv := clampi(roundi(x / maxf(size.x, 1.0) * 20.0) * 5, 0, 100)
		if nv != value:
			value = nv
			changed_value.emit(value)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
			if _drag:
				grab_focus()
				_set_from_x(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _drag:
			_set_from_x(event.position.x)
			accept_event()
		elif event.is_action_pressed("ui_left", true):
			value -= 5
			changed_value.emit(value)
			accept_event()
		elif event.is_action_pressed("ui_right", true):
			value += 5
			changed_value.emit(value)
			accept_event()

	func _draw() -> void:
		var y := size.y / 2.0
		var w := size.x
		draw_rect(Rect2(0, y - 4, w, 8), Color(TsColors.TEXT, 0.15))
		var x := w * value / 100.0
		draw_rect(Rect2(0, y - 4, x, 8), TsColors.GOLD_DARK.lerp(TsColors.GOLD, 0.6))
		var r := 18.0
		if has_focus():
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - r - 6), Vector2(x + r + 6, y), Vector2(x, y + r + 6), Vector2(x - r - 6, y)]), Color(TsColors.GOLD, 0.35))
		draw_colored_polygon(PackedVector2Array([Vector2(x, y - r), Vector2(x + r, y), Vector2(x, y + r), Vector2(x - r, y)]), TsColors.LIGHT)


## 選択肢の帯（選択中は金）。左右で切り替え、クリックで選択。
class OptionStrip extends Control:
	signal changed_index(i: int)
	var labels: Array[String] = []
	var selected := 0:
		set(v):
			selected = v
			queue_redraw()
	const SEG_W := 170.0
	const GAP := 8.0

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _pick(i: int) -> void:
		i = clampi(i, 0, labels.size() - 1)
		if i != selected:
			selected = i
			changed_index.emit(i)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			var i := int(event.position.x / (SEG_W + GAP))
			if i >= 0 and i < labels.size():
				_pick(i)
			accept_event()
		elif event.is_action_pressed("ui_left", true):
			_pick(selected - 1)
			accept_event()
		elif event.is_action_pressed("ui_right", true):
			_pick(selected + 1)
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			_pick((selected + 1) % maxi(labels.size(), 1))
			accept_event()

	func _draw() -> void:
		var h := 56.0
		var y0 := (size.y - h) / 2.0
		for i in labels.size():
			var x := i * (SEG_W + GAP)
			var pts := PackedVector2Array([Vector2(x + 16, y0), Vector2(x + SEG_W, y0), Vector2(x + SEG_W - 16, y0 + h), Vector2(x, y0 + h)])
			var on := i == selected
			if on:
				draw_polygon(pts, PackedColorArray([TsColors.GOLD_PALE, TsColors.GOLD, TsColors.GOLD_DARK, TsColors.GOLD]))
			else:
				draw_colored_polygon(pts, Color(0.086, 0.125, 0.22, 0.94))
				draw_line(pts[0], pts[1], Color(TsColors.GOLD, 0.35), 1.0)
			if on and has_focus():
				var line := pts.duplicate()
				line.append(pts[0])
				draw_polyline(line, TsColors.LIGHT, 3.0, true)
			var f := TsFonts.body_bold() if on else TsFonts.body()
			var tw := f.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(f, Vector2(x + (SEG_W - tw) / 2.0, y0 + h / 2.0 + 8), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TsColors.NAVY if on else TsColors.TEXT)
		if has_focus() and labels.size() > 0:
			var ex := labels.size() * (SEG_W + GAP) + 6
			draw_string(TsFonts.body(), Vector2(ex, y0 + h / 2.0 + 8), "◀ ▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(TsColors.GOLD, 0.8))
