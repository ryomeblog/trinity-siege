extends ScreenBase
## S08 ラウンド結果（UI_SPEC S08 / wireframes #s08）。flow.controller.results[-1] / rounds[-1] を表示する。

const U = preload("res://scenes/s01_home/ui_build.gd")

var flow: MatchFlow
var btn_replay: SlabButton
var btn_next: SlabButton
var btn_retry: SlabButton
var btn_home: SlabButton
var status_label: Label
var round_no := 1


func _build() -> void:
	flow = App.match_state.get("flow") as MatchFlow
	Achievements.release_pending()
	var mc: MatchController = flow.controller if flow else null
	var res: BattleResult = mc.results[mc.results.size() - 1] if mc and not mc.results.is_empty() else null
	round_no = mc.rounds.size() if mc else 1
	var winner := res.winner if res else -1
	var kind := "win" if winner == 0 else ("lose" if winner == 1 else "draw")
	AudioBus.play_jingle(&"jgl_round_win" if winner == 0 else &"jgl_round_lose")
	var accent := TsColors.ALLY if winner == 0 else (TsColors.ENEMY if winner == 1 else TsColors.GOLD)

	var bgc := U.RaysBg.new()
	add_child(bgc)
	U.fill(bgc)
	var g1 := U.radial(self, Color(accent.r, accent.g, accent.b, 0.32))
	U.pos_tl(g1, 576 - 900, 486 - 600, 1800, 1200)
	var g2 := U.radial(self, Color(TsColors.GOLD, 0.16))
	U.pos_br(g2, 384 - 800, 216 - 500, 1600, 1000)

	var band := Band.new()
	band.color = accent
	add_child(band)
	U.pos_tl(band, -20, 300, 1200, 330)

	# 大見出し（−6° 傾け）
	var head := Control.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	U.pos_tl(head, 90, 250, 900, 400)
	head.pivot_offset = Vector2(0, 200)
	head.rotation_degrees = -6.0
	var rl := U.label(head, "ROUND %d" % round_no, U.spaced(U.en(500), 16), 40, TsColors.LIGHT)
	U.glow(rl, Color(accent, 0.8), 14)
	U.at(rl, 0, -10)
	var big_col := TsColors.NAVY if winner != 1 else Color.WHITE
	U.at(U.label(head, U.t("result.%s" % kind), U.en(), 250, big_col), -6, 0)
	U.at(U.label(head, U.t("s08.%s_jp" % kind), U.spaced(TsFonts.jp_display(), 10), 34, big_col), 14, 336)

	# 決着理由
	var rrow := U.hbox(self, 20)
	U.pos_tl(rrow, 110, 712, 900, 50)
	U.label(rrow, U.t("s08.reason_label"), TsFonts.body_bold(), 22, TsColors.GOLD).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if res:
		var reason_txt := U.t("s08.reason.%s" % res.reason, [_mmss(res.ticks)] if res.reason == &"main" else [])
		U.label(rrow, reason_txt, TsFonts.body(), 22).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.label(rrow, "%d — %d" % [res.destroyed[0], res.destroyed[1]], U.en(), 30)

	# ラウンドの菱形 5＋スコア
	var drow := U.hbox(self, 30)
	U.pos_tl(drow, 110, 806, 900, 70)
	for i in 5:
		var dm := Diamond.new()
		dm.custom_minimum_size = Vector2(66, 66)
		if mc and i < mc.rounds.size():
			var r: String = str(mc.rounds[i]["result"])
			dm.text = "W" if r == "win" else ("L" if r == "lose" else "D")
			dm.fill = TsColors.ALLY if r == "win" else (TsColors.ENEMY if r == "lose" else TsColors.GOLD)
			dm.glow = i == mc.rounds.size() - 1
		else:
			dm.text = str(i + 1)
		drow.add_child(dm)
	if mc:
		U.label(drow, "%d — %d" % [mc.wins[0], mc.wins[1]], U.en(), 44).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# 右パネル
	var panel := TsPanel.new()
	add_child(panel)
	U.pos_tr(panel, 72, 96, 660, 730)
	var pv := U.vbox(panel, 22)
	var tw := U.vbox(pv, 6)
	U.lbl(tw, "TOWERS")
	if res and mc:
		_tower_row(tw, U.t("s08.own"), false, res.tower_hp[0], mc.leader_id)
		_tower_row(tw, U.t("s08.enemy"), true, res.tower_hp[1], mc.lineup.leader_id)
	U.label(tw, U.t("s08.tower_note"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.6))

	var mvp_box := U.NoteBoxPlain.new()
	mvp_box.custom_minimum_size = Vector2(0, 182)
	pv.add_child(mvp_box)
	var mrow := U.hbox(mvp_box, 20)
	U.fill(mrow)
	mrow.offset_left = 16
	mrow.offset_top = 16
	mrow.offset_bottom = -16
	var mvp: Dictionary = res.mvp(0) if res else {}
	var face := U.image(mrow, U.face_path(StringName(str(mvp.get("unit", "")))) if not mvp.is_empty() else "")
	face.custom_minimum_size = Vector2(150, 150)
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var mv := U.vbox(mrow, 4)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	U.lbl(mv, "MVP")
	if mvp.is_empty():
		U.label(mv, "—", TsFonts.jp_display(), 32)
	else:
		var ud := U.data().unit(StringName(str(mvp["unit"])))
		U.label(mv, ud.name if ud else str(mvp["unit"]), TsFonts.jp_display(), 32)
		var mr := U.hbox(mv, 10)
		U.label(mr, U.t("s08.mvp_dmg"), TsFonts.body(), 18).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.label(mr, U.num(int(mvp["dmg"])), U.en(), 24)
		U.label(mr, U.t("s08.mvp_kills"), TsFonts.body(), 18).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.label(mr, str(int(mvp["kills"])), U.en(), 24)

	var tot := U.hbox(pv, 12)
	var totals: Dictionary = res.totals(0) if res else {"dmg": 0, "heal": 0}
	_total(tot, U.t("s08.total_dmg"), U.num(int(totals["dmg"])), TsColors.ALLY)
	_total(tot, U.t("s08.total_heal"), U.num(int(totals["heal"])), TsColors.HEAL)
	_total(tot, U.t("s08.time"), _mmss(res.ticks if res else 0), TsColors.GOLD)

	# ボタン（下端）
	btn_replay = U.slab_row(self, &"dark", "", U.t("s08.replay"), 46, 20, "res://assets/ui/icons/replay.svg")
	U.pos_br(btn_replay, 72 + 400 + 18, 72, 240, 100)
	btn_replay.pressed.connect(_replay)
	var over := flow != null and flow.is_over()
	btn_next = U.slab_row(self, &"gold", "NEXT", U.t("s08.to_final") if over else U.t("s08.to_round", [round_no + 1]), 46, 18)
	U.pos_br(btn_next, 72, 72, 400, 100)
	btn_next.pressed.connect(_next)
	# チャレンジ：ラウンド報告の失敗（再送できる／挑戦が無効になった）
	status_label = U.label(self, "", TsFonts.body_bold(), 20, TsColors.ENEMY_SOFT)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	U.pos_bl(status_label, 110, 96, 900, 60)
	btn_retry = U.slab_row(self, &"red", "", U.t("s08.resend"), 46, 20)
	U.pos_br(btn_retry, 72 + 400 + 18 + 240 + 18, 72, 240, 100)
	btn_retry.pressed.connect(_resend)
	btn_home = U.slab_row(self, &"dark", "", U.t("s09.home"), 46, 20)
	U.pos_br(btn_home, 72, 72, 400, 100)
	btn_home.pressed.connect(func() -> void: App.home())
	U.chain_h([btn_retry, btn_replay, btn_next])
	U.nb(btn_home, btn_replay, null, null, null)
	initial_focus = btn_next
	_update_challenge_state()
	U.hint_bar(self, [["a", "NEXT"], ["x", U.t("s08.replay")]])


func _tower_row(parent: Node, title: String, enemy: bool, hp: Array, leader_id: StringName) -> void:
	var d := U.data()
	var ld := d.leader(leader_id)
	var ids: Array[StringName] = ld.tower_ids() if ld else []
	var row := U.hbox(parent, 14)
	row.custom_minimum_size = Vector2(0, 100)
	var l := U.label(row, title, TsFonts.body(), 18, TsColors.ENEMY_SOFT if enemy else TsColors.ALLY)
	l.custom_minimum_size = Vector2(60, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_END
	var kinds := ["side", "center", "side", "main"]
	var total := 0
	for i in 4:
		var cur := int(hp[i]) if i < hp.size() else 0
		total += cur
		var mx := 1
		if i < ids.size() and d.tower(ids[i]):
			mx = d.tower(ids[i]).hp
		var state := "ruin" if cur <= 0 else ("damaged" if cur * 2 <= mx else "intact")
		var path := "res://assets/towers/%s_%s.png" % [kinds[i], state]
		var hgt := 96.0 if kinds[i] == "main" else 84.0
		var img := U.image(row, path)
		img.custom_minimum_size = Vector2(minf(U.aspect_w(path, hgt), 130.0), hgt)
		img.size_flags_vertical = Control.SIZE_SHRINK_END
		if enemy:
			U.enemy_tint(img, 0.5 if cur <= 0 else 1.0)
		elif cur <= 0:
			img.modulate.a = 0.5
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var hl := U.label(row, U.t("s08.hp_left", [U.num(total)]), U.en(500), 18, Color(TsColors.TEXT, 0.8))
	hl.size_flags_vertical = Control.SIZE_SHRINK_END


func _total(parent: Node, title: String, value: String, col: Color) -> void:
	var b := U.TopLine.new()
	b.color = col
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 84)
	parent.add_child(b)
	var v := U.vbox(b, 0)
	U.fill(v)
	v.offset_top = 8
	U.label(v, title, TsFonts.body(), 18, Color(TsColors.TEXT, 0.65))
	U.label(v, value, U.en(), 28)


static func _mmss(ticks: int) -> String:
	var s := ticks / Fx.TPS
	return "%d:%02d" % [s / 60, s % 60]


## 失敗の判定：S07 が App.match_state["last_commit"] に commit() の応答を置いていればそれを、
## 無ければセーブの pendingSubmit（再送できる失敗のときだけ残る）を見る。
func _update_challenge_state() -> void:
	btn_retry.visible = false
	btn_home.visible = false
	btn_next.visible = true
	status_label.text = ""
	if flow == null or flow.mode != &"challenge":
		return
	var pend: Variant = SaveData.d["challenge"].get("pendingSubmit")
	var res: Variant = App.match_state.get("last_commit", {})
	var err: Dictionary = res if res is Dictionary and (res as Dictionary).has("error") else {}
	if pend is Dictionary and str((pend as Dictionary).get("kind", "")) == "round" and int((pend as Dictionary).get("round", 0)) == round_no:
		status_label.text = _err_text(err) if not err.is_empty() else U.t("s08.report_failed")
		btn_retry.visible = true
		btn_next.disabled = true
		initial_focus = btn_retry
	elif not err.is_empty() and not ChallengeApi.is_retryable(err):
		status_label.text = U.t("s08.challenge_invalid", [_err_text(err)])
		btn_next.visible = false
		btn_home.visible = true
		initial_focus = btn_home
	else:
		btn_next.disabled = false


func _err_text(err: Dictionary) -> String:
	var api: Variant = flow.session.get("api") if flow and flow.session else null
	if api is ChallengeApi:
		return (api as ChallengeApi).error_text(err)
	return ""


func _resend() -> void:
	if flow == null or flow.session == null:
		return
	btn_retry.disabled = true
	status_label.text = U.t("s09.submitting")
	var r: Dictionary = await flow.session.resend_pending()
	btn_retry.disabled = false
	App.match_state["last_commit"] = r
	if r.has("championPlacements"):
		flow.controller.set_opponent_round(round_no + 1, r["championPlacements"])
	_update_challenge_state()
	if initial_focus and initial_focus.is_visible_in_tree():
		initial_focus.grab_focus()


func _replay() -> void:
	App.goto(&"s12", {"current_match": true, "round": round_no})


func _next() -> void:
	if not btn_next.visible or btn_next.disabled:
		AudioBus.play_se(&"ui_denied")
		return
	AudioBus.play_se(&"ui_confirm")
	App.match_state.erase("last_commit")
	if flow and flow.is_over():
		App.goto(&"s09")
	else:
		App.goto(&"s06")


func _primary() -> void:
	_next()


func _secondary() -> void:
	_replay()


func _cancel() -> void:
	# 試合中は戻れない
	AudioBus.play_se(&"ui_denied")


## 斜めの帯（左上 22%・左下 100%、右上 0・右下 78%）。
class Band extends Control:
	var color := TsColors.ALLY

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pale := color.lerp(Color.WHITE, 0.6)
		var mid_top := Vector2(w * 0.5, h * 0.11)
		var mid_bot := Vector2(w * 0.5, h * 0.89)
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.22), mid_top, mid_bot, Vector2(0, h)]), PackedColorArray([color, pale, pale, color]))
		draw_polygon(PackedVector2Array([mid_top, Vector2(w, 0), Vector2(w, h * 0.78), mid_bot]), PackedColorArray([pale, color, color, pale]))


## ラウンドの菱形。
class Diamond extends Control:
	var text := ""
	var fill := Color(0, 0, 0, 0)
	var glow := false

	func _draw() -> void:
		var c := size / 2.0
		var r := 32.0
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		if fill.a > 0.0:
			if glow:
				for i in 4:
					var g := r + 6 + i * 4
					draw_colored_polygon(PackedVector2Array([c + Vector2(0, -g), c + Vector2(g, 0), c + Vector2(0, g), c + Vector2(-g, 0)]), Color(fill.r, fill.g, fill.b, 0.12))
			draw_colored_polygon(pts, fill)
		else:
			var line := pts.duplicate()
			line.append(pts[0])
			draw_polyline(line, Color(1, 1, 1, 0.35), 2.0, true)
		var f := UiBuildFont.en()
		var sz := 22
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		draw_string(f, c + Vector2(-tw / 2.0, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, TsColors.NAVY if fill.a > 0.0 else TsColors.TEXT)


class UiBuildFont:
	static func en() -> Font:
		return preload("res://scenes/s01_home/ui_build.gd").en()
