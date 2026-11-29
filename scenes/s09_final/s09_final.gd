extends ScreenBase
## S09 最終結果（UI_SPEC S09 / wireframes #s09）。flow.finish() で RP・称号・履歴・チャレンジ送信を確定して表示する。

const U = preload("res://scenes/s01_home/ui_build.gd")

var flow: MatchFlow
var btn_home: SlabButton
var btn_next: SlabButton
var btn_retry: SlabButton
var rows: Array[Button] = []
var rounds_box: VBoxContainer
var score_box: VBoxContainer
var status_label: Label
var record: Dictionary = {}


func _build() -> void:
	flow = App.match_state.get("flow") as MatchFlow
	var mc: MatchController = flow.controller if flow else null
	var fr := mc.final_result() if mc else -1
	var kind := "win" if fr == 0 else ("lose" if fr == 1 else "draw")
	AudioBus.play_bgm(&"bgm_victory" if fr == 0 else &"bgm_defeat")
	var challenge := flow != null and flow.mode == &"challenge"

	var bgc := U.RaysBg.new()
	bgc.center = Vector2(0.5, 0.4)
	bgc.ray_deg = 4.0
	bgc.period_deg = 14.0
	bgc.ray_color = Color(1.0, 0.945, 0.79, 0.09 if fr == 0 else 0.05)
	bgc.top_color = Color("#141A2C")
	bgc.bottom_color = TsColors.INK
	add_child(bgc)
	U.fill(bgc)
	var g1 := U.radial(self, Color(1.0, 0.886, 0.59, 0.45 if fr == 0 else 0.18))
	U.pos_tc(g1, 0, 432 - 450, 800 * 1.6, 900 * 1.6)
	g1.offset_top = 432 - 720
	g1.offset_bottom = 432 + 720
	var g2 := U.radial(self, Color(TsColors.GOLD, 0.25))
	U.pos_bc(g2, 0, -250, 2800, 1000)

	var mcirc := MagicCircle.new()
	mcirc.tint = Color(1, 1, 1, 0.6)
	add_child(mcirc)
	U.pos_tc(mcirc, 0, -40, 800, 800)

	var pose_path := U.leader_asset(mc.leader_id if mc else &"lumia", "pose_victory" if fr == 0 else "pose_vs")
	var pw := U.aspect_w(pose_path, 720)
	var pose := U.image(self, pose_path)
	U.pos_tc(pose, 600 + pw / 2.0 - 960, 40, pw, 720)
	U.fade_bottom(pose, 0.7)
	if fr != 0:
		pose.modulate = Color(0.55, 0.55, 0.62)

	var title := U.label(self, U.t("s09.%s" % kind), U.spaced(U.serif(), 15), 190, Color("#FFF6DC") if fr == 0 else Color(0.8, 0.82, 0.9))
	U.glow(title, Color(1.0, 0.886, 0.59, 0.7 if fr == 0 else 0.2), 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.pos_tc(title, 0, 630, 1920, 240)
	var tjp := U.label(self, U.t("s09.%s_jp" % kind), U.spaced(TsFonts.jp_display(), 18), 30, Color("#FFE7A8"))
	tjp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	U.pos_tc(tjp, 0, 846, 800, 44)

	# スコア・RP（左上）
	score_box = U.vbox(self, 0)
	U.pos_tl(score_box, 96, 120, 700, 400)
	U.lbl(score_box, "FINAL SCORE")
	var sr := U.hbox(score_box, 0)
	U.label(sr, str(mc.wins[0] if mc else 0), U.en(), 150, TsColors.ALLY)
	var dash := U.label(sr, " — ", U.en(), 90, Color(TsColors.TEXT, 0.4))
	dash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	U.label(sr, str(mc.wins[1] if mc else 0), U.en(), 150, TsColors.ENEMY_SOFT)
	U.label(score_box, U.t("s09.vs", [mc.opponent_name if mc else ""]), TsFonts.body(), 20)

	# ROUNDS（右上）
	rounds_box = U.vbox(self, 8)
	U.pos_tr(rounds_box, 96, 120, 560, 420)
	U.lbl(rounds_box, "ROUNDS")
	for i in 5:
		var b := RoundRow.new()
		b.custom_minimum_size = Vector2(560, 60)
		rounds_box.add_child(b)
		b.index = i + 1
		if mc and i < mc.rounds.size():
			var rd: Dictionary = mc.rounds[i]
			b.result = str(rd["result"])
			b.reason = _reason_text(rd)
			b.replay_text = U.t("s08.replay")
			b.pressed.connect(_replay.bind(i + 1))
			rows.append(b)
		else:
			b.result = ""
			b.reason = U.t("s09.not_played_challenge") if challenge else U.t("s09.not_played")
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 送信状態（チャレンジ）・注記（左下）
	status_label = U.label(self, "", TsFonts.body(), 18, Color(TsColors.TEXT, 0.75))
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	U.pos_bl(status_label, 96, 150, 520, 90)
	btn_retry = U.slab_row(self, &"red", "", U.t("s09.retry"), 46, 18)
	U.pos_bl(btn_retry, 96, 56, 300, 80)
	btn_retry.visible = false
	btn_retry.pressed.connect(_retry_submit)

	# ボタン（下端・中央）
	btn_home = U.slab_row(self, &"dark", "", U.t("s09.home"), 46, 20)
	U.pos_bc(btn_home, -230, 56, 280, 96)
	btn_home.pressed.connect(func() -> void: App.home())
	btn_next = U.slab_row(self, &"gold", "CHALLENGE" if challenge else "NEXT BATTLE", "", 42, 20)
	U.pos_bc(btn_next, 150, 56, 440, 96)
	btn_next.pressed.connect(_next)

	U.chain_h([btn_retry, btn_home, btn_next])
	U.nb(btn_home, null, rows[rows.size() - 1] if not rows.is_empty() else null, null, null)
	U.nb(btn_next, null, rows[rows.size() - 1] if not rows.is_empty() else null, null, null)
	if not rows.is_empty():
		U.chain_v(rows)
		for r in rows:
			U.nb(r, btn_home, null, btn_next, null)
		U.nb(rows[rows.size() - 1], null, null, null, btn_next)
	initial_focus = btn_next
	U.hint_bar(self, [["a", U.t("hint.accept")], ["x", U.t("s08.replay")]])
	_finish()


func _finish() -> void:
	if flow == null:
		return
	record = await flow.finish()
	if not is_inside_tree():
		return
	Achievements.release_pending()
	var d := U.data()
	if flow.mode == &"normal":
		var rp_row := U.hbox(score_box, 16)
		rp_row.custom_minimum_size = Vector2(0, 90)
		var band := d.band_of(flow.rp_after)
		var badge := U.image(rp_row, U.rank_tex_path(band))
		badge.custom_minimum_size = Vector2(64, 64)
		U.label(rp_row, "%s RP" % U.num(flow.rp_after), U.en(), 50).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var delta := int(record.get("rpDelta", 0))
		var dl := U.label(rp_row, U.signed(delta), U.en(), 30, TsColors.HEAL if delta > 0 else (TsColors.ENEMY_SOFT if delta < 0 else Color(TsColors.TEXT, 0.6)))
		dl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var before := d.band_of(flow.rp_before)
		if before != band:
			var up := d.band_ids().find(band) > d.band_ids().find(before)
			var rk := U.label(score_box, U.t("s09.rank_up" if up else "s09.rank_down", [U.t("rank.%s" % band)]), TsFonts.jp_display(), 28, TsColors.SPECIAL if up else TsColors.ENEMY_SOFT)
			U.glow(rk, Color(TsColors.GOLD, 0.5) if up else Color(0, 0, 0, 0.5), 12)
			rk.pivot_offset = Vector2(0, 20)
			rk.scale = Vector2(1.6, 1.6)
			rk.modulate.a = 0.0
			var tw := rk.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(rk, "scale", Vector2.ONE, 0.5)
			tw.parallel().tween_property(rk, "modulate:a", 1.0, 0.3)
			AudioBus.play_se(&"result_stamp")
	else:
		_show_submit(record.get("challengeSubmit", null))


func _show_submit(sres: Variant) -> void:
	btn_retry.visible = false
	if sres == null:
		status_label.text = U.t("s09.submit_none")
	elif sres is Dictionary and (sres as Dictionary).has("error"):
		status_label.text = U.t("s09.submit_failed")
		btn_retry.visible = true
	else:
		var rk := int((sres as Dictionary).get("rank", 0)) if sres is Dictionary else 0
		status_label.text = U.t("s09.submit_ok", [rk]) if rk > 0 else U.t("s09.submit_ok_norank")


func _retry_submit() -> void:
	if flow == null or flow.session == null:
		return
	status_label.text = U.t("s09.submitting")
	btn_retry.disabled = true
	var sres: Variant = await flow.session.submit()
	btn_retry.disabled = false
	record["challengeSubmit"] = sres
	_show_submit(sres)


func _reason_text(rd: Dictionary) -> String:
	var ds: Array = rd.get("destroyed", [0, 0])
	match str(rd.get("reason", "draw")):
		"main":
			var s := int(rd.get("ticks", 0)) / Fx.TPS
			return U.t("s09.reason.main", ["%d:%02d" % [s / 60, s % 60]])
		"towers":
			return U.t("s09.reason.towers", [int(ds[0]), int(ds[1])])
		"sudden":
			return U.t("s09.reason.sudden")
		_:
			return U.t("s09.reason.draw")


func _replay(n: int) -> void:
	# finish() 後は履歴の先頭がこの試合
	App.goto(&"s12", {"history_index": 0, "round": n} if not record.is_empty() else {"current_match": true, "round": n})


func _next() -> void:
	AudioBus.play_se(&"ui_confirm")
	if flow and flow.mode == &"challenge":
		App.goto(&"s11")
		return
	MatchFlow.start_normal()
	App.goto(&"s05")


func _primary() -> void:
	_next()


func _secondary() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is RoundRow and (f as RoundRow).result != "":
		_replay((f as RoundRow).index)
	elif not rows.is_empty():
		_replay(1)


func _cancel() -> void:
	App.home()


## ROUNDS の 1 行（平行四辺形）。押すとそのラウンドのリプレイ。
class RoundRow extends Button:
	var index := 1
	var result := ""
	var reason := ""
	var replay_text := ""

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([Vector2(10, 0), Vector2(w, 0), Vector2(w - 10, h), Vector2(0, h)])
		var bgc := Color(1, 1, 1, 0.05)
		var rc := TsColors.TEXT
		if result == "win":
			bgc = Color(TsColors.ALLY, 0.18)
			rc = TsColors.ALLY
		elif result == "lose":
			bgc = Color(TsColors.ENEMY, 0.18)
			rc = TsColors.ENEMY_SOFT
		elif result == "draw":
			bgc = Color(TsColors.GOLD, 0.14)
			rc = TsColors.GOLD
		if is_hovered() or has_focus():
			bgc = bgc.lightened(0.15)
		draw_colored_polygon(pts, bgc)
		if has_focus():
			var line := pts.duplicate()
			line.append(pts[0])
			draw_polyline(line, TsColors.GOLD, 3.0, true)
		var dim := 1.0 if result != "" else 0.45
		var en := preload("res://scenes/s01_home/ui_build.gd").en()
		var by := h / 2.0 + 9
		draw_string(en, Vector2(18, by), "R%d" % index, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(TsColors.TEXT, dim))
		var rtxt := "—" if result == "" else GameDataProvider.t("result.%s" % result)
		draw_string(en, Vector2(100, by), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(rc, dim))
		draw_string(TsFonts.body(), Vector2(200, by - 2), reason, HORIZONTAL_ALIGNMENT_LEFT, w - 340, 18, Color(TsColors.TEXT, dim))
		if replay_text != "":
			draw_string(TsFonts.body(), Vector2(w - 130, by - 2), replay_text, HORIZONTAL_ALIGNMENT_RIGHT, 110, 18, TsColors.GOLD)
