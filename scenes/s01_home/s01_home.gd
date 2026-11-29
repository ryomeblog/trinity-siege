extends ScreenBase
## S01 ホーム（UI_SPEC S01 / wireframes #s01）。

const U = preload("res://scenes/s01_home/ui_build.gd")

var btn_battle: SlabButton
var btn_challenge: SlabButton
var btn_deck: SlabButton
var btn_history: SlabButton
var btn_leader: Button
var btn_settings: SlabButton


func _build() -> void:
	AudioBus.play_bgm(&"bgm_title")
	var d := U.data()
	var leader_id := StringName(str(SaveData.d.get("leaderId", "lumia")))
	var leader := d.leader(leader_id)
	var deck_ok: bool = SaveData.d.get("deck", []).size() == 5

	U.bg(self)
	var mc := MagicCircle.new()
	mc.tint = Color(1, 1, 1, 0.5)
	add_child(mc)
	U.pos_tl(mc, 150, 110, 860, 860)

	# 立ち絵（下端アンカー、下 25% をフェード）
	var art_path := U.leader_asset(leader_id, "keyart")
	var aw := U.aspect_w(art_path, 960)
	var halo := U.radial(self, Color(1.0, 0.88, 0.55, 0.30))
	U.pos_bl(halo, 310 + aw / 2.0 - 420, 60, 840, 900)
	var art := U.image(self, art_path)
	U.pos_bl(art, 310, 0, aw, 960)
	U.fade_bottom(art, 0.75)

	var vt := U.label(self, U.t("s01.leader_vertical", [String(leader_id).to_upper()]), U.spaced(U.serif(), 13), 22, Color(TsColors.GOLD, 0.75))
	U.pos_tl(vt, 126, 330, 600, 30)
	vt.rotation = PI / 2.0

	# ロゴ
	var emb := U.image(self, "res://assets/ui/emblem.svg")
	U.pos_tl(emb, 64, 44, 76, 76)
	var logo := U.label(self, "TRINITY SIEGE", U.spaced(U.serif(), 7), 46, TsColors.LIGHT)
	U.glow(logo, Color(TsColors.GOLD, 0.45), 14)
	U.pos_tl(logo, 158, 50, 700, 64)
	var tag := U.label(self, U.t("s01.tagline"), U.spaced(TsFonts.body(), 9), 18, Color(TsColors.TEXT, 0.75))
	U.pos_tl(tag, 248, 124, 700, 30)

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
	var costs: Array = d.rules.get("roundCosts", [10, 30])
	var b1 := U.label(br, U.t("s01.battle_desc") if deck_ok else U.t("s01.need_deck"), TsFonts.body_bold(), 18, TsColors.NAVY)
	b1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var b2 := U.label(br, "COST %d → %d" % [int(costs[0]), int(costs[costs.size() - 1])], U.en(), 22, TsColors.NAVY)
	b2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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

	# DECK / HISTORY
	btn_deck = _small(U.t("s01.deck_en"), U.t("s01.deck_jp"))
	U.pos_tr(btn_deck, 420, 604, 330, 118)
	btn_deck.pressed.connect(func() -> void: App.goto(&"s03"))
	btn_history = _small(U.t("s01.history_en"), U.t("s01.history_jp"))
	U.pos_tr(btn_history, 72, 604, 330, 118)
	btn_history.pressed.connect(func() -> void: App.goto(&"s12"))

	# リーダー変更
	btn_leader = Button.new()
	btn_leader.flat = true
	btn_leader.text = "▶  " + U.t("s01.leader_change", [leader.name if leader else String(leader_id)])
	btn_leader.add_theme_font_override("font", U.spaced(TsFonts.body(), 3))
	btn_leader.add_theme_font_size_override("font_size", 18)
	btn_leader.add_theme_color_override("font_color", TsColors.GOLD)
	btn_leader.add_theme_color_override("font_hover_color", TsColors.LIGHT)
	btn_leader.add_theme_color_override("font_focus_color", TsColors.LIGHT)
	btn_leader.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	btn_leader.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(btn_leader)
	U.pos_tr(btn_leader, 80, 744, 460, 48)
	btn_leader.pressed.connect(func() -> void: App.goto(&"s02"))

	# 今週のチャンピオン（ティッカー）
	var tk := Ticker.new()
	add_child(tk)
	U.pos_bl(tk, 0, 48, 1180, 56)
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
		tris.total = 5
		tris.filled = 0
		dl.text = U.t("common.offline")
		ttxt.text = U.t("s01.ticker_offline")
	else:
		var champ: Dictionary = cur.get("champion", {})
		var me: Dictionary = cur.get("me", {})
		tris.total = 5
		tris.filled = int(me.get("attemptsLeft", SaveData.d["challenge"].get("attemptsLeftCache", 5)))
		var remain := int((float(cur.get("endsAt", 0)) / 1000.0) - Time.get_unix_time_from_system())
		remain = maxi(remain, 0)
		dl.text = U.t("s01.deadline", ["%dD %02d:%02d" % [remain / 86400, (remain % 86400) / 3600, (remain % 3600) / 60]])
		ttxt.text = U.t("s01.ticker", [str(champ.get("name", "—")), int(champ.get("challengers", 0)), int(champ.get("defeatedBy", 0))])

	# フォーカス：BATTLE → CHALLENGE → DECK/HISTORY → リーダー変更（上下）。上端から設定へ。
	U.nb(btn_settings, btn_battle, null, null, btn_battle)
	U.nb(btn_battle, null, btn_settings, null, btn_challenge)
	U.nb(btn_challenge, null, btn_battle, null, btn_deck)
	U.nb(btn_deck, null, btn_challenge, btn_history, btn_leader)
	U.nb(btn_history, btn_deck, btn_challenge, null, btn_leader)
	U.nb(btn_leader, btn_deck, btn_history, null, btn_settings)
	initial_focus = btn_battle if deck_ok else btn_deck

	U.hint_bar(self, [["a", U.t("hint.accept")], ["b", U.t("s01.hint_quit")]])


func _small(en: String, jp: String) -> SlabButton:
	var b := U.slab(self, &"dark")
	U.at(U.label(b, en, U.en(), 46, TsColors.GOLD), 60, 12)
	U.at(U.label(b, jp, U.spaced(TsFonts.body(), 3), 18), 62, 76)
	return b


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


## 赤いティッカー帯（右端を斜めに切る）。
class Ticker extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var a := Color(1.0, 0.239, 0.369, 0.9)
		var b := Color(1.0, 0.239, 0.369, 0.5)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - 22, h), Vector2(0, h)]), PackedColorArray([a, b, b, a]))
