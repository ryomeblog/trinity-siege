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
var rank_tab := 0
var rank_tab_btns: Array[RankTab] = []
var rank_list: VBoxContainer
var rank_rows: Array = []

const RANK_TABS := ["dps", "taken", "kills", "heal"]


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

	# 背景・帯は codex 製の画像（assets/ui/bg/bg_result_*.jpg、assets/ui/frames/result_band.png）。帯は陣営色で染める
	var bg := U.image(self, "res://assets/ui/bg/bg_result_%s.jpg" % ("lose" if winner == 1 else "win"), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bg)
	if winner < 0:
		bg.modulate = Color(0.72, 0.72, 0.78)
	var band := U.image(self, "res://assets/ui/frames/result_band.png", TextureRect.STRETCH_SCALE)
	band.modulate = accent
	U.pos_tl(band, -60, 250, 1260, 400)
	var bt := band.create_tween()
	band.scale = Vector2(0.6, 1.0)
	bt.tween_property(band, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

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

	# 右パネル（上端〜ボタンの上。16:10 では縦に伸び、ランキングの行が増える）
	var panel := TsKit.frame_panel(46)
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -72 - 720
	panel.offset_right = -72
	panel.offset_top = 64
	panel.offset_bottom = -(72 + 100 + 24)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	panel.add_child(pv)
	# タワー：自陣・敵陣を 1 行に
	var tw := U.hbox(pv, 18)
	if res and mc:
		_tower_row(tw, U.t("s08.own"), false, res.tower_hp[0], mc.leader_id)
		_tower_row(tw, U.t("s08.enemy"), true, res.tower_hp[1], mc.lineup.leader_id)

	# MVP＋合計
	var mvp_box := U.NoteBoxPlain.new()
	mvp_box.custom_minimum_size = Vector2(0, 150)
	pv.add_child(mvp_box)
	var mrow := U.hbox(mvp_box, 16)
	U.fill(mrow)
	mrow.offset_left = 12
	mrow.offset_top = 8
	mrow.offset_bottom = -8
	mrow.offset_right = -12
	var mvp: Dictionary = res.mvp(0) if res else {}
	var face := U.image(mrow, U.face_path(StringName(str(mvp.get("unit", "")))) if not mvp.is_empty() else "")
	face.custom_minimum_size = Vector2(100, 100)
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED   # 切らずに縦横比のまま中央に
	var mv := U.vbox(mrow, 0)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.lbl(mv, "MVP")
	if mvp.is_empty():
		U.label(mv, "—", TsFonts.jp_display(), 28)
	else:
		var ud := U.data().unit(StringName(str(mvp["unit"])))
		U.label(mv, ud.name if ud else str(mvp["unit"]), TsFonts.jp_display(), 28)
		# クラス（アイコン＋クラス名。カードと同じ）
		var cls := str(U.data().cards.get(StringName(str(mvp["unit"])), {}).get("class", ""))
		if cls != "":
			var crow := U.hbox(mv, 8)
			var ci := U.image(crow, GameCard.class_icon_path(cls))
			ci.custom_minimum_size = Vector2(26, 26)
			var cl := U.label(crow, U.t("class.%s" % cls), TsFonts.body_bold(), 18, TsColors.GOLD)
			cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var mr := U.hbox(mv, 10)
		var healer := ud != null and ud.target_mode == &"allies"
		U.label(mr, U.t("s08.mvp_heal" if healer else "s08.mvp_dmg"), TsFonts.body(), 18).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.label(mr, U.num(int(mvp.get("heal", 0)) if healer else int(mvp["dmg"])), U.en(), 22)
		U.label(mr, U.t("s08.mvp_kills"), TsFonts.body(), 18).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		U.label(mr, str(int(mvp["kills"])), U.en(), 22)
	var totals: Dictionary = res.totals(0) if res else {"dmg": 0, "heal": 0}
	var tot := U.vbox(mrow, 2)
	tot.alignment = BoxContainer.ALIGNMENT_CENTER
	_total_line(tot, U.t("s08.total_dmg"), U.num(int(totals["dmg"])), TsColors.ALLY)
	_total_line(tot, U.t("s08.total_heal"), U.num(int(totals["heal"])), TsColors.HEAL)
	_total_line(tot, U.t("s08.time"), _mmss(res.ticks if res else 0), TsColors.GOLD)

	# ユニット別ランキング（タブ：DPS／被ダメージ／撃破／回復）
	var thead := U.hbox(pv, 8)
	var rk_lbl := U.lbl(thead, U.t("s08.rank_title"))
	rk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rk_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in RANK_TABS.size():
		var tb := RankTab.new()
		tb.text_jp = U.t("s08.tab.%s" % RANK_TABS[i])
		tb.custom_minimum_size = Vector2(118, 44)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(_set_rank_tab.bind(i))
		thead.add_child(tb)
		rank_tab_btns.append(tb)
	var legend := U.hbox(pv, 18)
	U.label(legend, "■ " + U.t("s08.own"), TsFonts.body(), 18, TsColors.ALLY)
	U.label(legend, "■ " + U.t("s08.enemy"), TsFonts.body(), 18, TsColors.ENEMY_SOFT)
	var lsp := Control.new()
	lsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(lsp)
	U.label(legend, U.t("s08.rank_hint"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	rank_list = U.vbox(scroll, 6)
	rank_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_rows = rank_rows_of(res)
	_set_rank_tab(0, false)

	# ボタン（下端）
	btn_replay = U.slab_row(self, &"dark", "", U.t("s08.replay"), 46, 20, "res://assets/ui/icons/replay.svg")
	U.pos_br(btn_replay, 72 + 400 + 18, 72, 240, 100)
	btn_replay.pressed.connect(_replay)
	var over := flow != null and flow.is_over()
	var training := flow != null and flow.mode == &"training"
	var next_jp := U.t("s08.to_training") if training else (U.t("s08.to_final") if over else U.t("s08.to_round", [round_no + 1]))
	btn_next = U.slab_row(self, &"gold", "NEXT", next_jp, 46, 18)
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
	U.hint_bar(self, [["lb", U.t("s08.hint_tab")], ["a", "NEXT"], ["x", U.t("s08.replay")]])


func _tower_row(parent: Node, title: String, enemy: bool, hp: Array, leader_id: StringName) -> void:
	var d := U.data()
	var ld := d.leader(leader_id)
	var ids: Array[StringName] = ld.tower_ids() if ld else []
	var col := U.vbox(parent, 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := U.hbox(col, 10)
	var l := U.label(head, title, TsFonts.body_bold(), 18, TsColors.ENEMY_SOFT if enemy else TsColors.ALLY)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := U.hbox(col, 6)
	row.custom_minimum_size = Vector2(0, 74)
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
		var hgt := 64.0 if kinds[i] == "main" else 54.0
		# 盤面と同じ左右順（左・中央・右）、メインは区切って右端
		if i == 3:
			var sep := ColorRect.new()
			sep.color = Color(TsColors.GOLD, 0.35)
			sep.custom_minimum_size = Vector2(2, 0)
			row.add_child(sep)
		var cell := U.vbox(row, 0)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(minf(U.aspect_w(path, hgt), 72.0), 64)
		cell.add_child(holder)
		var img := U.image(holder, path)
		U.pos_bl(img, 0, 0, holder.custom_minimum_size.x, hgt)
		if enemy:
			U.enemy_tint(img, 0.5 if cur <= 0 else 1.0)
		elif cur <= 0:
			img.modulate.a = 0.5
		if cur <= 0:
			var x := U.image(holder, "res://assets/ui/icons/state_destroyed.png")
			U.pos_tl(x, holder.custom_minimum_size.x / 2.0 - 14, 20, 28, 28)
			x.modulate = TsColors.ENEMY_SOFT if not enemy else TsColors.ALLY
		var cap := U.label(cell, U.t("s08.tower.%d" % i), TsFonts.body_bold() if cur > 0 else TsFonts.body(), 18,
			Color(TsColors.TEXT, 0.85) if cur > 0 else (TsColors.ENEMY_SOFT if not enemy else TsColors.ALLY))
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hl := U.label(head, U.t("s08.hp_left", [U.num(total)]), U.en(500), 18, Color(TsColors.TEXT, 0.8))
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _total_line(parent: Node, title: String, value: String, col: Color) -> void:
	var r := U.hbox(parent, 10)
	var bar := ColorRect.new()
	bar.color = col
	bar.custom_minimum_size = Vector2(4, 0)
	r.add_child(bar)
	var tl := U.label(r, title, TsFonts.body(), 18, Color(TsColors.TEXT, 0.7))
	tl.custom_minimum_size = Vector2(96, 0)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var v := U.label(r, value, U.en(), 22)
	v.custom_minimum_size = Vector2(84, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


# ---------------------------------------------------------------- ランキング

## 配置 1 件（side＋group）ごとに集計した行。DPS = 与ダメージ ÷ 生存秒数（出現〜死亡、生存なら終了まで。組は最も長く生きた個体）。
static func rank_rows_of(res: BattleResult) -> Array:
	var rows: Dictionary = {}
	if res == null:
		return []
	var keys: Array = res.stats.keys()
	keys.sort()
	for uid in keys:
		var s: Dictionary = res.stats[uid]
		var side := int(s.get("side", 0))
		var group := int(s.get("group", -1))
		var key := ("%d_%d" % [side, group]) if group >= 0 else ("%d_%s" % [side, uid])
		if not rows.has(key):
			rows[key] = {"unit": StringName(str(s.get("unit", ""))), "side": side, "group": group, "count": 0,
				"dmg": 0, "taken": 0, "heal": 0, "kills": 0, "alive_ticks": 0}
		var r: Dictionary = rows[key]
		r["count"] = int(r["count"]) + 1
		r["dmg"] = int(r["dmg"]) + int(s.get("dmg", 0))
		r["taken"] = int(r["taken"]) + int(s.get("taken", 0))
		r["heal"] = int(r["heal"]) + int(s.get("heal", 0))
		r["kills"] = int(r["kills"]) + int(s.get("kills", 0))
		var death := int(s.get("death", -1))
		var alive: int = res.ticks if death < 0 else death
		r["alive_ticks"] = maxi(int(r["alive_ticks"]), alive)
	var out: Array = []
	for k in rows:
		var r: Dictionary = rows[k]
		var sec := float(r["alive_ticks"]) / float(Fx.TPS)
		r["dps"] = float(r["dmg"]) / sec if sec > 0.0 else 0.0
		out.append(r)
	return out


## タブ（RANK_TABS の名前）の値で降順。同値は自陣→配置番号。値 0 の行は出さない。
static func rank_sorted(rows: Array, tab: String) -> Array:
	var out: Array = rows.filter(func(r: Dictionary) -> bool: return float(r[tab]) > 0.0)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a[tab]) != float(b[tab]):
			return float(a[tab]) > float(b[tab])
		if int(a["side"]) != int(b["side"]):
			return int(a["side"]) < int(b["side"])
		return int(a["group"]) < int(b["group"]))
	return out


func _set_rank_tab(i: int, sound: bool = true) -> void:
	rank_tab = (i + RANK_TABS.size()) % RANK_TABS.size()
	if sound:
		AudioBus.play_se(&"ui_click")
	for k in rank_tab_btns.size():
		rank_tab_btns[k].active = k == rank_tab
	for c in rank_list.get_children():
		c.queue_free()
	var tab: String = RANK_TABS[rank_tab]
	var rows := rank_sorted(rank_rows, tab)
	if rows.is_empty():
		var e := U.label(rank_list, U.t("s08.rank_empty"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.55))
		e.custom_minimum_size = Vector2(0, 60)
		e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return
	var mx := float(rows[0][tab])
	var d := U.data()
	for n in rows.size():
		var r: Dictionary = rows[n]
		var row := RankRow.new()
		row.rank = n + 1
		row.enemy = int(r["side"]) == 1
		var uid: StringName = r["unit"]
		var ud := d.unit(uid)
		var short := ud.name if ud else str(d.cards.get(uid, {}).get("name", String(uid)))
		row.name_text = short + (("×%d" % int(r["count"])) if int(r["count"]) > 1 else "")
		row.value_text = ("%.1f" % float(r[tab])) if tab == "dps" else U.num(int(r[tab]))
		row.ratio = float(r[tab]) / mx if mx > 0.0 else 0.0
		row.face = U.tex(U.face_path(uid))
		row.custom_minimum_size = Vector2(0, 50)
		rank_list.add_child(row)


func _tab(dir: int) -> void:
	_set_rank_tab(rank_tab + dir)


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
	if flow and flow.mode == &"training":
		App.goto(&"s13", {"resume": true}, false)
	elif flow and flow.is_over():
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


## ランキングのタブ（平行四辺形。選択中は金）。
class RankTab extends Button:
	var text_jp := ""
	var active := false:
		set(v):
			active = v
			queue_redraw()

	func _ready() -> void:
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := 10.0
		var poly := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		if active:
			draw_colored_polygon(poly, TsColors.GOLD)
		else:
			draw_colored_polygon(poly, Color(1, 1, 1, 0.10 if is_hovered() else 0.05))
			var line := poly.duplicate()
			line.append(poly[0])
			draw_polyline(line, Color(TsColors.GOLD, 0.45), 1.5, true)
		var f := TsFonts.body_bold()
		var tw := f.get_string_size(text_jp, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(f, Vector2((w - tw) / 2.0, h / 2.0 + 7), text_jp, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TsColors.NAVY if active else TsColors.TEXT)


## ランキングの 1 行：順位・顔・名前・横棒・値。自陣はシアン、敵陣は赤。
class RankRow extends Control:
	var rank := 1
	var enemy := false
	var name_text := ""
	var value_text := ""
	var ratio := 0.0
	var face: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var col := TsColors.ENEMY if enemy else TsColors.ALLY
		var soft := TsColors.ENEMY_SOFT if enemy else TsColors.ALLY
		draw_rect(Rect2(0, 0, w, h), Color(col.r, col.g, col.b, 0.08))
		draw_rect(Rect2(0, 0, 4, h), col)
		var fe := UiBuildFont.en()
		var rs := str(rank)
		var rw := fe.get_string_size(rs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(fe, Vector2(30 - rw / 2.0, h / 2.0 + 9), rs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, TsColors.GOLD if rank <= 3 else Color(TsColors.TEXT, 0.6))
		var fs := h - 8.0
		var fr := Rect2(52, 4, fs, fs)
		draw_rect(fr, Color("#1a2240"))
		if face:
			draw_texture_rect(face, fr, false)
		draw_rect(fr, Color(soft, 0.9), false, 2.0)
		var f := TsFonts.body_bold()
		var nx := fr.end.x + 12.0
		var name_w := 170.0
		draw_string(f, Vector2(nx, h / 2.0 + 7), name_text, HORIZONTAL_ALIGNMENT_LEFT, name_w, 18, TsColors.TEXT)
		var vw := 96.0
		var bx := nx + name_w + 8.0
		var bw := maxf(0.0, w - bx - vw - 12.0)
		var bh := 14.0
		var by := (h - bh) / 2.0
		draw_rect(Rect2(bx, by, bw, bh), Color(1, 1, 1, 0.06))
		var fw := bw * clampf(ratio, 0.0, 1.0)
		if fw > 0.0:
			draw_polygon(PackedVector2Array([Vector2(bx, by), Vector2(bx + fw, by), Vector2(bx + fw, by + bh), Vector2(bx, by + bh)]),
				PackedColorArray([Color(col, 0.55), soft.lightened(0.2), soft.lightened(0.2), Color(col, 0.55)]))
		var vs := fe.get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(fe, Vector2(w - 10 - vs, h / 2.0 + 9), value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, TsColors.TEXT)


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
