extends ScreenBase
## S05 マッチング（VS）（UI_SPEC S05 / wireframes #s05）。App.match_state["flow"] を読む。

const U = preload("res://scenes/s01_home/ui_build.gd")
const CARD := Vector2(126, 167)
const BAND_W := 760.0
const BAND_H := 250.0

var flow: MatchFlow
var btn_quit: SlabButton
var btn_reroll: SlabButton
var btn_start: SlabButton
var rival_name: Label
var rival_band: Label
var rival_badge: TextureRect
var rival_art: TextureRect
var deck_row: HBoxContainer
var my_row: HBoxContainer
var _enemy_cards: Array[GameCard] = []
var _my_cards: Array[GameCard] = []
var _reroll_gems: Array[TextureRect] = []


func _build() -> void:
	AudioBus.play_bgm(&"bgm_vs")
	flow = App.match_state.get("flow") as MatchFlow
	if flow == null:
		flow = MatchFlow.start_normal()
	var challenge := flow.mode == &"challenge"
	var d := U.data()
	# ランク戦：リーダー・デッキを編集して戻ってきたら、同じ相手のまま新しい編成で組み直す
	# （チャレンジは挑戦開始時にサーバーへ編成を登録済みなので、ここでは編集できない）
	if flow.mode == &"normal" and (flow.controller.deck != SaveData.deck() or String(flow.controller.leader_id) != str(SaveData.d.get("leaderId", "lumia"))):
		flow._new_controller(flow.controller.lineup)

	# 背景は codex の画像（左＝自陣の氷青、右＝敵陣の薔薇朱、境界の細い光）
	var bgc := U.image(self, "res://assets/ui/bg/bg_vs.jpg", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	U.fill(bgc)

	# 立ち絵（下端アンカー）
	var me_path := U.leader_asset(StringName(str(SaveData.d.get("leaderId", "lumia"))), "pose_vs")
	var mw := U.aspect_w(me_path, 960)
	var me := U.image(self, me_path)
	U.pos_bl(me, 40, 0, mw, 960)
	if flow.mode == &"normal":
		# 自分の立ち絵を押すとリーダー選択（S02 → S03 → ここへ戻る）
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_child(hit)
		U.pos_bl(hit, 40 + mw * 0.2, 300, mw * 0.6, 600)
		hit.pressed.connect(_edit_leader)
	rival_art = U.image(self, me_path)
	U.pos_br(rival_art, 40, 0, mw, 960)
	rival_art.flip_h = true
	rival_art.modulate = Color(0.78, 0.7, 0.72)

	var vs := U.label(self, "VS", U.en(), 300, TsColors.LIGHT)
	U.glow(vs, Color(TsColors.GOLD, 0.6), 30)
	U.pos_mid(vs, 790, -30, 460, 460)
	vs.pivot_offset = Vector2(230, 230)
	vs.rotation_degrees = -8.0
	var vs_shadow := U.label(null, "VS", U.en(), 300, TsColors.NAVY)
	add_child(vs_shadow)
	move_child(vs_shadow, vs.get_index())
	U.pos_mid(vs_shadow, 800, -20, 460, 460)
	vs_shadow.pivot_offset = Vector2(230, 230)
	vs_shadow.rotation_degrees = -8.0

	# YOU
	var you := U.vbox(self, 0)
	U.pos_tl(you, 72, 60, 700, 160)
	U.label(you, "YOU", U.spaced(U.en(500), 7), 22, TsColors.ALLY)
	U.label(you, U.player_name(), TsFonts.jp_display(), 46)
	# ランク（押すとランク帯のモーダル）
	var yrb := Button.new()
	yrb.flat = true
	yrb.focus_mode = Control.FOCUS_NONE
	yrb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	yrb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		yrb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	you.add_child(yrb)
	var yr := U.hbox(yrb, 10)
	yr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var band := d.band_of(SaveData.rp())
	var yb := U.image(yr, U.rank_tex_path(band))
	yb.custom_minimum_size = Vector2(40, 40)
	yb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ylab := U.label(yr, "%s　%s RP" % [U.t("rank.%s" % band), U.num(SaveData.rp())], TsFonts.body_bold(), 22)
	ylab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	yrb.custom_minimum_size = Vector2(yr.get_combined_minimum_size().x, 44)
	yrb.pressed.connect(func() -> void:
		AudioBus.play_se(&"ui_confirm")
		RankLadder.open_modal(self))

	# RIVAL
	var rv := U.vbox(self, 0)
	U.pos_tr(rv, 72, 60, 800, 160)
	var rl := U.label(rv, "CHAMPION" if challenge else "RIVAL", U.spaced(U.en(500), 7), 22, TsColors.ENEMY_SOFT)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rival_name = U.label(rv, "", TsFonts.jp_display(), 46)
	rival_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var rr := U.hbox(rv, 10)
	rr.alignment = BoxContainer.ALIGNMENT_END
	rival_band = U.label(rr, "", TsFonts.body_bold(), 22)
	rival_badge = U.image(rr, "")
	rival_badge.custom_minimum_size = Vector2(40, 40)

	# デッキ（公開）：左＝自分、右＝敵。カードを押すとキャラ情報をモーダルで開く
	my_row = _deck_band(false)
	deck_row = _deck_band(true)

	# ボタン
	btn_quit = U.slab_row(self, &"dark", "", U.t("s05.quit"), 46, 20)
	U.pos_bl(btn_quit, 72, 64, 200, 84)
	btn_quit.pressed.connect(_cancel)
	btn_reroll = U.slab_row(self, &"dark", "", U.t("s05.reroll"), 46, 20)
	U.pos_bl(btn_reroll, 290, 64, 270, 84)
	btn_reroll.pressed.connect(_reroll)
	btn_reroll.visible = not challenge
	var gems := U.hbox(self, 8)
	gems.alignment = BoxContainer.ALIGNMENT_CENTER
	U.pos_bl(gems, 290, 26, 270, 30)
	gems.visible = not challenge
	for i in MatchFlow.rerolls_per_battle():
		var g := TextureRect.new()
		g.texture = GameCard.GEM
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		g.custom_minimum_size = Vector2(26, 26)
		gems.add_child(g)
		_reroll_gems.append(g)
	_refresh_rerolls()
	btn_start = U.slab_row(self, &"gold", "BATTLE START", "", 60, 20)
	U.pos_br(btn_start, 72, 56, 620, 116)
	btn_start.pressed.connect(_start)

	# フォーカス：BATTLE START 初期、左右で「やめる／別の敵」、上でデッキのカード
	_refresh()
	_link_focus()
	initial_focus = btn_start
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
		rival_band.text = U.t("s05.rival_band", [U.t("rank.%s" % opp.band)])
		rival_badge.texture = U.tex(U.rank_tex_path(opp.band))
		rival_badge.visible = true
	_enemy_cards = _fill_row(deck_row, opp.deck, true)
	if _my_cards.is_empty():
		_my_cards = _fill_row(my_row, flow.controller.deck, false)


## 帯（暗い板＋上辺の色線）と見出し、カードの列。enemy なら右下、自分は左下。
func _deck_band(enemy: bool) -> HBoxContainer:
	var col := TsColors.ENEMY_SOFT if enemy else TsColors.ALLY
	var band_pc := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.03, 0.06, 0.88) if enemy else Color(0.03, 0.05, 0.09, 0.88)
	bsb.border_color = col
	bsb.border_width_top = 3
	bsb.content_margin_left = 24
	bsb.content_margin_right = 24
	bsb.content_margin_top = 12
	bsb.content_margin_bottom = 14
	band_pc.add_theme_stylebox_override("panel", bsb)
	add_child(band_pc)
	if enemy:
		U.pos_br(band_pc, 0, 196, BAND_W, BAND_H)
	else:
		U.pos_bl(band_pc, 0, 196, BAND_W, BAND_H)
	var rd := U.vbox(band_pc, 8)
	var rh := U.hbox(rd, 16)
	if enemy:
		rh.alignment = BoxContainer.ALIGNMENT_END
	U.label(rh, U.t("s05.enemy_deck" if enemy else "s05.my_deck"), TsFonts.body_bold(), 24, col)
	if not enemy and flow.mode == &"normal":
		var hint := U.label(rh, U.t("s05.deck_hint"), TsFonts.body(), 18, Color(TsColors.TEXT, 0.85))
		hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		band_pc.mouse_filter = Control.MOUSE_FILTER_STOP
		band_pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		band_pc.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_edit_deck())
	var row := U.hbox(rd, 12)
	row.alignment = BoxContainer.ALIGNMENT_END if enemy else BoxContainer.ALIGNMENT_BEGIN
	return row


func _fill_row(row: HBoxContainer, deck: Array, enemy: bool) -> Array[GameCard]:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	var out: Array[GameCard] = []
	for uid: StringName in deck:
		var cv := GameCard.new()
		cv.compact = true
		cv.custom_minimum_size = CARD
		row.add_child(cv)
		cv.bind(uid, &"normal")
		cv.focus_mode = Control.FOCUS_ALL
		if not enemy and flow.mode == &"normal":
			cv.pressed.connect(_edit_deck)
		else:
			cv.pressed.connect(_open_info.bind(uid, enemy))
		out.append(cv)
	return out


func _edit_leader() -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s02", {"return_to": "s05"})


func _edit_deck() -> void:
	AudioBus.play_se(&"ui_confirm")
	App.goto(&"s03", {"return_to": "s05"})


func _open_info(uid: StringName, enemy: bool) -> void:
	AudioBus.play_se(&"ui_card_select")
	UnitDetail.open_modal(self, uid, U.t("s05.enemy_deck" if enemy else "s05.my_deck"), TsColors.ENEMY_SOFT if enemy else TsColors.ALLY)


## 下段のボタン列と、上のカード列（自分は「やめる」側、敵は BATTLE START 側）をつなぐ。
func _link_focus() -> void:
	var buttons: Array = [btn_quit, btn_start] if flow.mode == &"challenge" else [btn_quit, btn_reroll, btn_start]
	U.chain_h(buttons)
	var cards: Array = []
	cards.append_array(_my_cards)
	cards.append_array(_enemy_cards)
	U.chain_h(cards)
	for c: GameCard in _my_cards:
		c.focus_neighbor_bottom = c.get_path_to(btn_quit)
	for c: GameCard in _enemy_cards:
		c.focus_neighbor_bottom = c.get_path_to(btn_start)
	if not _my_cards.is_empty():
		btn_quit.focus_neighbor_top = btn_quit.get_path_to(_my_cards[0])
		if btn_reroll.visible:
			btn_reroll.focus_neighbor_top = btn_reroll.get_path_to(_my_cards[_my_cards.size() - 1])
	if not _enemy_cards.is_empty():
		btn_start.focus_neighbor_top = btn_start.get_path_to(_enemy_cards[_enemy_cards.size() - 1])


func _reroll() -> void:
	if flow.mode != &"normal":
		return
	if MatchFlow.rerolls_left() <= 0:
		AudioBus.play_se(&"ui_denied")
		return
	AudioBus.play_se(&"ui_card_select")
	flow.reroll()
	_refresh()
	_refresh_rerolls()
	_link_focus()


## 「別の敵を探す」の下の青丸（残り回数。使うごとに 1 つ暗くなる）。0 ならボタンを無効にする。
func _refresh_rerolls() -> void:
	var left := MatchFlow.rerolls_left()
	for i in _reroll_gems.size():
		_reroll_gems[i].modulate = Color.WHITE if i < left else Color(0.25, 0.28, 0.35, 0.45)
	btn_reroll.disabled = left <= 0


func _start() -> void:
	AudioBus.play_se(&"ui_confirm")
	if flow.mode == &"normal":
		MatchFlow.battle_started()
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
