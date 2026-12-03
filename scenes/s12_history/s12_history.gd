extends Control
## S12 履歴・リプレイ（UI_SPEC S12、wireframes #s12、IMPLEMENTATION_PLAN §7・§7.2）。
## タブ：通常対戦／チャレンジ／挑戦者の記録／称号（LB/RB）。試合リスト（新しい順）と R1〜R5、
## 記録の入力（配置・シード）から端末で再計算して BattleView で再生（ハッシュ不一致＝ルール版違いは再生しない）。
## App.params：
##   {"history_index": int, "round": int}            … SaveData.d.history のその試合を開く
##   {"tab": "challenger", "replay": <SERVER_SPEC §4.8 の JSON>, "round": int}
##   {"current_match": true, "round": int}            … 進行中の試合（S06 の「R1 のリプレイを見る」）

const TABS: Array[StringName] = [&"normal", &"challenge", &"challenger", &"titles"]

const BOARD_W := 1180.0
const BOARD_H := 660.0
const MARKER := preload("res://assets/ui/icons/marker_destroyed.png")
const STAT_KEYS := ["hand_1", "hand_2", "hand_3", "hand_4", "hand_5"]
const U = preload("res://scenes/s01_home/ui_build.gd")

var live: LiveStats
var _stats_tab: LiveStatsPanel.TabStrip
var _panels: Array[LiveStatsPanel] = []
var data: GameData
var tab: int = 0
var entries: Array = []          # 表示中のタブの記録（history 形式の Dictionary）
var sel: int = 0
var sel_round: int = 1
var speed: int = 2
var playing: bool = false

var _tab_btns: Array[SlabButton] = []
var _list_box: VBoxContainer
var _list_scroll: ScrollContainer
var _left: Control
var _right: Control
var _titles: ScrollContainer
var _bv: BattleViewport
var _view: BattleView
var _head: Label
var _rules: Label
var _msg: Label
var _log: Label
var _log_panel: PanelContainer
var _timeline: Timeline
var _time_l: Label
var _play_btn: TsKit.SqButton
var _speed_btns: Dictionary = {}
var _view_btns: Array = []
var _incoming_replay: Dictionary = {}
var _current: Dictionary = {}    # 進行中の試合の記録
var _log_events: Array = []      # [{t, text, color}]
var _job: int = 0
var initial_focus: Control
var _tids: Array[int] = []
var _modal: Control              # 確認ダイアログ（開いている間は画面の操作を止める）


func _exit_tree() -> void:
	for id in _tids:
		WorkerThreadPool.wait_for_task_completion(id)
	_tids.clear()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	data = get_node("/root/GameDataProvider").data
	get_node("/root/AudioBus").play_bgm(&"bgm_deck")
	_build()
	var p: Dictionary = get_node("/root/App").params
	var open_round := int(p.get("round", 0))
	if p.has("history_index"):
		var hi := int(p["history_index"])
		var h: Array = get_node("/root/SaveData").d.get("history", [])
		if hi >= 0 and hi < h.size():
			var rec: Dictionary = h[hi]
			_set_tab(1 if str(rec.get("mode", "")) == "challenge" else 0)
			for i in entries.size():
				if int(entries[i].get("_index", -1)) == hi:
					_select(i, maxi(1, open_round))
					return
	elif str(p.get("tab", "")) == "challenger" and p.get("replay") is Dictionary:
		_incoming_replay = p["replay"]
		_set_tab(2)
		_select(0, maxi(1, open_round))
		return
	elif bool(p.get("current_match", false)):
		var app := get_node("/root/App")
		if app.match_state.has("flow"):
			var flow: MatchFlow = app.match_state["flow"]
			_current = flow.controller.record()
			_current["_current"] = true
			_set_tab(1 if flow.mode == &"challenge" else 0)
			_select(0, maxi(1, open_round))
			return
	_set_tab(int(TABS.find(StringName(str(p.get("tab", "normal"))))) if TABS.has(StringName(str(p.get("tab", "normal")))) else 0)
	if not entries.is_empty():
		_select(0, 0)


# ---------------------------------------------------------------- data

## SERVER_SPEC §4.8 の replay JSON → history 形式の記録（MatchController.input_from_record で使える形）。
static func record_from_replay(rp: Dictionary) -> Dictionary:
	var rounds: Array = []
	var wins := [0, 0]
	for rr: Dictionary in rp.get("rounds", []):
		var res: Dictionary = rr.get("result", {})
		var w := str(res.get("winner", "draw"))
		var r := "win" if w == "A" else ("lose" if w == "B" else "draw")
		if r == "win":
			wins[0] += 1
		elif r == "lose":
			wins[1] += 1
		rounds.append({"index": int(rr.get("index", rounds.size() + 1)), "placements": rr.get("placementsA", []),
			"opponentPlacements": rr.get("placementsB", []), "result": r, "reason": str(res.get("reason", "")),
			"ticks": int(res.get("ticks", 0)), "eventsHash": str(res.get("eventsHash", ""))})
	rounds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["index"]) < int(b["index"]))
	var name := str(rp.get("displayName", rp.get("name", rp.get("entryId", ""))))
	return {"mode": "challenger", "entryId": str(rp.get("entryId", "")), "opponentName": name, "date": str(rp.get("weekId", "")),
		"seed": int(rp.get("matchSeed", 1)), "rulesVersion": str(rp.get("rulesVersion", "")),
		"leaderId": str(rp.get("leaderId", "lumia")), "opponentLeaderId": str(rp.get("championLeaderId", "lumia")),
		"rounds": rounds, "result": "win" if wins[0] > wins[1] else ("lose" if wins[1] > wins[0] else "draw"), "wins": wins}


func _entries_for(t: StringName) -> Array:
	var out: Array = []
	var sd: Dictionary = get_node("/root/SaveData").d
	match t:
		&"normal", &"challenge":
			if not _current.is_empty() and str(_current.get("mode", "")) == String(t):
				out.append(_current)
			var h: Array = sd.get("history", [])
			var favs: Array = []
			var rest: Array = []
			for i in h.size():
				var rec: Dictionary = h[i]
				if str(rec.get("mode", "")) == String(t):
					var r2 := rec.duplicate()
					r2["_index"] = i
					# 通常対戦はお気に入りを上に（それぞれ新しい順のまま）
					if t == &"normal" and SaveData.is_favorite(rec):
						favs.append(r2)
					else:
						rest.append(r2)
			out.append_array(favs)
			out.append_array(rest)
		&"challenger":
			var incoming_id: String = str(_incoming_replay.get("entryId", ""))
			if not _incoming_replay.is_empty():
				out.append(record_from_replay(_incoming_replay))
			var ch: Dictionary = sd.get("challenge", {})
			var viewed: Array = ch.get("viewedReplays", []) if ch.get("viewedReplays") is Array else []
			for v in viewed:
				if v is Dictionary and str(v.get("entryId", "-")) != incoming_id:
					out.append(record_from_replay(v))
	return out


# ---------------------------------------------------------------- build

func _build() -> void:
	# 背景は codex の画像（assets/ui/bg/bg_history.jpg）
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ui/bg/bg_history.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# 戻る＋見出し
	var back := SlabButton.new()
	back.variant = &"dark"
	back.title_jp = BattleView.txt("common.back")
	back.jp_size = 20
	back.align_center = false
	back.position = Vector2(0, 44)
	back.size = Vector2(150, 64)
	back.pressed.connect(func() -> void: get_node("/root/App").back())
	add_child(back)
	back.focus_mode = Control.FOCUS_NONE
	var bi := TsKit.icon("back", 22)
	bi.position = Vector2(26, 21)
	back.add_child(bi)
	var tbox := VBoxContainer.new()
	tbox.position = Vector2(178, 40)
	tbox.add_theme_constant_override("separation", -4)
	tbox.add_child(TsKit.en(BattleView.txt("s12.title"), 64, TsColors.LIGHT))
	tbox.add_child(TsKit.label(BattleView.txt("s12.sub"), TsKit.spaced(TsFonts.jp_display(), 7), 18, TsColors.GOLD))
	add_child(tbox)
	# タブ
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(72, 190)
	tabs.add_theme_constant_override("separation", 8)
	add_child(tabs)
	for i in TABS.size():
		var b := SlabButton.new()
		b.variant = &"dark"
		b.title_jp = BattleView.txt("s12.tab_%s" % TABS[i])
		b.jp_size = 20
		b.custom_minimum_size = Vector2(140, 56)
		b.pressed.connect(_set_tab.bind(i))
		tabs.add_child(b)
		b.focus_mode = Control.FOCUS_NONE
		_tab_btns.append(b)
	# 左：試合リスト
	_left = Control.new()
	_left.anchor_bottom = 1.0
	_left.offset_left = 72
	_left.offset_top = 264
	_left.offset_right = 72 + 560
	_left.offset_bottom = -40
	add_child(_left)
	_list_scroll = ScrollContainer.new()
	_list_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list_scroll.offset_bottom = -44
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left.add_child(_list_scroll)
	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 10)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.add_child(_list_box)
	var note := TsKit.label(BattleView.txt("s12.note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_top = -30
	note.offset_right = 560
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left.add_child(note)
	_build_right()
	# 称号
	_titles = ScrollContainer.new()
	_titles.anchor_right = 1.0
	_titles.anchor_bottom = 1.0
	_titles.offset_left = 72
	_titles.offset_top = 270
	_titles.offset_right = -72
	_titles.offset_bottom = -40
	_titles.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_titles.visible = false
	add_child(_titles)
	# パッド・キー操作を受ける初期フォーカス（ボタンはマウス専用。T-INPUT-1）
	initial_focus = Control.new()
	initial_focus.focus_mode = Control.FOCUS_ALL
	initial_focus.position = Vector2(72, 264)
	initial_focus.size = Vector2(1, 1)
	initial_focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	initial_focus.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(initial_focus)
	initial_focus.gui_input.connect(func(ev: InputEvent) -> void:
		if handle_input(ev):
			initial_focus.accept_event())
	initial_focus.grab_focus()
	var hints := HintBar.new()
	add_child(hints)
	hints.set_hints([["lb", BattleView.txt("s12.hint_tab")], ["a", BattleView.txt("s12.hint_play")], ["dpad", BattleView.txt("s12.hint_step")],
		["y", BattleView.txt("s12.hint_view")], ["b", BattleView.txt("hint.back")]])


func _build_right() -> void:
	_right = Control.new()
	_right.anchor_left = 1.0
	_right.anchor_right = 1.0
	_right.offset_left = -72 - BOARD_W
	_right.offset_right = -72
	_right.offset_top = 150
	_right.offset_bottom = 150 + 900
	add_child(_right)
	var head := HBoxContainer.new()
	head.size = Vector2(BOARD_W, 40)
	head.add_theme_constant_override("separation", 16)
	_right.add_child(head)
	head.add_child(TsKit.lbl(BattleView.txt("s12.replay")))
	_head = TsKit.label("", TsFonts.body(), 20)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.clip_text = true   # 長い相手名でも見出しの行を押し広げない
	head.add_child(_head)
	_rules = TsKit.label("", TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
	head.add_child(_rules)
	# ビューア
	var frame := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#04070D")
	sb.border_color = Color(TsColors.GOLD, 0.4)
	sb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", sb)
	frame.position = Vector2(0, 54)
	frame.size = Vector2(BOARD_W, BOARD_H)
	frame.clip_contents = true
	_right.add_child(frame)
	_bv = BattleViewport.new()
	_bv.position = Vector2(1, 1)
	_bv.size = Vector2(BOARD_W - 2, BOARD_H - 2)
	_bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_bv)
	_view = _bv.view
	_view.play_sound = true
	_view.bgm_layers = false
	# カメラは S07 と同じ（BattleCamera が盤面を枠いっぱいに収める）
	_view.finished.connect(_on_view_finished)
	_log_panel = PanelContainer.new()
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.02, 0.03, 0.06, 0.75)
	lsb.content_margin_left = 14
	lsb.content_margin_right = 14
	lsb.content_margin_top = 8
	lsb.content_margin_bottom = 8
	_log_panel.add_theme_stylebox_override("panel", lsb)
	_log_panel.position = Vector2(20, 16)
	_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_log_panel)
	_log = TsKit.label("", TsFonts.body(), 18)
	_log_panel.add_child(_log)
	# ライブ集計（盤面の左右。S07 と同じ部品の細い版）。タブはクリックか 1〜5 キー
	_stats_tab = LiveStatsPanel.TabStrip.new()
	_stats_tab.btn_w = 51.0
	_stats_tab.position = Vector2(BOARD_W - 290, 10)
	frame.add_child(_stats_tab)
	_stats_tab.tab_changed.connect(func(tb: String) -> void:
		for p in _panels:
			p.tab = tb)
	for side in 2:
		var p := LiveStatsPanel.new()
		p.side = side
		p.compact = true
		p.row_h = 42.0
		p.position = Vector2(10, 210) if side == 0 else Vector2(BOARD_W - 290, 54)
		p.size = Vector2(280, BOARD_H - (220 if side == 0 else 64))
		frame.add_child(p)
		_panels.append(p)
	_msg = TsKit.label("", TsFonts.body_bold(), 24, TsColors.LIGHT)
	_msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	frame.add_child(_msg)
	# タイムライン
	_timeline = Timeline.new()
	_timeline.position = Vector2(0, 54 + BOARD_H + 14)
	_timeline.size = Vector2(BOARD_W, 44)
	_timeline.seek_requested.connect(func(t: int) -> void:
		if _view.result:
			_view.seek(t)
			_update_log(true))
	_right.add_child(_timeline)
	# 操作（再生・速度・時間・凡例・視点を 1 行に）
	var crow := HBoxContainer.new()
	crow.position = Vector2(0, 54 + BOARD_H + 66)
	crow.size = Vector2(BOARD_W, 60)
	crow.add_theme_constant_override("separation", 8)
	_right.add_child(crow)
	var sb_btn := _sq("", 64, "step_back")
	sb_btn.pressed.connect(_step.bind(-1))
	crow.add_child(sb_btn)
	_play_btn = _sq("", 90, "play")
	_play_btn.active = true
	_play_btn.pressed.connect(_toggle_play)
	crow.add_child(_play_btn)
	var sf_btn := _sq("", 64, "step_forward")
	sf_btn.pressed.connect(_step.bind(1))
	crow.add_child(sf_btn)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(20, 0)
	crow.add_child(gap)
	for s in [1, 2, 4]:
		var b := _sq(BattleView.txt("s07.speed", [s]), 84)
		b.font_size = 22
		b.pressed.connect(_set_speed.bind(s))
		crow.add_child(b)
		_speed_btns[s] = b
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(12, 0)
	crow.add_child(gap2)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_child(mid)
	_time_l = TsKit.label("", TsFonts.en_regular(), 18, Color(TsColors.TEXT, 0.8))
	mid.add_child(_time_l)
	# 凡例（タイムラインの印と同じ画像）
	var leg := HBoxContainer.new()
	leg.add_theme_constant_override("separation", 6)
	mid.add_child(leg)
	for k in 2:
		var ic := TextureRect.new()
		ic.texture = MARKER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(22, 22)
		ic.modulate = TsColors.ALLY if k == 0 else TsColors.ENEMY_SOFT
		leg.add_child(ic)
		leg.add_child(TsKit.label(BattleView.txt("s12.legend_destroy" if k == 0 else "s12.legend_lost"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.8)))
	var vl := TsKit.label(BattleView.txt("s12.view"), TsFonts.body(), 18)
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(vl)
	for i in 2:
		var vb := _sq(BattleView.txt("s12.view_own" if i == 0 else "s12.view_opp"), 120)
		vb.font_size = 18
		vb.pressed.connect(_set_flip.bind(i == 1))
		crow.add_child(vb)
		_view_btns.append(vb)
	_update_controls()


func _sq(text: String, w: float, icon_name: String = "") -> TsKit.SqButton:
	var b := TsKit.sq_button(text, w)
	b.focus_mode = Control.FOCUS_NONE
	if icon_name != "":
		b.icon_name = icon_name
	return b


# ---------------------------------------------------------------- tabs / list

func _set_tab(i: int) -> void:
	tab = clampi(i, 0, TABS.size() - 1)
	for k in _tab_btns.size():
		_tab_btns[k].variant = &"gold" if k == tab else &"dark"
	var titles := TABS[tab] == &"titles"
	_left.visible = not titles
	_right.visible = not titles
	_titles.visible = titles
	if titles:
		_view.pause(true)
		playing = false
		_build_titles()
		return
	entries = _entries_for(TABS[tab])
	sel = 0
	sel_round = 0
	_rebuild_list()
	_clear_view(BattleView.txt("s12.empty") if entries.is_empty() else BattleView.txt("s12.select"))


func _rebuild_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	if entries.is_empty():
		_list_box.add_child(TsKit.label(BattleView.txt("s12.empty"), TsFonts.body(), 20, Color(TsColors.TEXT, 0.6)))
		return
	for i in entries.size():
		_list_box.add_child(_row(i))


func _result_text(rec: Dictionary) -> Array:
	var w: Array = rec.get("wins", [0, 0])
	var r := str(rec.get("result", "draw"))
	var col := TsColors.ALLY if r == "win" else (TsColors.ENEMY_SOFT if r == "lose" else TsColors.GOLD)
	if rec.get("_current", false):
		return [BattleView.txt("s12.current_match") + "  %d—%d" % [int(w[0]), int(w[1])], TsColors.GOLD]
	return [BattleView.txt("s12.result", [BattleView.txt("result.%s" % r), int(w[0]), int(w[1])]), col]


func _date(s: String) -> String:
	if s.length() >= 16 and (s[10] == "T" or s[10] == " "):
		return s.substr(0, 10).replace("-", "/") + " " + s.substr(11, 5)
	return s


func _row(i: int) -> Control:
	var rec: Dictionary = entries[i]
	var on := i == sel
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 24)
	m.add_theme_constant_override("margin_right", 24)
	m.add_theme_constant_override("margin_top", 16 if not on else 18)
	m.add_theme_constant_override("margin_bottom", 16 if not on else 18)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	m.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	m.draw.connect(func() -> void:
		var w := m.size.x
		var h := m.size.y
		var pts := PackedVector2Array([Vector2(10, 0), Vector2(w, 0), Vector2(w - 10, h), Vector2(0, h)])
		if on:
			m.draw_polygon(pts, PackedColorArray([Color(TsColors.GOLD, 0.24), Color(TsColors.GOLD, 0.05), Color(TsColors.GOLD, 0.05), Color(TsColors.GOLD, 0.24)]))
			m.draw_line(Vector2(10, 0), Vector2(0, h), TsColors.GOLD, 4.0)
		else:
			m.draw_polygon(pts, PackedColorArray([Color(0.078, 0.118, 0.204, 0.78)])))
	m.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and i != sel:
			_select(i, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var nm := TsKit.label(BattleView.txt("s12.vs", [str(rec.get("opponentName", ""))]) if str(rec.get("mode")) != "challenger" else BattleView.txt("s12.challenger_name", [str(rec.get("opponentName", ""))]),
		TsFonts.body_bold(), 20 if on else 18)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	if SaveData.is_favorite(rec):
		var st := TsKit.icon("star_filled", 20 if on else 18, TsColors.GOLD)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(st)
		top.add_theme_constant_override("separation", 8)
	top.add_child(nm)
	var rt := _result_text(rec)
	top.add_child(TsKit.en(str(rt[0]), 28 if on else 24, rt[1]))
	var sub := _date(str(rec.get("date", "")))
	if str(rec.get("mode")) == "normal" and on and not rec.get("_current", false):
		var d := int(rec.get("rpDelta", 0))
		sub += "　" + BattleView.txt("s12.rp", ["%+d" % d])
	v.add_child(TsKit.label(sub, TsFonts.body(), 18, Color(TsColors.TEXT, 0.65)))
	if on:
		var rr := HBoxContainer.new()
		rr.add_theme_constant_override("separation", 8)
		rr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 10)
		v.add_child(gap)
		v.add_child(rr)
		var rounds: Array = rec.get("rounds", [])
		for r in 5:
			var b := TsKit.sq_button("R%d" % (r + 1), 64, 44, 20)
			b.focus_mode = Control.FOCUS_NONE
			if r < rounds.size():
				var res := str((rounds[r] as Dictionary).get("result", ""))
				if r + 1 == sel_round:
					# 選んだラウンドは結果の色で塗りつぶす（勝ち＝青・負け＝赤・引き分け＝白）。選んでいないものは同じ色を薄く
					b.tint = TsColors.ALLY if res == "win" else (TsColors.ENEMY if res == "lose" else Color(TsColors.TEXT, 0.85))
					b.fg_override = TsColors.NAVY
				else:
					b.tint = Color(TsColors.ALLY, 0.25) if res == "win" else (Color(TsColors.ENEMY, 0.25) if res == "lose" else Color(TsColors.TEXT, 0.12))
				b.pressed.connect(_select.bind(i, r + 1))
			else:
				b.disabled = true
				b.modulate.a = 0.35
			rr.add_child(b)
		if _can_manage(rec):
			# R1〜R5 の右：お気に入り（スター）・削除（ゴミ箱）
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rr.add_child(sp)
			var fav := SaveData.is_favorite(rec)
			var fb := _sq("", 52, "star_filled" if fav else "star")
			fb.custom_minimum_size = Vector2(52, 44)
			fb.active = fav
			fb.tooltip_text = BattleView.txt("s12.unfavorite" if fav else "s12.favorite")
			fb.pressed.connect(_toggle_favorite.bind(int(rec["_index"])))
			rr.add_child(fb)
			var db := _sq("", 52, "trash")
			db.custom_minimum_size = Vector2(52, 44)
			db.tooltip_text = BattleView.txt("s12.delete")
			db.pressed.connect(_confirm_delete.bind(int(rec["_index"])))
			rr.add_child(db)
	return m


## お気に入り・削除ができる記録：通常対戦の保存済みの試合（進行中の試合は除く）。
func _can_manage(rec: Dictionary) -> bool:
	return TABS[tab] == &"normal" and rec.has("_index") and not rec.get("_current", false)


func _toggle_favorite(index: int) -> void:
	var h: Array = SaveData.d["history"]
	if index < 0 or index >= h.size():
		return
	var on := not SaveData.is_favorite(h[index])
	SaveData.set_favorite(index, on)
	Toast.show_message(BattleView.txt("s12.favorited" if on else "s12.unfavorited"))
	# 並びが変わっても同じ試合・同じラウンドを選んだまま（再生は止めない）
	entries = _entries_for(TABS[tab])
	for i in entries.size():
		if int(entries[i].get("_index", -1)) == index:
			sel = i
	_rebuild_list()
	await get_tree().process_frame
	if is_inside_tree() and sel < _list_box.get_child_count():
		_list_scroll.ensure_control_visible(_list_box.get_child(sel))


func _confirm_delete(index: int) -> void:
	if _modal and is_instance_valid(_modal):
		return
	var h: Array = SaveData.d["history"]
	if index < 0 or index >= h.size():
		return
	var key := "s12.delete_confirm_fav" if SaveData.is_favorite(h[index]) else "s12.delete_confirm"
	_modal = U.confirm(self, BattleView.txt(key), func() -> void:
		_delete(index))
	_modal.tree_exited.connect(func() -> void:
		if is_inside_tree() and get_viewport().gui_get_focus_owner() == null:
			initial_focus.grab_focus())


func _delete(index: int) -> void:
	var was := sel
	SaveData.delete_history(index)
	Toast.show_message(BattleView.txt("s12.deleted"))
	entries = _entries_for(TABS[tab])
	if entries.is_empty():
		sel = 0
		sel_round = 0
		_rebuild_list()
		_clear_view(BattleView.txt("s12.empty"))
	else:
		# 同じ位置の次の試合を選ぶ（選ぶだけで再生はしない）
		_job += 1
		sel = clampi(was, 0, entries.size() - 1)
		sel_round = 0
		_rebuild_list()
		_clear_view(BattleView.txt("s12.select"))


func _select(i: int, r: int) -> void:
	if entries.is_empty():
		return
	sel = clampi(i, 0, entries.size() - 1)
	var rounds: Array = entries[sel].get("rounds", [])
	if r <= 0:
		r = 1 if not rounds.is_empty() else 0
	sel_round = mini(r, rounds.size())
	_rebuild_list()
	if sel_round >= 1:
		_open_replay()
	else:
		_clear_view(BattleView.txt("s12.empty"))
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if sel < _list_box.get_child_count():
		_list_scroll.ensure_control_visible(_list_box.get_child(sel))


# ---------------------------------------------------------------- replay

func _clear_view(msg: String) -> void:
	_view.pause(true)
	playing = false
	_msg.text = msg
	_msg.visible = msg != ""
	_log.text = ""
	_log_panel.visible = false
	_head.text = ""
	_rules.text = ""
	_timeline.total = 0
	_timeline.markers = []
	_timeline.queue_redraw()
	_time_l.text = ""
	live = null
	for p in _panels:
		p.live = null
		p.visible = false
	_update_controls()


func _open_replay() -> void:
	var rec: Dictionary = entries[sel]
	var r := sel_round
	_job += 1
	var job := _job
	_clear_view(BattleView.txt("s12.loading"))
	_head.text = BattleView.txt("s12.replay_head", [r, str(rec.get("opponentName", ""))])
	var rv := str(rec.get("rulesVersion", ""))
	_rules.text = BattleView.txt("s12.rules", [rv.substr(0, 10)]) if rv != "" else ""
	if rv != data.rules_version():
		_msg.text = BattleView.txt("s12.mismatch")
		return
	if str(rec.get("mode", "")) == "challenger":
		var save: Node = get_node("/root/SaveData")
		var entry_id: String = str(rec.get("entryId", ""))
		var replay: Dictionary = _incoming_replay
		if replay.is_empty() or entry_id != str(replay.get("entryId", "")):
			replay = ChallengeVerifier.cached_replay(save, entry_id)
		var verifier: ChallengeVerifier = ChallengeVerifier.new(ChallengeApi.create_default(), data, save)
		verifier.report_replay(replay)
	var inp := MatchController.input_from_record(rec, r)
	var box := {}
	var gd := data
	var tid := WorkerThreadPool.add_task(func() -> void:
		var sim := BattleSimulator.new(gd)
		sim.setup(inp)
		box["r"] = sim.run())
	_tids.append(tid)
	while not WorkerThreadPool.is_task_completed(tid):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(tid)
	_tids.erase(tid)
	if job != _job or not is_inside_tree():
		return
	var res: BattleResult = box.get("r")
	var want := str((rec["rounds"][r - 1] as Dictionary).get("eventsHash", ""))
	if res == null or (want != "" and res.events_hash != want):
		_msg.text = BattleView.txt("s12.mismatch")
		return
	_msg.visible = false
	_view.play(res, inp, speed)
	live = LiveStats.new()
	live.setup(inp, data)
	for p in _panels:
		p.live = live
		p.visible = true
	playing = true
	_build_log(res)
	_timeline.total = res.ticks
	_timeline.markers = []
	for e: BattleEvent in res.events:
		if e.k == &"tower_down":
			_timeline.markers.append({"t": e.t, "side": 0 if e.s.begins_with("A") else 1})
	_timeline.queue_redraw()
	_update_controls()


func _build_log(res: BattleResult) -> void:
	_log_events.clear()
	for e: BattleEvent in res.events:
		match e.k:
			&"tower_down":
				var side := 0 if e.s.begins_with("A") else 1
				var tname := BattleView.txt("s12.tower.%s" % e.s.substr(e.s.length() - 1))
				_log_events.append({"t": e.t, "text": BattleView.txt("s12.log_lost" if side == 0 else "s12.log_destroy", [tname]), "c": TsColors.ENEMY_SOFT if side == 0 else TsColors.ALLY})
			&"atk":
				if e.sk == 1:
					_log_events.append({"t": e.t, "text": BattleView.txt("s12.log_special"), "c": TsColors.SPECIAL})
			&"sudden":
				_log_events.append({"t": e.t, "text": BattleView.txt("s12.log_sudden"), "c": TsColors.ENEMY_SOFT})
			&"end":
				var w: int = int(e.v[0]) if not e.v.is_empty() else -1
				_log_events.append({"t": e.t, "text": BattleView.txt("s12.log_end_win" if w == 0 else ("s12.log_end_lose" if w == 1 else "s12.log_end_draw")), "c": TsColors.GOLD})
	_update_log(true)


var _last_log_count: int = -1

func _update_log(force: bool = false) -> void:
	var t := _view.current_tick()
	var shown: Array = []
	for le: Dictionary in _log_events:
		if int(le["t"]) <= t:
			shown.append(le)
	if not force and shown.size() == _last_log_count:
		return
	_last_log_count = shown.size()
	var lines: Array = []
	for le: Dictionary in shown.slice(maxi(0, shown.size() - 4)):
		lines.append("%s　%s" % [TsKit.mmss(int(le["t"]) / BattleView.TPS), str(le["text"])])
	_log.text = "\n".join(lines)
	_log_panel.visible = not lines.is_empty()


func _process(delta: float) -> void:
	if _view.result == null or _msg.visible:
		return
	var t := _view.current_tick()
	if live:
		live.sync(_view.result.events, t)
		for p in _panels:
			p.refresh(delta)
	_timeline.current = t
	_timeline.queue_redraw()
	_time_l.text = BattleView.txt("s12.time", [TsKit.mmss(t / BattleView.TPS), TsKit.mmss(_view.total_ticks() / BattleView.TPS)])
	_update_log()


func _toggle_play() -> void:
	if _view.result == null or _msg.visible:
		return
	if playing:
		_view.pause(true)
		playing = false
	else:
		if _view.current_tick() >= _view.total_ticks():
			_view.seek(0)
			_update_log(true)
		_view.pause(false)
		playing = true
	_update_controls()


func _step(dir: int) -> void:
	if _view.result == null or _msg.visible:
		return
	_view.seek(_view.current_tick() + dir * ReplayModel.STEP)
	_view.pause(true)
	playing = false
	_update_log(true)
	_update_controls()


func _set_speed(s: int) -> void:
	speed = s
	_view.set_speed(s)
	_update_controls()


func _set_flip(on: bool) -> void:
	_view.set_flipped(on)
	_update_controls()


func _on_view_finished() -> void:
	playing = false
	_update_controls()


func _update_controls() -> void:
	_play_btn.set_icon_name("pause" if playing else "play")
	for s in _speed_btns:
		var b: TsKit.SqButton = _speed_btns[s]
		b.tint = Color(TsColors.GOLD, 0.35) if s == speed else Color(0.078, 0.118, 0.204, 0.92)
		b.queue_redraw()
	for i in _view_btns.size():
		var vb: TsKit.SqButton = _view_btns[i]
		vb.active = (i == 1) == _view.flipped


# ---------------------------------------------------------------- titles

func _build_titles() -> void:
	for c in _titles.get_children():
		c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_titles.add_child(grid)
	var ach := get_node("/root/Achievements")
	var got: Dictionary = get_node("/root/SaveData").d.get("achievements", {})
	for dd: Dictionary in ach.defs:
		var id := str(dd.get("id", ""))
		var unlocked := got.has(id)
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.071, 0.11, 0.196, 0.92) if unlocked else Color(0.04, 0.06, 0.1, 0.8)
		sb.border_color = Color(TsColors.GOLD, 0.5 if unlocked else 0.15)
		sb.set_border_width_all(1)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 18
		sb.content_margin_bottom = 18
		card.add_theme_stylebox_override("panel", sb)
		card.custom_minimum_size = Vector2(429, 220)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		card.add_child(row)
		var icon := TextureRect.new()
		var ip := "res://" + str(dd.get("icon", "assets/ui/title_badge.png"))
		icon.texture = load(ip) if ResourceLoader.exists(ip) else load("res://assets/ui/title_badge_locked.png")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(110, 110)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not unlocked:
			icon.modulate = Color(0.28, 0.3, 0.36, 0.85)   # 未獲得は同じ紋章を暗く
		row.add_child(icon)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(v)
		# 名前・獲得条件は未獲得でも見せる（どうすれば取れるか分かるように）。獲得日は出さない
		var st := TsKit.label(BattleView.txt("s12.got") if unlocked else BattleView.txt("s12.locked"), TsFonts.body_bold(), 16,
			TsColors.GOLD if unlocked else Color(TsColors.TEXT, 0.5))
		v.add_child(st)
		v.add_child(TsKit.label(str(dd.get("name", id)), TsFonts.jp_display(), 24, TsColors.LIGHT if unlocked else Color(TsColors.TEXT, 0.7)))
		var ds := TsKit.label(BattleView.txt("s12.how", [str(dd.get("desc", ""))]), TsFonts.body(), 18, TsColors.TEXT if unlocked else Color(TsColors.TEXT, 0.75))
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.custom_minimum_size = Vector2(240, 0)
		v.add_child(ds)
		grid.add_child(card)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if _modal and is_instance_valid(_modal):
		return
	if handle_input(event):
		accept_event()


## キー・パッドの操作。処理したら true。
func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed("tab_prev"):
		_set_tab((tab - 1 + TABS.size()) % TABS.size())
	elif event.is_action_pressed("tab_next"):
		_set_tab((tab + 1) % TABS.size())
	elif event.is_action_pressed("ui_cancel"):
		get_node("/root/App").back()
	elif TABS[tab] == &"titles":
		return false
	elif event.is_action_pressed("ui_up", true):
		if sel > 0:
			_select(sel - 1, 0)
	elif event.is_action_pressed("ui_down", true):
		if sel + 1 < entries.size():
			_select(sel + 1, 0)
	elif event.is_action_pressed("ui_left", true):
		if playing:
			_step(-1)
		elif sel_round > 1:
			_select(sel, sel_round - 1)
	elif event.is_action_pressed("ui_right", true):
		if playing:
			_step(1)
		elif not entries.is_empty() and sel_round < (entries[sel].get("rounds", []) as Array).size():
			_select(sel, sel_round + 1)
	elif event.is_action_pressed("ui_accept"):
		_toggle_play()
	elif event.is_action_pressed("act_secondary"):
		if not entries.is_empty():
			_select(sel, maxi(1, sel_round))
	elif event.is_action_pressed("act_tertiary"):
		_set_flip(not _view.flipped)
	elif _stat_key(event) >= 0:
		_stats_tab.select(LiveStatsPanel.TABS[_stat_key(event)], true)
	else:
		return false
	return true


func _stat_key(event: InputEvent) -> int:
	for i in STAT_KEYS.size():
		if event.is_action_pressed(STAT_KEYS[i]):
			return i
	return -1


## タイムライン（破壊マーカー：codex の印。シアン＝敵の塔を破壊、赤＝自陣の塔が破壊）。クリック・ドラッグでシーク。
class Timeline extends Control:
	const MARKER_TEX := preload("res://assets/ui/icons/marker_destroyed.png")
	signal seek_requested(t: int)
	var total: int = 0
	var current: int = 0
	var markers: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if total <= 0:
			return
		var press: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if press or drag:
			var k := clampf(event.position.x / size.x, 0.0, 1.0)
			seek_requested.emit(int(k * total))
			accept_event()

	func _draw() -> void:
		var w := size.x
		draw_rect(Rect2(0, 26, w, 4), Color(TsColors.TEXT, 0.18))
		if total <= 0:
			return
		var k := clampf(float(current) / total, 0.0, 1.0)
		draw_polygon(PackedVector2Array([Vector2(0, 26), Vector2(w * k, 26), Vector2(w * k, 30), Vector2(0, 30)]),
			PackedColorArray([TsColors.GOLD, TsColors.LIGHT, TsColors.LIGHT, TsColors.GOLD]))
		for m: Dictionary in markers:
			var x := w * float(m["t"]) / total
			var c := TsColors.ENEMY_SOFT if int(m["side"]) == 0 else TsColors.ALLY
			draw_line(Vector2(x, 20), Vector2(x, 34), Color(c, 0.9), 2.0)
			draw_texture_rect(MARKER_TEX, Rect2(x - 11, -2, 22, 22), false, c)
		var kx := w * k
		draw_circle(Vector2(kx, 28), 14, Color(TsColors.GOLD, 0.25))
		draw_circle(Vector2(kx, 28), 10, TsColors.LIGHT)
