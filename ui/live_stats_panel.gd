class_name LiveStatsPanel
extends Control
## 戦闘中・リプレイ中のユニット別ライブ表示（S07・S12）。LiveStats（view/battle/live_stats.gd）の行を描く。
## 1 行 = 1 配置（side＋group）：顔・名前（×数と生存数）・組の HP バー（常時）・選んだタブの値。
## 全滅した組は灰色にして、顔に骸骨（codex 製 assets/ui/icons/state_dead_skull.png）と退場時刻（戦闘の経過時間）。
## 行は値の降順（同値は配置順）。並び替えと値の変化は控えめに動かす。

const TABS := ["hp", "dps", "taken", "kills", "heal"]
const SKULL_PATH := "res://assets/ui/icons/state_dead_skull.png"

var side: int = 0
var live: LiveStats
var tab: String = TABS[0]
var row_h: float = 50.0
var compact: bool = false        # S12 の盤面内（細い）
var _rows: Dictionary = {}       # group -> Row
var _title: Label
var _list: Control
var _shorts: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := TsColors.ALLY if side == 0 else TsColors.ENEMY_SOFT
	_title = TsKit.label("", TsFonts.body_bold(), 18 if compact else 20, col)
	_title.position = Vector2(4, 0)
	add_child(_title)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.position = Vector2(0, 32)
	add_child(_list)
	resized.connect(func() -> void: _list.size = Vector2(size.x, size.y - 32))


static func tab_text(t: String) -> String:
	return BattleView.txt("s07.stats_tab.%s" % t)


static func value_text(r: Dictionary, t: String) -> String:
	if t == "hp":
		return "%d/%d" % [r["hp"], r["max_hp"]]
	if t == "dps":
		return "%.1f" % float(r["dps"])
	var v := int(r[t])
	return str(v) if v < 10000 else "%.1fk" % (v / 1000.0)


static func clock(t: int) -> String:
	var s := t / 20
	return "%d:%02d" % [s / 60, s % 60]


func refresh(delta: float = 0.0) -> void:
	if live == null:
		return
	_title.text = BattleView.txt("s07.stats_title_%d" % side, [tab_text(tab)])
	var order := live.rows(side)
	# HPは配置順を保ち、被弾や回復のたびに追っている行が移動するのを防ぐ。
	if tab != "hp":
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var va := float(a[tab])
			var vb := float(b[tab])
			if va != vb:
				return va > vb
			return int(a["group"]) < int(b["group"]))
	var y := 0.0
	for r: Dictionary in order:
		var g: int = r["group"]
		var row: Row = _rows.get(g)
		if row == null:
			row = Row.new()
			row.side = side
			row.compact = compact
			row.face = load(TsKit.face_path(StringName(r["unit"]))) if ResourceLoader.exists(TsKit.face_path(StringName(r["unit"]))) else null
			row.name_text = _short(StringName(r["unit"]))
			row.position = Vector2(0, y)
			_list.add_child(row)
			_rows[g] = row
		row.size = Vector2(size.x, row_h - 6.0)
		row.target_y = y
		row.set_data(r, tab)
		row.step(delta)
		y += row_h


func _short(id: StringName) -> String:
	if not _shorts.has(id):
		var d: GameData = GameDataProvider.data
		var u := d.unit(id)
		_shorts[id] = u.name if u else str(d.cards.get(id, {}).get("name", String(id)))
	return _shorts[id]


## 1 行。
class Row extends Control:
	var side := 0
	var compact := false
	var face: Texture2D
	var name_text := ""
	var target_y := 0.0
	var _r: Dictionary = {}
	var _tab: String = LiveStatsPanel.TABS[0]
	var _val := ""
	var _pulse := 0.0
	var _hp_shown := -1.0
	static var _skull: Texture2D
	static var _skull_checked := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_data(r: Dictionary, t: String) -> void:
		var v := LiveStatsPanel.value_text(r, t)
		if v != _val and _val != "" and t == _tab:
			_pulse = 1.0
		_val = v
		_tab = t
		_r = r

	func step(delta: float) -> void:
		var k := clampf(delta * 10.0, 0.0, 1.0) if delta > 0.0 else 1.0
		position.y = lerpf(position.y, target_y, k)
		var ratio := float(_r.get("hp", 0)) / maxf(1.0, float(_r.get("max_hp", 1)))
		_hp_shown = ratio if _hp_shown < 0.0 else lerpf(_hp_shown, ratio, k)
		_pulse = maxf(0.0, _pulse - delta * 3.0)
		queue_redraw()

	static func skull() -> Texture2D:
		if not _skull_checked:
			_skull_checked = true
			_skull = load(LiveStatsPanel.SKULL_PATH) if ResourceLoader.exists(LiveStatsPanel.SKULL_PATH) else null
		return _skull

	func _draw() -> void:
		if _r.is_empty():
			return
		var w := size.x
		var h := size.y
		var dead := int(_r["alive"]) == 0
		var col := TsColors.ALLY if side == 0 else TsColors.ENEMY_SOFT
		var a := 0.45 if dead else 1.0
		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.05, 0.1, 0.82))
		draw_rect(Rect2(0, 0, 4, h), Color(col, a) if not dead else Color(0.5, 0.5, 0.55))
		# 顔（全滅は灰色＋骸骨）
		var fs := h - 8.0
		var fr := Rect2(10, 4, fs, fs)
		draw_rect(fr, Color("#1a2240"))
		if face:
			draw_texture_rect(face, fr, false, Color(0.45, 0.45, 0.5, 0.7) if dead else Color.WHITE)
		if dead and skull():
			draw_texture_rect(skull(), fr.grow(-fs * 0.12), false, Color(1, 1, 1, 0.95))
		draw_rect(fr, Color(col, 0.8 * a), false, 1.5)
		# 名前・数
		var f := TsFonts.body_bold()
		var fe := TsFonts.en()
		var nx := fr.end.x + 10.0
		var vs := 20 if compact else 24
		var vsz := int(vs * (1.0 + 0.18 * _pulse))
		var tw := fe.get_string_size(_val, HORIZONTAL_ALIGNMENT_LEFT, -1, vsz).x
		var vw := maxf(64.0 if compact else 84.0, tw + 8.0)
		var nm := name_text + (("×%d" % int(_r["count"])) if int(_r["count"]) > 1 else "")
		var ns := 16 if compact else 18
		var nmax := w - nx - vw - 40.0
		while ns > 11 and f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x > nmax:
			ns -= 1   # 正式名が長いときは縮めて全部見せる
		draw_string(f, Vector2(nx, h * 0.46), nm, HORIZONTAL_ALIGNMENT_LEFT, nmax, ns, Color(TsColors.TEXT, a))
		if int(_r["count"]) > 1 and not dead:
			var al := "%d/%d" % [int(_r["alive"]), int(_r["count"])]
			var aw := fe.get_string_size(al, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string(fe, Vector2(w - vw - aw - 10, h * 0.46), al, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, 0.95))
		# HP バー（組の合計）
		var by := h * 0.62
		var bw := w - nx - vw - 12.0
		draw_rect(Rect2(nx, by, bw, 7), Color(1, 1, 1, 0.1))
		if not dead:
			var hc := TsColors.HEAL if _hp_shown > 0.5 else (TsColors.GOLD if _hp_shown > 0.25 else TsColors.ENEMY)
			draw_rect(Rect2(nx, by, bw * clampf(_hp_shown, 0.0, 1.0), 7), hc)
		# 値（右）／全滅なら退場時刻
		draw_string(fe, Vector2(w - 8 - tw, h * 0.5 + vsz * 0.36 - (6.0 if dead else 0.0)), _val, HORIZONTAL_ALIGNMENT_LEFT, -1, vsz, Color(TsColors.LIGHT if _pulse > 0.05 else TsColors.TEXT, a))
		if dead:
			var et := BattleView.txt("s07.exit_at", [LiveStatsPanel.clock(int(_r["death"]))])
			var ew := TsFonts.body().get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			draw_string(TsFonts.body(), Vector2(w - 8 - ew, h - 4), et, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(TsColors.TEXT, 0.7))


## 退場の流れ（直近 4 件、古いものほど薄く、戦闘の経過で消える）。
class ExitFeed extends Control:
	var live: LiveStats
	const SHOW_SEC := 15.0
	const FADE_SEC := 4.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if live == null:
			return
		var now := float(maxi(live.tick, 0)) / 20.0
		var items: Array = []
		for i in range(live.exits.size() - 1, -1, -1):
			var ex: Dictionary = live.exits[i]
			var age := now - float(ex["t"]) / 20.0
			if age > SHOW_SEC:
				break
			items.append(ex)
			if items.size() >= 4:
				break
		var y := size.y
		var lh := 34.0
		var f := TsFonts.body_bold()
		var sk := Row.skull()
		for k in items.size():
			var ex: Dictionary = items[k]
			var age := now - float(ex["t"]) / 20.0
			var a := clampf((SHOW_SEC - age) / FADE_SEC, 0.0, 1.0) * (1.0 - k * 0.18)
			y -= lh
			var col := TsColors.ALLY if int(ex["side"]) == 0 else TsColors.ENEMY_SOFT
			var d: GameData = GameDataProvider.data
			var u := d.unit(StringName(ex["unit"]))
			var nm := u.name if u else str(d.cards.get(StringName(ex["unit"]), {}).get("name", str(ex["unit"])))
			var txt := BattleView.txt("s07.exit_line", [nm, LiveStatsPanel.clock(int(ex["t"]))])
			var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			draw_rect(Rect2(0, y + 2, tw + 52, lh - 4), Color(0.03, 0.05, 0.1, 0.75 * a))
			draw_rect(Rect2(0, y + 2, 3, lh - 4), Color(col, a))
			if sk:
				draw_texture_rect(sk, Rect2(10, y + 5, 24, 24), false, Color(1, 1, 1, a))
			draw_string(f, Vector2(42, y + lh * 0.5 + 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(col, a))


## タブ（HP／DPS／被ダメージ／撃破／回復）。クリックで切替。
class TabStrip extends HBoxContainer:
	signal tab_changed(t: String)
	var current: String = LiveStatsPanel.TABS[0]
	var btn_w := 78.0
	var _btns: Dictionary = {}

	func _ready() -> void:
		add_theme_constant_override("separation", 6)
		for t: String in LiveStatsPanel.TABS:
			var b := TsKit.sq_button(LiveStatsPanel.tab_text(t), btn_w, 40 if btn_w >= 75 else 34, 18 if btn_w >= 75 else 16)
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(func() -> void: select(t, true))
			add_child(b)
			_btns[t] = b
		select(current, false)

	func select(t: String, emit: bool) -> void:
		current = t
		for k: String in _btns:
			(_btns[k] as TsKit.SqButton).active = k == t
		if emit:
			tab_changed.emit(t)

	func cycle(dir: int) -> void:
		var i := LiveStatsPanel.TABS.find(current)
		select(LiveStatsPanel.TABS[posmod(i + dir, LiveStatsPanel.TABS.size())], true)
