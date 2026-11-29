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

	var bgc := VsBg.new()
	add_child(bgc)
	U.fill(bgc)
	var gl := U.radial(self, Color(0.37, 0.83, 1.0, 0.42))
	U.pos_mid(gl, 480 - 700, 54, 1400, 1400)
	var gr := U.radial(self, Color(1.0, 0.24, 0.37, 0.45))
	U.pos_mid(gr, 1498 - 700, -54, 1400, 1400)

	# 立ち絵（下端アンカー）
	var me_path := U.leader_asset(StringName(str(SaveData.d.get("leaderId", "lumia"))), "pose_vs")
	var mw := U.aspect_w(me_path, 960)
	var mglow := U.radial(self, Color(0.37, 0.83, 1.0, 0.35))
	U.pos_bl(mglow, 40 + mw / 2.0 - 380, 60, 760, 900)
	var me := U.image(self, me_path)
	U.pos_bl(me, 40, 0, mw, 960)
	var rglow := U.radial(self, Color(1.0, 0.24, 0.37, 0.5))
	U.pos_br(rglow, 40 + mw / 2.0 - 380, 60, 760, 900)
	rival_art = U.image(self, me_path)
	U.pos_br(rival_art, 40, 0, mw, 960)
	rival_art.flip_h = true
	rival_art.modulate = Color(0.78, 0.7, 0.72)

	# 中央の光の線（斜め）
	var beam := Beam.new()
	add_child(beam)
	U.fill(beam)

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

	var top := U.label(self, U.t("s05.mode_challenge") if challenge else U.t("s05.mode_normal"), U.spaced(TsFonts.body(), 5), 18, Color(TsColors.TEXT, 0.8))
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.pos_tc(top, 0, 36, 800, 30)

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

	# 相手のデッキ（公開）
	var rd := U.vbox(self, 12)
	U.pos_br(rd, 72, 210, 780, 230)
	var rh := U.hbox(rd, 14)
	rh.alignment = BoxContainer.ALIGNMENT_END
	U.label(rh, "RIVAL DECK", U.spaced(U.en(500), 5), 24, TsColors.ENEMY_SOFT)
	U.label(rh, U.t("s05.deck_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.8))
	deck_row = U.hbox(rd, 12)
	deck_row.custom_minimum_size = Vector2(780, 180)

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
		var cv := CardView.new()
		cv.compact = true
		cv.custom_minimum_size = Vector2(146, 180)
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


## 左右分割の背景（自分：青、相手：赤）＋斜めの細線。
class VsBg extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), TsColors.INK)
		var a := Color("#0A2340")
		var b := Color("#060C18")
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.62, 0), Vector2(w * 0.40, h), Vector2(0, h)]), PackedColorArray([a, a.lerp(b, 0.5), b, a.lerp(b, 0.5)]))
		var c := Color("#2A0A16")
		var e := Color("#0C0509")
		draw_polygon(PackedVector2Array([Vector2(w * 0.62, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.40, h)]), PackedColorArray([c, c.lerp(e, 0.4), e, c.lerp(e, 0.6)]))
		var x := -h
		while x < w + h:
			draw_line(Vector2(x, h), Vector2(x + h * 0.47, 0), Color(1, 1, 1, 0.035), 4.0)
			x += 64


## 中央の斜めの光の線。
class Beam extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var top := Vector2(w * 0.565, 0)
		var bot := Vector2(w * 0.43, h)
		for i in range(6, 0, -1):
			draw_line(top, bot, Color(0.91, 0.78, 0.48, 0.06), float(i * 8))
		draw_line(top, bot, Color("#FFF1C9"), 10.0, true)
		draw_line(top, bot, Color.WHITE, 4.0, true)
