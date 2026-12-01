extends ScreenBase
## S01 ホーム（UI_SPEC S01 / wireframes #s01）。

const U = preload("res://scenes/s01_home/ui_build.gd")

var btn_battle: SlabButton
var btn_training: SlabButton
var btn_challenge: SlabButton
var btn_deck: SlabButton
var btn_history: SlabButton
var btn_leader: Button
var btn_settings: SlabButton
var btn_quit: SlabButton
var btn_sys_settings: SlabButton


func _build() -> void:
	AudioBus.play_bgm(&"bgm_title")
	var d := U.data()
	var leader_id := StringName(str(SaveData.d.get("leaderId", "lumia")))
	var leader := d.leader(leader_id)
	var deck_ok: bool = SaveData.d.get("deck", []).size() == 5

	# 背景（codex 製のキービジュアル背景。assets/ui/bg/bg_home_v3.jpg）。ゆっくり寄るだけ
	var bg := U.image(self, "res://assets/ui/bg/bg_home_v3.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)
	bg.pivot_offset = Vector2(576, 300)
	var bt := bg.create_tween().set_loops()
	bt.tween_property(bg, "scale", Vector2(1.04, 1.04), 14.0).set_trans(Tween.TRANS_SINE)
	bt.tween_property(bg, "scale", Vector2.ONE, 14.0).set_trans(Tween.TRANS_SINE)

	# 立ち絵（下端アンカー、下 25% をフェード）
	var art_path := U.leader_asset(leader_id, "keyart")
	var aw := U.aspect_w(art_path, 960)
	var art := U.image(self, art_path)
	U.pos_bl(art, 544, 0, aw, 960)
	U.fade_bottom(art, 0.75)
	# 立ち絵そのものもリーダー変更へ（ホバーで明るく）。フォーカスは下の名札（btn_leader）が受ける。
	var art_hit := Button.new()
	art_hit.flat = true
	art_hit.focus_mode = Control.FOCUS_NONE
	art_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		art_hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	add_child(art_hit)
	U.pos_bl(art_hit, 544 + aw * 0.22, 140, aw * 0.56, 800)
	art_hit.pressed.connect(_open_leader)


	# ロゴ
	var title_shadow := U.radial(self, Color(0.015, 0.025, 0.05, 0.78), 0.30)
	U.pos_tl(title_shadow, -350, -115, 1250, 430)
	var logo := U.image(self, "res://assets/ui/logo/title_logo_v3.png")
	U.pos_tl(logo, 52, 48, 540, 80)

	# プレイヤー表示（押すと設定）
	btn_settings = U.slab(self, &"dark")
	U.pos_tr(btn_settings, 72, 52, 470, 80)
	var prow := U.hbox(btn_settings, 18)
	U.fill(prow)
	prow.offset_left = 44
	prow.offset_right = -44
	var band := d.band_of(SaveData.rp())
	var badge := U.image(prow, U.rank_tex_path(band))
	badge.custom_minimum_size = Vector2(52, 52)
	var pcol := U.vbox(prow, -2)
	pcol.alignment = BoxContainer.ALIGNMENT_CENTER
	pcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.label(pcol, U.player_name(), TsFonts.body_bold(), 22)
	U.label(pcol, "%s　%s RP" % [String(band).to_upper(), U.num(SaveData.rp())], U.en(500), 18, TsColors.GOLD)
	var gear := U.image(prow, "res://assets/ui/icons/settings.svg")
	gear.custom_minimum_size = Vector2(28, 28)
	gear.modulate = Color(1, 1, 1, 0.85)
	btn_settings.pressed.connect(func() -> void: App.goto(&"s10"))

	# BATTLE
	btn_battle = U.slab(self, &"gold")
	U.pos_tr(btn_battle, 0, 200, 880, 210)
	btn_battle.rotation_degrees = -3.0
	U.at(U.label(btn_battle, "BATTLE", U.en(), 132, TsColors.NAVY), 90, -12)
	U.at(U.label(btn_battle, U.t("s01.battle_jp"), U.spaced(TsFonts.jp_display(), 8), 26, TsColors.NAVY), 96, 150)
	var br := U.vbox(btn_battle, 0)
	U.pos_tr(br, 120, 60, 320, 90)
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	if not deck_ok:
		var b1 := U.label(br, U.t("s01.need_deck"), TsFonts.body_bold(), 18, TsColors.NAVY)
		b1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn_battle.disabled = not deck_ok
	btn_battle.pressed.connect(_start_battle)

	# CHALLENGE
	btn_challenge = U.slab(self, &"dark")
	btn_challenge.accent_left = true
	U.pos_tr(btn_challenge, 0, 432, 800, 150)
	U.at(U.label(btn_challenge, "CHALLENGE", U.en(), 72, TsColors.ENEMY_SOFT), 80, 8)
	U.at(U.label(btn_challenge, U.t("s01.challenge_jp"), U.spaced(TsFonts.jp_display(), 5), 20), 84, 106)
	var cr := U.vbox(btn_challenge, 10)
	U.pos_tr(cr, 110, 30, 340, 90)
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	var cur: Dictionary = App.match_state.get("challenge_current", {}) if App.match_state.get("challenge_current") is Dictionary else {}
	var tris := Tris.new()
	tris.custom_minimum_size = Vector2(150, 22)
	tris.size_flags_horizontal = Control.SIZE_SHRINK_END
	cr.add_child(tris)
	var dl := U.label(cr, "", TsFonts.body(), 18, Color(TsColors.TEXT, 0.8))
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn_challenge.disabled = not deck_ok
	btn_challenge.pressed.connect(func() -> void: App.goto(&"s11"))

	btn_training = U.slab(self, &"dark")
	U.pos_tr(btn_training, 24, 598, 766, 112)
	U.at(U.label(btn_training, "TRAINING", U.en(), 56, Color("#8EE2DC")), 78, -2)
	U.at(U.label(btn_training, U.t("s01.training_jp"), U.spaced(TsFonts.jp_display(), 5), 22), 82, 72)
	btn_training.pressed.connect(func() -> void: App.goto(&"s13"))

	# DECK / HISTORY
	btn_deck = _small(U.t("s01.deck_en"), U.t("s01.deck_jp"))
	U.pos_tr(btn_deck, 420, 728, 330, 118)
	btn_deck.pressed.connect(func() -> void: App.goto(&"s03"))
	btn_history = _small(U.t("s01.history_en"), U.t("s01.history_jp"))
	U.pos_tr(btn_history, 72, 728, 330, 118)
	btn_history.pressed.connect(func() -> void: App.goto(&"s12"))

	# リーダーの名札（立ち絵の下）。押す・立ち絵を押すで S02
	var plate := LeaderPlate.new()
	plate.leader_name = leader.name if leader else String(leader_id)
	var title_key := "s02.%s.title" % leader_id
	var title_txt := U.t(title_key)
	plate.title = "" if title_txt == title_key else title_txt
	plate.change_text = U.t("s01.leader_change_short")
	add_child(plate)
	U.pos_bl(plate, 544 + aw / 2.0 - 320, 118, 640, 146)
	plate.pressed.connect(_open_leader)
	btn_leader = plate
	var hl := func(on: bool) -> void:
		plate.art_hover = on
		art.modulate = Color(1.12, 1.1, 1.05) if on else Color.WHITE
	art_hit.mouse_entered.connect(hl.bind(true))
	art_hit.mouse_exited.connect(hl.bind(false))
	plate.mouse_entered.connect(hl.bind(true))
	plate.mouse_exited.connect(hl.bind(false))
	plate.focus_entered.connect(hl.bind(true))
	plate.focus_exited.connect(hl.bind(false))

	# 終了（確認ダイアログは Esc／B と同じ）
	btn_quit = U.slab_row(self, &"dark", "", U.t("s01.quit_jp"), 46, 20, "res://assets/ui/icons/close.svg")
	U.pos_tr(btn_quit, 72, 866, 240, 64)
	btn_quit.pressed.connect(_cancel)
	# 設定（終了と対のシステムボタン）
	btn_sys_settings = U.slab_row(self, &"dark", "", U.t("s01.settings_jp"), 46, 20, "res://assets/ui/icons/settings.svg")
	U.pos_tr(btn_sys_settings, 72 + 240 + 18, 866, 240, 64)
	btn_sys_settings.pressed.connect(func() -> void: App.goto(&"s10"))

	# 今週のチャンピオン（ティッカー）
	var tk := U.image(self, "res://assets/ui/frames/ribbon_red.png", TextureRect.STRETCH_SCALE)
	tk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	U.pos_bl(tk, 0, 48, 1180, 60)
	var trow := U.hbox(tk, 24)
	U.fill(trow)
	trow.offset_left = 72
	U.label(trow, "THIS WEEK'S CHAMPION", U.spaced(U.en(), 2), 22).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ttxt := U.label(trow, "", TsFonts.body(), 18)
	ttxt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var rv := U.label(self, U.t("s01.rules", [d.rules_version()]), TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
	rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	U.pos_br(rv, 72, 52, 500, 30)

	# チャレンジ情報（S11 側が App.match_state["challenge_current"] に入れる。無ければオフライン）
	if cur.is_empty():
		# チャレンジの情報が無いとき（オフライン）は何も出さない：残り回数・締切・ティッカーを隠す
		tris.visible = false
		dl.visible = false
		tk.visible = false
	else:
		var champ: Dictionary = cur.get("champion", {})
		var me: Dictionary = cur.get("me", {})
		tris.total = 5
		tris.filled = int(me.get("attemptsLeft", SaveData.d["challenge"].get("attemptsLeftCache", 5)))
		var remain := int((float(cur.get("endsAt", 0)) / 1000.0) - Time.get_unix_time_from_system())
		remain = maxi(remain, 0)
		dl.text = U.t("s01.deadline", ["%dD %02d:%02d" % [remain / 86400, (remain % 86400) / 3600, (remain % 3600) / 60]])
		ttxt.text = U.t("s01.ticker", [str(champ.get("name", "—")), int(champ.get("challengers", 0)), int(champ.get("defeatedBy", 0))])

	# フォーカス：BATTLE → CHALLENGE → TRAINING → DECK/HISTORY → リーダー変更（上下）。上端から設定へ。
	U.nb(btn_settings, btn_battle, null, null, btn_battle)
	U.nb(btn_battle, null, btn_settings, null, btn_challenge)
	U.nb(btn_challenge, null, btn_battle, null, btn_training)
	U.nb(btn_training, null, btn_challenge, null, btn_deck)
	U.nb(btn_deck, btn_leader, btn_training, btn_history, btn_sys_settings)
	U.nb(btn_history, btn_deck, btn_training, null, btn_quit)
	U.nb(btn_sys_settings, btn_leader, btn_deck, btn_quit, btn_settings)
	U.nb(btn_quit, btn_sys_settings, btn_history, null, btn_settings)
	U.nb(btn_leader, null, btn_battle, btn_deck, null)
	initial_focus = btn_battle if deck_ok else btn_deck

	U.hint_bar(self, [["a", U.t("hint.accept")], ["b", U.t("s01.hint_quit")]])


func _small(en: String, jp: String) -> SlabButton:
	var b := U.slab(self, &"dark")
	U.at(U.label(b, en, U.en(), 46, TsColors.GOLD), 60, 12)
	U.at(U.label(b, jp, U.spaced(TsFonts.body(), 3), 18), 62, 76)
	return b


func _open_leader() -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s02")


func _start_battle() -> void:
	if btn_battle.disabled:
		AudioBus.play_se(&"ui_denied")
		return
	AudioBus.play_se(&"ui_confirm")
	MatchFlow.start_normal()
	App.goto(&"s05")


func _primary() -> void:
	_start_battle()


func _cancel() -> void:
	U.confirm(self, U.t("s01.quit_confirm"), func() -> void: get_tree().quit())


## ホバー・フォーカス・立ち絵のホバー（art_hover）で金に光る。
class LeaderPlate extends Button:
	const PLATE := preload("res://assets/ui/frames/nameplate.png")
	var leader_name := ""
	var title := ""
	var change_text := ""
	var art_hover := false:
		set(v):
			art_hover = v
			queue_redraw()

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	## 名札の画像（codex 製 assets/ui/frames/nameplate.png）に文字を置く。右 20% は「変更」の札。
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var on := art_hover or has_focus() or is_hovered()
		draw_texture_rect(PLATE, Rect2(0, 0, w, h), false, Color(1.25, 1.2, 1.1) if on else Color.WHITE)
		var f_jp := TsFonts.jp_display()
		var by := h * 0.62
		var nx := w * 0.085
		draw_string(f_jp, Vector2(nx, by), leader_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, TsColors.LIGHT if on else TsColors.TEXT)
		if title != "":
			var nw := f_jp.get_string_size(leader_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
			draw_string(TsFonts.body_bold(), Vector2(nx + nw + 18, by - 2), title, HORIZONTAL_ALIGNMENT_LEFT, w * 0.78 - (nx + nw + 18), 22, Color(TsColors.TEXT, 0.85))
		# 「変更」の札（画像の右の枠の中）
		var f_chip := TsFonts.body_bold()
		var cw := f_chip.get_string_size("▶ " + change_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var cx := w * 0.875 - cw / 2.0
		draw_string(f_chip, Vector2(cx, h * 0.58), "▶ " + change_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, TsColors.LIGHT if on else TsColors.GOLD)


## 残り回数の三角（ART_DIRECTION §2：三角のシグネチャ）。
class Tris extends Control:
	var total := 5:
		set(v):
			total = v
			queue_redraw()
	var filled := 5:
		set(v):
			filled = v
			queue_redraw()

	func _draw() -> void:
		var w := 22.0
		var h := 20.0
		var gap := 8.0
		var x := size.x - (w * total + gap * (total - 1))
		for i in total:
			var c := TsColors.ENEMY if i < filled else Color(1, 1, 1, 0.18)
			draw_colored_polygon(PackedVector2Array([Vector2(x + w / 2.0, 0), Vector2(x + w, h), Vector2(x, h)]), c)
			x += w + gap


