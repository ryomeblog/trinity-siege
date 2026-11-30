extends ScreenBase
## S05 マッチング（VS）（UI_SPEC S05 / wireframes #s05）。App.match_state["flow"] を読む。

const U = preload("res://scenes/s01_home/ui_build.gd")

var flow: MatchFlow
var btn_quit: SlabButton
var btn_reroll: SlabButton
var btn_start: SlabButton
var rival_name: Label
var rival_band: Label
var rival_badge: TextureRect
var rival_art: TextureRect
var deck_row: HBoxContainer


func _build() -> void:
	AudioBus.play_bgm(&"bgm_vs")
	flow = App.match_state.get("flow") as MatchFlow
	if flow == null:
		flow = MatchFlow.start_normal()
	var challenge := flow.mode == &"challenge"
	var d := U.data()

	# 背景は codex の画像（左＝自陣の氷青、右＝敵陣の薔薇朱、境界の細い光）
	var bgc := U.image(self, "res://assets/ui/bg/bg_vs.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bgc)

	# 立ち絵（下端アンカー）
	var me_path := U.leader_asset(StringName(str(SaveData.d.get("leaderId", "lumia"))), "pose_vs")
	var mw := U.aspect_w(me_path, 960)
	var me := U.image(self, me_path)
	U.pos_bl(me, 40, 0, mw, 960)
	rival_art = U.image(self, me_path)
	U.pos_br(rival_art, 40, 0, mw, 960)
	rival_art.flip_h = true
	rival_art.modulate = Color(0.78, 0.7, 0.72)

	var vs := U.label(self, "VS", U.en(), 300, TsColors.LIGHT)
	U.glow(vs, Color(TsColors.GOLD, 0.6), 30)
	U.pos_mid(vs, 760, -30, 420, 420)
	vs.pivot_offset = Vector2(210, 210)
	vs.rotation_degrees = -8.0
	var vs_shadow := U.label(null, "VS", U.en(), 300, TsColors.NAVY)
	add_child(vs_shadow)
	move_child(vs_shadow, vs.get_index())
	U.pos_mid(vs_shadow, 770, -20, 420, 420)
	vs_shadow.pivot_offset = Vector2(210, 210)
	vs_shadow.rotation_degrees = -8.0

	var top := U.label(self, U.t("s05.mode_challenge") if challenge else U.t("s05.mode_normal"), TsFonts.body_bold(), 24, TsColors.LIGHT)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.glow(top, Color(0, 0, 0, 0.85), 10)
	U.pos_tc(top, 0, 32, 800, 36)

	# YOU
	var you := U.vbox(self, 0)
	U.pos_tl(you, 72, 60, 700, 160)
	U.label(you, "YOU", U.spaced(U.en(500), 7), 22, TsColors.ALLY)
	U.label(you, U.player_name(), TsFonts.jp_display(), 46)
	var yr := U.hbox(you, 10)
	var band := d.band_of(SaveData.rp())
	var yb := U.image(yr, U.rank_tex_path(band))
	yb.custom_minimum_size = Vector2(40, 40)
	U.label(yr, "%s %s RP" % [String(band).to_upper(), U.num(SaveData.rp())], U.en(500), 22)

	# RIVAL
	var rv := U.vbox(self, 0)
	U.pos_tr(rv, 72, 60, 800, 160)
	var rl := U.label(rv, "CHAMPION" if challenge else "RIVAL", U.spaced(U.en(500), 7), 22, TsColors.ENEMY_SOFT)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rival_name = U.label(rv, "", TsFonts.jp_display(), 46)
	rival_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var rr := U.hbox(rv, 10)
	rr.alignment = BoxContainer.ALIGNMENT_END
	rival_band = U.label(rr, "", U.en(500), 22)
	rival_badge = U.image(rr, "")
	rival_badge.custom_minimum_size = Vector2(40, 40)

	# 敵の編成（公開）：独立した暗い帯
	var band_pc := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.03, 0.06, 0.88)
	bsb.border_color = TsColors.ENEMY_SOFT
	bsb.border_width_top = 3
	bsb.content_margin_left = 24
	bsb.content_margin_right = 24
	bsb.content_margin_top = 14
	bsb.content_margin_bottom = 16
	band_pc.add_theme_stylebox_override("panel", bsb)
	add_child(band_pc)
	U.pos_br(band_pc, 0, 196, 900, 290)
	var rd := U.vbox(band_pc, 10)
	var rh := U.hbox(rd, 16)
	U.label(rh, U.t("s05.enemy_deck"), TsFonts.body_bold(), 24, TsColors.ENEMY_SOFT)
	var note := U.label(rh, U.t("s05.deck_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.85))
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	deck_row = U.hbox(rd, 14)
	deck_row.custom_minimum_size = Vector2(0, 200)

	# ボタン
	btn_quit = U.slab_row(self, &"dark", "", U.t("s05.quit"), 46, 20)
	U.pos_bl(btn_quit, 72, 64, 200, 84)
	btn_quit.pressed.connect(_cancel)
	btn_reroll = U.slab_row(self, &"dark", "", U.t("s05.reroll"), 46, 20)
	U.pos_bl(btn_reroll, 290, 64, 270, 84)
	btn_reroll.pressed.connect(_reroll)
	btn_reroll.visible = not challenge
	btn_start = U.slab_row(self, &"gold", "BATTLE START", "", 60, 20)
	U.pos_br(btn_start, 72, 56, 620, 116)
	btn_start.pressed.connect(_start)

	# フォーカス：BATTLE START 初期、左右で「やめる／別の相手」
	if challenge:
		U.chain_h([btn_quit, btn_start])
	else:
		U.chain_h([btn_quit, btn_reroll, btn_start])
	initial_focus = btn_start
	_refresh()
	var hints: Array = [["a", U.t("s05.hint_start")], ["b", U.t("s05.quit")]]
	U.hint_bar(self, hints)


func _refresh() -> void:
	var d := U.data()
	var opp := flow.opponent()
	if opp == null:
		return
	var challenge := flow.mode == &"challenge"
	rival_name.text = opp.name
	rival_art.texture = U.tex(U.leader_asset(opp.leader_id, "pose_vs"))
	if challenge:
		rival_band.text = U.t("s05.champion_label")
		rival_badge.visible = false
	else:
		rival_band.text = U.t("s05.rival_band", [String(opp.band).to_upper()])
		rival_badge.texture = U.tex(U.rank_tex_path(opp.band))
		rival_badge.visible = true
	for c in deck_row.get_children():
		c.queue_free()
	for uid: StringName in opp.deck:
		var cv := GameCard.new()
		cv.compact = true
		cv.custom_minimum_size = Vector2(151, 200)
		deck_row.add_child(cv)
		cv.bind(uid, &"normal")
		cv.focus_mode = Control.FOCUS_NONE
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _reroll() -> void:
	if flow.mode != &"normal":
		return
	AudioBus.play_se(&"ui_card_select")
	flow.reroll()
	_refresh()


func _start() -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s06")


func _primary() -> void:
	_start()


func _cancel() -> void:
	AudioBus.play_se(&"ui_cancel")
	if flow.mode == &"challenge":
		# 挑戦は進行中のまま残る（S11 の「挑戦を再開」で続ける）
		App.goto(&"s11", {}, false)
	else:
		App.match_state.erase("flow")
		App.home()
