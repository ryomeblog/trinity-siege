extends Control
## S11 週次チャレンジ（UI_SPEC S11、wireframes.html #s11、IMPLEMENTATION_PLAN §7・§8）。
## 表示時：GET current → 送信待ちの再送 → GET ranking → 上位 3 件の自動検証（裏で再計算）。
## CHALLENGE：POST attempts → MatchFlow.start_challenge → S05。進行中の挑戦があれば「挑戦を再開」。
## 通信できない・baseUrl が空のときはオフライン表示。表示名が未設定なら入力ダイアログ。

const PINK := Color("#FFD0D8")
const PINK_SOFT := Color("#FF8FA2")
const ROW_H := 58.0

const OFFICIAL_CHAMPION_NAME := "Trinity Siege"   # server/src/validate/rules.ts の INITIAL_CHAMPION_NAME

var data: GameData
var api: ChallengeApi
var verifier: ChallengeVerifier
var current: Dictionary = {}
var ranking: Dictionary = {}
var state: StringName = &"loading"     # loading / ready / offline / error
var _busy := false
var _ends_at: int = 0

# UI
var _subtitle: Label
var _conn: Label
## 表示名を決めたら挑戦を続ける
var _start_after_name := false
var _portrait: TextureRect
var _champ_box: VBoxContainer
var _champ_name: Label
var _champ_leader: Label
var _challengers: Label
var _defeated: Label
var _deck_row: HBoxContainer
var _champ_me: Label
var _panel_body: VBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _me_holder: VBoxContainer
var _tris: TriRow
var _attempts_num: Label
var _deadline: Label
var _deadline_note: Label
var _btn: SlabButton
var _status: Label
var _resend_btn: Button
var _dialog: Control
var _name_edit: LineEdit
var _name_err: Label
var _row_buttons: Array = []
var _verified_labels: Dictionary = {}   # entryId -> Label
var _timer: Timer


func _n(name: String) -> Node:
	return get_tree().root.get_node(name)


func _t(key: String, args: Array = []) -> String:
	return data.text(key, args)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	data = _n("GameDataProvider").data
	api = ChallengeApi.create_default()
	verifier = ChallengeVerifier.new(api, data, _n("SaveData"))
	verifier.entry_verified.connect(_on_entry_verified)
	_build()
	_btn.grab_focus()
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.autostart = true
	_timer.timeout.connect(_update_deadline)
	add_child(_timer)
	_load()


# ================================================================ 構築

func _build() -> void:
	# 背景は codex の画像（assets/ui/bg/bg_challenge.jpg）
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ui/bg/bg_challenge.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_place(bg, 0, 0, 1, 1, 0, 0, 0, 0)

	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _glow_shader()
	_portrait.material = sm
	add_child(_portrait)
	# 立ち絵は下端アンカー（16:10 でも足元が切れない）
	_place(_portrait, 0.0, 1.0, 0.0, 1.0, 300, -930, 860, 0)
	_set_portrait("lumia")

	_build_header()
	_build_champion()
	_build_ranking()
	_build_bottom()
	_build_my_deck()

	var hb := HintBar.new()
	add_child(hb)
	hb.set_hints([["a", _t("s11.hint.challenge")], ["x", _t("s11.hint.play")], ["b", _t("s11.hint.back")]])


func _place(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _label(parent: Node, text: String, font: Font, size: int, color: Color = TsColors.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(l)
	return l


func _spaced(base: Font, px: int) -> Font:
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = px
	return fv


func _build_header() -> void:
	var back := SlabButton.new()
	back.variant = &"dark"
	back.title_jp = _t("common.back")
	back.jp_size = 18
	back.focus_mode = Control.FOCUS_NONE
	add_child(back)
	_place(back, 0, 0, 0, 0, 0, 44, 150, 108)
	back.pressed.connect(_go_back)
	var ic := TextureRect.new()
	ic.texture = load("res://assets/ui/icons/back.svg")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(ic)
	_place(ic, 0, 0.5, 0, 0.5, 26, -11, 48, 11)

	var title := _label(self, _t("s11.title_en"), TsFonts.en(), 64, PINK)
	_place(title, 0, 0, 0, 0, 178, 30, 1100, 110)
	_subtitle = _label(self, _t("s11.subtitle", [""]), _spaced(TsFonts.jp_display(), 7), 18, PINK_SOFT)
	_place(_subtitle, 0, 0, 0, 0, 182, 112, 1100, 140)
	# 接続状態
	_conn = _label(self, _t("s11.conn.loading"), TsFonts.body_bold(), 20, TsColors.GOLD)
	_conn.add_theme_constant_override("outline_size", 6)
	_conn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_place(_conn, 0, 0, 0, 0, 182, 150, 1000, 182)


func _build_champion() -> void:
	_champ_box = VBoxContainer.new()
	_champ_box.add_theme_constant_override("separation", 6)
	_champ_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_champ_box)
	_place(_champ_box, 0, 0, 0, 0, 72, 250, 520, 760)
	_label(_champ_box, _t("s11.champion_label"), _spaced(TsFonts.en(), 6), 20, TsColors.GOLD)
	_champ_name = _label(_champ_box, "", TsFonts.jp_display(), 52)
	_champ_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_champ_name.custom_minimum_size.x = 440
	_champ_name.add_theme_constant_override("outline_size", 8)
	_champ_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_champ_leader = _label(_champ_box, "", TsFonts.body_bold(), 20)
	var sp := Control.new()
	sp.custom_minimum_size.y = 10
	_champ_box.add_child(sp)
	_challengers = _stat_line(_champ_box, _t("s11.challengers"))
	_defeated = _stat_line(_champ_box, _t("s11.defeated"))
	var sp2 := Control.new()
	sp2.custom_minimum_size.y = 10
	_champ_box.add_child(sp2)
	_label(_champ_box, _t("s11.deck"), _spaced(TsFonts.body_bold(), 4), 18, PINK_SOFT)
	_deck_row = HBoxContainer.new()
	_deck_row.add_theme_constant_override("separation", 8)
	_champ_box.add_child(_deck_row)
	_champ_me = _label(_champ_box, _t("s11.champion_me"), TsFonts.body_bold(), 20, TsColors.SPECIAL)
	_champ_me.visible = false


func _stat_line(parent: Node, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var c := _label(row, caption, TsFonts.body(), 20)
	c.size_flags_vertical = Control.SIZE_SHRINK_END
	var n := _label(row, "—", TsFonts.en(), 30)
	var u := _label(row, _t("s11.people"), TsFonts.body(), 20)
	u.size_flags_vertical = Control.SIZE_SHRINK_END
	return n


func _build_ranking() -> void:
	var panel := RedPanel.new()
	add_child(panel)
	_place(panel, 1, 0, 1, 0, -972, 150, -72, 790)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var ht := _label(head, _t("s11.ranking_title"), _spaced(TsFonts.en(), 7), 26, PINK)
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_body = VBoxContainer.new()
	_panel_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel_body.add_theme_constant_override("separation", 8)
	v.add_child(_panel_body)
	_show_panel_message(_t("s11.loading"), "")


## 左下：自分のリーダーとデッキ（この編成で挑む）。
func _build_my_deck() -> void:
	var save: Node = _n("SaveData")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_place(box, 0, 1, 0, 1, 72, -190, 640, -56)
	box.alignment = BoxContainer.ALIGNMENT_END
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	var hl := _label(head, _t("s11.my_deck"), _spaced(TsFonts.body_bold(), 4), 18, TsColors.ALLY)
	hl.add_theme_constant_override("outline_size", 6)
	hl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	var lid := StringName(str(save.d.get("leaderId", "lumia")))
	var ld := data.leader(lid)
	var ll := _label(head, _t("s11.leader", [ld.name if ld else String(lid)]), TsFonts.body_bold(), 18)
	ll.add_theme_constant_override("outline_size", 6)
	ll.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for u in save.d.get("deck", []):
		row.add_child(_face(str(u)))


func _build_bottom() -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 36)
	box.alignment = BoxContainer.ALIGNMENT_END
	add_child(box)
	_place(box, 1, 1, 1, 1, -1200, -180, -72, -64)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(info)
	_label(info, _t("s11.attempts_label"), _spaced(TsFonts.body(), 4), 18, Color(TsColors.TEXT, 0.8))
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 10)
	info.add_child(tr)
	_tris = TriRow.new()
	_tris.custom_minimum_size = Vector2(5 * 34 + 4 * 10, 34)
	_tris.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.add_child(_tris)
	_attempts_num = _label(tr, "— / 5", TsFonts.en(), 34)
	var dl := HBoxContainer.new()
	dl.add_theme_constant_override("separation", 10)
	info.add_child(dl)
	var dlc := _label(dl, _t("s11.deadline"), TsFonts.body(), 18)
	dlc.size_flags_vertical = Control.SIZE_SHRINK_END
	_deadline = _label(dl, "—", TsFonts.en(), 24)
	_deadline_note = _label(dl, "　" + _t("s11.deadline_note"), TsFonts.body(), 18)
	_deadline_note.size_flags_vertical = Control.SIZE_SHRINK_END

	_btn = SlabButton.new()
	_btn.variant = &"red"
	_btn.title_en = _t("s11.btn_en")
	_btn.title_jp = _t("s11.btn_jp")
	_btn.en_size = 54
	_btn.jp_size = 18
	_btn.custom_minimum_size = Vector2(460, 116)
	_btn.disabled = true
	box.add_child(_btn)
	_btn.pressed.connect(_on_challenge)

	# 状態・エラー表示（ボタンの上）
	var st := HBoxContainer.new()
	st.add_theme_constant_override("separation", 16)
	st.alignment = BoxContainer.ALIGNMENT_END
	add_child(st)
	_place(st, 1, 1, 1, 1, -1200, -236, -72, -192)
	_status = _label(st, "", TsFonts.body_bold(), 20, PINK_SOFT)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_resend_btn = Button.new()
	_resend_btn.text = _t("s11.resend")
	_resend_btn.add_theme_font_size_override("font_size", 20)
	_resend_btn.custom_minimum_size = Vector2(120, 44)
	_resend_btn.visible = false
	st.add_child(_resend_btn)
	_resend_btn.pressed.connect(_on_resend)


func _set_portrait(leader_id: String) -> void:
	var path := "res://assets/leaders/%s/pose_vs.png" % leader_id
	if not ResourceLoader.exists(path):
		path = "res://assets/leaders/lumia/pose_vs.png"
	_portrait.texture = load(path)


func _glow_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform vec4 glow_color : source_color = vec4(1.0, 0.24, 0.37, 0.75);
uniform float radius_px = 34.0;
uniform float brightness = 0.78;
uniform float saturation = 0.9;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float a = 0.0;
	for (int i = 0; i < 16; i++) {
		float ang = float(i) * 0.3926991;
		vec2 dir = vec2(cos(ang), sin(ang)) * TEXTURE_PIXEL_SIZE * radius_px;
		a += texture(TEXTURE, UV + dir * 0.35).a;
		a += texture(TEXTURE, UV + dir * 0.7).a;
		a += texture(TEXTURE, UV + dir).a;
	}
	a = a / 48.0;
	vec3 col = c.rgb * brightness;
	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(g), col, saturation);
	vec3 outc = mix(glow_color.rgb, col, c.a);
	COLOR = vec4(outc, max(c.a, a * glow_color.a));
}
"""
	return s


# ================================================================ 読み込み

func _load() -> void:
	state = &"loading"
	_busy = false
	_set_status("")
	_resend_btn.visible = false
	_update_button()
	if not api.is_online():
		_show_offline(true)
		return
	_conn.text = _t("s11.conn.loading")
	_conn.add_theme_color_override("font_color", TsColors.GOLD)
	var save: Node = _n("SaveData")
	if str(save.d["player"].get("displayName", "")).strip_edges() == "" and str(save.d["challenge"].get("token", "")) == "":
		# 閲覧のための仮登録（表示名は挑戦するときに決める）。保存の表示名は空のまま
		var reg := await api.register(_t("ui.player_default"))
		if not is_inside_tree():
			return
		save.d["player"]["displayName"] = ""
		save.save()
		if ChallengeApi.is_error(reg):
			if ChallengeApi.is_retryable(reg):
				_show_offline(false)
			else:
				state = &"error"
				_show_panel_message(api.error_text(reg), "", true)
				_update_button()
			return
	_show_panel_message(_t("s11.loading"), "")
	var c := await api.current()
	if not is_inside_tree():
		return
	if ChallengeApi.is_error(c):
		if ChallengeApi.is_retryable(c):
			_show_offline(false)
		else:
			state = &"error"
			_show_panel_message(api.error_text(c), "", true)
			_update_button()
		return
	c.erase("_status")
	_conn.text = _t("s11.conn.online")
	_conn.add_theme_color_override("font_color", TsColors.HEAL)
	_apply_current(c)
	await _resend_pending(true)
	if not is_inside_tree():
		return
	await _load_ranking()


func _apply_current(c: Dictionary) -> void:
	current = c
	state = &"ready"
	var app: Node = _n("App")
	app.match_state["challenge_current"] = c
	var save: Node = _n("SaveData")
	var ch: Dictionary = save.d["challenge"]
	var me: Dictionary = c.get("me", {}) if c.get("me") is Dictionary else {}
	ch["week"] = str(c.get("weekId", ""))
	ch["attemptsLeftCache"] = int(me.get("attemptsLeft", 0))
	var active := ChallengeSession.sval(me.get("activeAttemptId"))
	ch["activeAttemptId"] = active
	var lg: Variant = ch.get("activeLog")
	if lg is Dictionary and str(lg.get("attemptId", "")) != active:
		var pend: Variant = ch.get("pendingSubmit")
		if not (pend is Dictionary and str(pend.get("kind", "")) == "round" and str(pend.get("attemptId", "")) == str(lg.get("attemptId", ""))):
			ch["activeLog"] = null
	save.save()
	var champ: Dictionary = c.get("champion", {}) if c.get("champion") is Dictionary else {}
	_champ_box.visible = true
	# 初週の公式チャンピオン（サーバーの INITIAL_CHAMPION_NAME）は名前を出さない。プレイヤーのチャンピオンは名前を出す
	_champ_name.text = str(champ.get("name", ""))
	_champ_name.visible = _champ_name.text != OFFICIAL_CHAMPION_NAME
	var lid := str(champ.get("leaderId", "lumia"))
	var ld := data.leader(StringName(lid))
	_champ_leader.text = _t("s11.leader", [ld.name if ld else lid])
	_set_portrait(lid)
	_portrait.modulate = Color.WHITE
	_challengers.text = str(int(champ.get("challengers", 0)))
	_defeated.text = str(int(champ.get("defeatedBy", 0)))
	for ch_node in _deck_row.get_children():
		ch_node.queue_free()
	for u in champ.get("deck", []):
		_deck_row.add_child(_face(str(u)))
	_champ_me.visible = bool(champ.get("isMe", false))
	if bool(champ.get("isMe", false)):
		_n("Achievements").on_challenge_champion()
	_subtitle.text = _t("s11.subtitle", [_week_range(int(c.get("startsAt", 0)), int(c.get("endsAt", 0)))])
	_ends_at = int(c.get("endsAt", 0))
	_tris.filled = int(me.get("attemptsLeft", 0))
	_tris.total = 5
	_tris.queue_redraw()
	_attempts_num.text = "%d / %d" % [int(me.get("attemptsLeft", 0)), int(me.get("attemptsLeft", 0)) + int(me.get("attemptsUsed", 0))]
	_update_deadline()
	_update_button()


func _week_range(starts: int, ends: int) -> String:
	if starts <= 0 or ends <= 0:
		return ""
	# 週は JST（UTC+9）で区切る
	var a := Time.get_datetime_dict_from_unix_time(int(starts / 1000) + 9 * 3600)
	var b := Time.get_datetime_dict_from_unix_time(int(ends / 1000) + 9 * 3600 - 86400)
	return _t("s11.week_range", [a["month"], a["day"], b["month"], b["day"]])


func _face(unit_id: String) -> Control:
	var tr := TextureRect.new()
	var path := "res://assets/characters/%s/%s_face.png" % [unit_id, unit_id]
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.custom_minimum_size = Vector2(62, 62)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var u := data.unit(StringName(unit_id))
	var card: Dictionary = data.cards.get(StringName(unit_id), {})
	tr.tooltip_text = str(card.get("name", u.id if u else unit_id))
	var sm := ShaderMaterial.new()
	sm.shader = _face_shader()
	tr.material = sm
	return tr


static var _face_sh: Shader


func _face_shader() -> Shader:
	if _face_sh == null:
		_face_sh = Shader.new()
		_face_sh.code = """
shader_type canvas_item;
uniform vec4 ring : source_color = vec4(1.0, 0.56, 0.64, 0.6);
uniform vec4 bg : source_color = vec4(0.165, 0.063, 0.125, 1.0);
void fragment() {
	float d = distance(UV, vec2(0.5));
	vec4 c = texture(TEXTURE, UV);
	vec4 base = vec4(mix(bg.rgb, c.rgb, c.a), 1.0);
	float aa = fwidth(d);
	float inside = 1.0 - smoothstep(0.5 - aa, 0.5, d);
	float ringm = smoothstep(0.465 - aa, 0.465, d);
	vec4 col = mix(base, vec4(ring.rgb, 1.0), ringm * ring.a);
	COLOR = vec4(col.rgb, inside);
}
"""
	return _face_sh


func _load_ranking() -> void:
	var rk := await api.ranking(str(current.get("weekId", "")))
	if not is_inside_tree():
		return
	if ChallengeApi.is_error(rk):
		_show_panel_message(api.error_text(rk), "")
		return
	rk.erase("_status")
	ranking = rk
	_render_ranking()
	# 自動検証（画面は止めない。失敗は次回）
	verifier.run(rk)


# ================================================================ ランキング

func _clear_panel() -> void:
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_row_buttons.clear()
	_verified_labels.clear()


func _show_panel_message(text: String, en: String, show_retry: bool = false) -> void:
	_clear_panel()
	var cc := CenterContainer.new()
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel_body.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(v)
	if en != "":
		var e := _label(v, en, _spaced(TsFonts.en(), 10), 72, PINK)
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l := _label(v, text, TsFonts.body_bold(), 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if show_retry:
		var b := SlabButton.new()
		b.variant = &"dark"
		b.title_jp = _t("s11.retry")
		b.jp_size = 22
		b.custom_minimum_size = Vector2(260, 72)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(b)
		b.pressed.connect(_load)
		_row_buttons.append(b)
		_link_focus()


func _render_ranking() -> void:
	_clear_panel()
	var entries: Array = ranking.get("entries", []) if ranking.get("entries") is Array else []
	var me: Dictionary = ranking.get("me", {}) if ranking.get("me") is Dictionary else {}
	var my_id := ChallengeSession.sval(me.get("entryId"))
	if entries.is_empty():
		var cc := CenterContainer.new()
		cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_panel_body.add_child(cc)
		var l := _label(cc, _t("s11.ranking_empty"), TsFonts.body_bold(), 24, Color(TsColors.TEXT, 0.8))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		_scroll = ScrollContainer.new()
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_panel_body.add_child(_scroll)
		_list = VBoxContainer.new()
		_list.add_theme_constant_override("separation", 8)
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_list)
		for i in entries.size():
			var e: Dictionary = entries[i]
			_list.add_child(_row(e, i, str(e.get("entryId", "")) == my_id, false))
	# 最下段：自分のベスト記録
	if my_id != "":
		var mine: Dictionary = {}
		for e in entries:
			if e is Dictionary and str(e.get("entryId", "")) == my_id:
				mine = e
		var me_row := mine.duplicate()
		me_row["entryId"] = my_id
		me_row["rank"] = me.get("rank")
		_panel_body.add_child(_row(me_row, -1, true, true))
	_link_focus()


func _row(e: Dictionary, i: int, is_me: bool, pinned: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, ROW_H)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg: StyleBox
	if i == 0:
		var gt := GradientTexture2D.new()
		var g := Gradient.new()
		g.set_color(0, Color(0.91, 0.78, 0.48, 0.32))
		g.set_color(1, Color(0.91, 0.78, 0.48, 0.06))
		gt.gradient = g
		gt.width = 64
		gt.height = 8
		var sbt := StyleBoxTexture.new()
		sbt.texture = gt
		bg = sbt
	else:
		var sbf := StyleBoxFlat.new()
		sbf.bg_color = Color(0.37, 0.83, 1.0, 0.1) if is_me else Color(1, 1, 1, 0.05)
		bg = sbf
	bg.content_margin_left = 16
	bg.content_margin_right = 16
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.1)
	hover.border_color = Color(TsColors.GOLD, 0.5)
	hover.set_border_width_all(1)
	b.add_theme_stylebox_override("normal", bg)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	_place(h, 0, 0, 1, 1, 16, 0, -16, 0)
	var rank_v: Variant = e.get("rank")
	var rank_s := "—" if rank_v == null else str(int(rank_v))
	var rk := _label(h, rank_s, TsFonts.en(), 30, TsColors.SPECIAL if i == 0 else TsColors.TEXT)
	rk.custom_minimum_size.x = 64
	rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rk.size_flags_vertical = Control.SIZE_FILL
	var nm := str(e.get("displayName", ""))
	if pinned:
		nm = _t("s11.row_me")
	var name_l := _label(h, nm, TsFonts.body_bold(), 20, TsColors.ALLY if is_me else TsColors.TEXT)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.size_flags_vertical = Control.SIZE_FILL
	var has_stats := e.has("roundWins")
	var wl := _label(h, _t("s11.row_wl", [int(e.get("roundWins", 0)), int(e.get("roundLosses", 0))]) if has_stats else "—", TsFonts.en(), 22, Color("#8BE8FF"))
	wl.custom_minimum_size.x = 110
	_vc(wl)
	var de := _label(h, _t("s11.row_destroyed", [int(e.get("towersDestroyed", 0))]) if has_stats else "", TsFonts.en_regular(), 22)
	de.custom_minimum_size.x = 110
	_vc(de)
	# 検証済み ✔ と人数
	var vb := HBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.custom_minimum_size.x = 70
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.tooltip_text = _t("s11.row_verified_tip")
	h.add_child(vb)
	var vn := int(e.get("verified", 0))
	var ck := TextureRect.new()
	ck.texture = load("res://assets/ui/icons/check.svg")
	ck.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ck.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ck.custom_minimum_size = Vector2(22, 22)
	ck.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(ck)
	var vl := _label(vb, str(vn), TsFonts.en(), 22, TsColors.HEAL)
	_vc(vl)
	ck.modulate = TsColors.HEAL if vn > 0 else Color(1, 1, 1, 0.3)
	vl.modulate.a = 1.0 if vn > 0 else 0.4
	vb.visible = has_stats
	var eid := str(e.get("entryId", ""))
	if has_stats and not pinned:
		_verified_labels[eid] = [vl, ck]
	# 再生
	var pl := HBoxContainer.new()
	pl.add_theme_constant_override("separation", 6)
	pl.alignment = BoxContainer.ALIGNMENT_END
	pl.custom_minimum_size.x = 90
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pl)
	var pi := TextureRect.new()
	pi.texture = load("res://assets/ui/icons/play.svg")
	pi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pi.custom_minimum_size = Vector2(18, 18)
	pi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pi.modulate = TsColors.GOLD
	pi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pl.add_child(pi)
	var pt := _label(pl, _t("s11.row_play"), TsFonts.body_bold(), 18, TsColors.GOLD)
	_vc(pt)
	b.pressed.connect(_on_play.bind(eid))
	b.set_meta("entry_id", eid)
	_row_buttons.append(b)
	return b


func _vc(l: Label) -> void:
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL


func _on_entry_verified(entry_id: String, verified: int, _matched: bool) -> void:
	if not _verified_labels.has(entry_id):
		return
	var pair: Array = _verified_labels[entry_id]
	if not is_instance_valid(pair[0]):
		return
	(pair[0] as Label).text = str(verified)
	(pair[0] as Label).modulate.a = 1.0 if verified > 0 else 0.4
	(pair[1] as TextureRect).modulate = TsColors.HEAL if verified > 0 else Color(1, 1, 1, 0.3)


## フォーカス：ランキングの行（上下）→ 最後の行の下で CHALLENGE。
func _link_focus() -> void:
	var prev: Control = null
	for b: Control in _row_buttons:
		if prev:
			prev.focus_neighbor_bottom = prev.get_path_to(b)
			b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(_btn)
		prev = b
	if prev:
		prev.focus_neighbor_bottom = prev.get_path_to(_btn)
		_btn.focus_neighbor_top = _btn.get_path_to(prev)
		_btn.focus_neighbor_left = _btn.get_path_to(prev)
	else:
		_btn.focus_neighbor_top = _btn.get_path_to(_btn)
		_btn.focus_neighbor_left = _btn.get_path_to(_btn)
	_btn.focus_neighbor_right = _btn.get_path_to(_btn)
	_btn.focus_neighbor_bottom = _btn.get_path_to(_btn)


func _on_play(entry_id: String) -> void:
	if entry_id == "" or _busy:
		return
	var save: Node = _n("SaveData")
	var rep := ChallengeVerifier.cached_replay(save, entry_id)
	if rep.is_empty():
		_busy = true
		_set_status(_t("s11.loading"))
		var r := await api.replay(entry_id)
		_busy = false
		if not is_inside_tree():
			return
		if ChallengeApi.is_error(r):
			_set_status(_t("s11.replay_error") + "：" + api.error_text(r), true)
			return
		r.erase("_status")
		rep = r
		ChallengeVerifier.remember_replay(save, rep)
	_set_status("")
	_n("App").goto(&"s12", {"tab": "challenger", "replay": rep})


# ================================================================ 挑戦

func _attempts_left() -> int:
	var me: Dictionary = current.get("me", {}) if current.get("me") is Dictionary else {}
	return int(me.get("attemptsLeft", 0))


func _active_attempt() -> String:
	var me: Dictionary = current.get("me", {}) if current.get("me") is Dictionary else {}
	return ChallengeSession.sval(me.get("activeAttemptId"))


func _closed() -> bool:
	return _ends_at > 0 and int(Time.get_unix_time_from_system() * 1000.0) >= _ends_at


func _update_button() -> void:
	var resume := state == &"ready" and _active_attempt() != ""
	_btn.title_jp = _t("s11.btn_resume_jp") if resume else _t("s11.btn_jp")
	var deck_ok: bool = (_n("SaveData").d["deck"] as Array).size() == 5
	_btn.disabled = state != &"ready" or _closed() or (not resume and _attempts_left() <= 0) or not deck_ok or _busy
	if state == &"ready" and not _busy:
		if not deck_ok:
			_set_status(_t("s11.need_deck"))
		elif not resume and _attempts_left() <= 0:
			_set_status(_t("s11.no_attempts"))
	_btn.queue_redraw()


func _update_deadline() -> void:
	if state != &"ready" or _ends_at <= 0:
		_deadline.text = "—"
		return
	var left := int((_ends_at - int(Time.get_unix_time_from_system() * 1000.0)) / 1000)
	if left <= 0:
		_deadline.text = _t("s11.closed")
		_update_button()
		return
	_deadline.text = _t("s11.deadline_fmt", [left / 86400, (left % 86400) / 3600, (left % 3600) / 60])


func _on_challenge() -> void:
	if _busy or state != &"ready" or _btn.disabled or _dialog != null:
		return
	var save: Node = _n("SaveData")
	if str(save.d["player"].get("displayName", "")).strip_edges() == "":
		# 表示名は挑戦するときに決める（ランキングに出る名前）
		_start_after_name = true
		_show_name_dialog()
		return
	_busy = true
	_update_button()
	_set_status(_t("s11.starting"))
	var sess := ChallengeSession.new(api, data, save)
	var deck: Array = (save.d["deck"] as Array).duplicate()
	var r := await sess.begin(current, str(save.d.get("leaderId", "lumia")), deck)
	if not is_inside_tree():
		return
	if ChallengeApi.is_error(r):
		_busy = false
		_set_status(api.error_text(r), true)
		_update_button()
		if ChallengeApi.is_retryable(r) and ChallengeApi.error_code(r) == ChallengeApi.NET_ERR:
			_show_offline(false)
		return
	var lineup := sess.champion_lineup()
	var flow := MatchFlow.start_challenge(sess, lineup, sess.match_seed, sess.first_round, sess.first_placements)
	sess.restore_rounds(flow.controller)
	var app: Node = _n("App")
	app.match_state["challenge_current"] = current
	app.match_state["challenge_session"] = sess
	app.goto(&"s05", {"mode": &"challenge"})


# ================================================================ 送信待ち

func _resend_pending(silent_fail: bool) -> void:
	var save: Node = _n("SaveData")
	if not ChallengeSession.has_pending(save):
		_resend_btn.visible = false
		return
	var r := await ChallengeSession.resend(api, save, str(current.get("weekId", "")))
	if not is_inside_tree():
		return
	if r.is_empty():
		_resend_btn.visible = false
		return
	if ChallengeApi.is_error(r):
		if ChallengeSession.has_pending(save):
			_set_status(_t("s11.pending") + ("" if silent_fail else "：" + api.error_text(r)), true)
			_resend_btn.visible = true
		else:
			_set_status(api.error_text(r), true)
			_resend_btn.visible = false
		return
	_resend_btn.visible = false
	if str(r.get("kind", "")) == "submit" and r.has("rank"):
		_n("Toast").show_message(_t("s11.resent", [int(r.get("rank", 0))]))
	elif str(r.get("kind", "")) == "round":
		_n("Toast").show_message(_t("s11.resent_round"))


func _on_resend() -> void:
	if _busy:
		return
	_busy = true
	await _resend_pending(false)
	_busy = false
	if is_inside_tree() and not ChallengeSession.has_pending(_n("SaveData")):
		_load()


# ================================================================ オフライン

func _show_offline(no_url: bool) -> void:
	state = &"offline"
	_conn.text = _t("s11.conn.offline")
	_conn.add_theme_color_override("font_color", PINK_SOFT)
	_champ_name.text = _t("s11.offline")
	_champ_name.visible = true
	_champ_leader.text = ""
	_challengers.text = "—"
	_defeated.text = "—"
	_champ_me.visible = false
	for c in _deck_row.get_children():
		c.queue_free()
	_portrait.modulate = Color(0.55, 0.5, 0.55, 0.8)
	_subtitle.text = _t("s11.subtitle", [_t("s11.offline")])
	_tris.filled = 0
	_tris.queue_redraw()
	_attempts_num.text = "— / 5"
	_deadline.text = "—"
	_show_panel_message(_t("s11.offline_nourl") if no_url else _t("s11.offline_body"), _t("s11.offline_title"), not no_url)
	_update_button()
	if not no_url and _row_buttons.size() > 0:
		(_row_buttons[0] as Control).grab_focus()


# ================================================================ 表示名ダイアログ

func _show_name_dialog() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	add_child(dim)
	_place(dim, 0, 0, 1, 1, 0, 0, 0, 0)
	_dialog = dim
	var cc := CenterContainer.new()
	dim.add_child(cc)
	_place(cc, 0, 0, 1, 1, 0, 0, 0, 0)
	var p := TsKit.frame_panel(48, 0.97)
	p.custom_minimum_size = Vector2(760, 0)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	_label(v, _t("s11.name.title"), TsFonts.jp_display(), 32, PINK)
	var body := _label(v, _t("s11.name.body"), TsFonts.body(), 20, TsColors.TEXT_DIM)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_edit = LineEdit.new()
	_name_edit.max_length = 12
	_name_edit.placeholder_text = _t("s11.name.placeholder")
	_name_edit.add_theme_font_override("font", TsFonts.body_bold())
	_name_edit.add_theme_font_size_override("font_size", 30)
	_name_edit.custom_minimum_size = Vector2(0, 64)
	v.add_child(_name_edit)
	_name_edit.text_submitted.connect(func(_s: String) -> void: _on_name_ok())
	_name_err = _label(v, "", TsFonts.body_bold(), 20, PINK_SOFT)
	_name_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	var cancel := SlabButton.new()
	cancel.variant = &"dark"
	cancel.title_jp = _t("s11.name.cancel")
	cancel.jp_size = 22
	cancel.custom_minimum_size = Vector2(220, 72)
	row.add_child(cancel)
	cancel.pressed.connect(_close_name_dialog)
	var ok := SlabButton.new()
	ok.variant = &"gold"
	ok.title_jp = _t("s11.name.ok")
	ok.jp_size = 22
	ok.custom_minimum_size = Vector2(260, 72)
	row.add_child(ok)
	ok.pressed.connect(_on_name_ok)
	_name_edit.focus_neighbor_bottom = _name_edit.get_path_to(ok)
	ok.focus_neighbor_top = ok.get_path_to(_name_edit)
	cancel.focus_neighbor_top = cancel.get_path_to(_name_edit)
	ok.focus_neighbor_left = ok.get_path_to(cancel)
	cancel.focus_neighbor_right = cancel.get_path_to(ok)
	_name_edit.grab_focus()


func _on_name_ok() -> void:
	if _busy or _dialog == null:
		return
	var name := _name_edit.text.strip_edges()
	if name.length() < 1 or name.length() > 12:
		_name_err.text = _t("s11.name.err.length")
		return
	_busy = true
	_name_err.text = _t("s11.loading")
	var has_token := str(_n("SaveData").d["challenge"].get("token", "")) != ""
	var r: Dictionary
	if has_token:
		r = await api.rename(name)
	else:
		r = await api.register(name)
	_busy = false
	if not is_inside_tree():
		return
	if ChallengeApi.is_error(r):
		var e: Dictionary = r["error"]
		var det: Dictionary = e.get("details", {})
		if str(det.get("field", "")) == "displayName":
			var reason := str(det.get("reason", ""))
			var key := "s11.name.err." + reason
			_name_err.text = _t(key) if data.texts.has(key) else api.error_text(r)
		else:
			_name_err.text = api.error_text(r)
		return
	_n("SaveData").d["player"]["displayName"] = name
	_n("SaveData").save()
	_close_name_dialog()
	if _start_after_name:
		_start_after_name = false
		_on_challenge()


func _close_name_dialog() -> void:
	if _dialog:
		_dialog.queue_free()
	_dialog = null
	_start_after_name = false
	_btn.grab_focus()


# ================================================================ 入力

func _set_status(text: String, warn: bool = false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", PINK_SOFT if warn else Color(TsColors.TEXT, 0.85))


func _go_back() -> void:
	_n("AudioBus").play_se(&"ui_cancel")
	_n("App").back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _dialog != null:
			_close_name_dialog()
		else:
			_go_back()
	elif event.is_action_pressed("act_secondary") and _dialog == null:
		var f := get_viewport().gui_get_focus_owner()
		if f and f.has_meta("entry_id"):
			get_viewport().set_input_as_handled()
			_on_play(str(f.get_meta("entry_id")))


func _input(event: InputEvent) -> void:
	# Space＝挑戦（入力欄・ランキング行にフォーカスがあるときはそちらの操作）
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_SPACE:
		if _dialog != null:
			return
		var f := get_viewport().gui_get_focus_owner()
		if f and (f is LineEdit or f.has_meta("entry_id")):
			return
		get_viewport().set_input_as_handled()
		_on_challenge()


# ================================================================ 部品

## 残り回数の三角 5 つ（wireframes の .tri）。
class TriRow extends Control:
	var filled: int = 0
	var total: int = 5

	func _draw() -> void:
		var w := 34.0
		var h := 30.0
		var gap := 10.0
		var y0 := (size.y - h) / 2.0
		for i in total:
			var x := i * (w + gap)
			var pts := PackedVector2Array([Vector2(x + w / 2.0, y0), Vector2(x + w, y0 + h), Vector2(x, y0 + h)])
			if i < filled:
				if i == 0:
					for k in range(4, 0, -1):
						var g := float(k) * 2.5
						var gp := PackedVector2Array([Vector2(x + w / 2.0, y0 - g), Vector2(x + w + g, y0 + h + g * 0.6), Vector2(x - g, y0 + h + g * 0.6)])
						draw_colored_polygon(gp, Color(TsColors.ENEMY, 0.12))
				draw_colored_polygon(pts, TsColors.ENEMY)
			else:
				draw_colored_polygon(pts, Color(TsColors.ENEMY, 0.2))


## ランキングのパネル（codex 製のパネル枠を薄い薔薇色に染める）。
class RedPanel extends PanelContainer:
	func _ready() -> void:
		add_theme_stylebox_override("panel", TsKit.frame_style(40))
		self_modulate = Color(1.0, 0.86, 0.9, 0.95)
