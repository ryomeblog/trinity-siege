@tool
class_name GameCard
extends Button
## ゲームカード（S03 デッキ・S06 手札・ドラッグ中の札）：codex 製の真鍮の共通枠（assets/ui/cards/frame_gold.png）＋カード絵
## ＋左上のコスト（どの画面でも同じ位置）＋下部の不透明な帯（日本語名・役割）。DESIGN_REVIEW_CR §3「カード」。
## 状態の区別：state &"on"＝閲覧中・選択中（明るい外枠）、adopted＝採用済み（チェック）、フォーカス＝外側の二重線、&"off"＝使えない（暗く）。
## レアリティのゲーム内定義がないため枠は 1 種で統一し、虹色の発光は使わない。

const FRAME := preload("res://assets/ui/cards/frame_gold.png")
const FRAME_TINT := Color(0.93, 0.86, 0.74)   # 金を少し鈍らせて真鍮に
const GEM := preload("res://assets/ui/cards/cost_gem.png")
const EMPTY := preload("res://assets/ui/cards/slot_empty.png")
const CHECK := preload("res://assets/ui/icons/state_adopted.png")
const FOOTPRINT := preload("res://assets/ui/icons/stat_footprint.png")
## 枠の内窓（0..1）。tools/art/process_cards.py が書き出す frame_layout.json の frame_gold の値。
const WINDOW := Rect2(0.0917, 0.1025, 0.8145, 0.6325)
const PLATE_BOTTOM := 0.925   # 名札の下端（枠の高さ比）
const ASPECT := 0.755          # 幅 / 高さ
## ユニット → 役割アイコン（assets/ui/icons/role_*.png）
const ROLE_ICON := {
	&"guardian": "role_tank", &"healer": "role_healer", &"wizard": "role_area",
	&"assassin": "role_assassin", &"archer": "role_archer", &"slime": "role_swarm",
}

@export var unit_id: StringName = &"guardian":
	set(v):
		unit_id = v
		_load()
@export var compact: bool = false     # 名前を短い名前（short）にする
var state: StringName = &"normal"
var slot_number: int = 0
var empty: bool = false               # 空き枠（slot_empty の板だけ）
var lift: float = 0.0                 # 選択中に上へ浮かせる量（px、描画のみ）
var adopted: bool = false             # 採用済み（右上にチェック）
var show_role: bool = true            # 帯に役割（compact は役割アイコン、通常は役割の文字）
var show_footprint: bool = true       # 占有マスが 1×1 より大きいとき、絵の右下に「2×2」
var _tex: Texture2D
var _u: UnitDef
var _card: Dictionary = {}
var _role_tex: Texture2D


func _ready() -> void:
	flat = true
	text = ""
	if focus_mode != Control.FOCUS_NONE:
		focus_mode = Control.FOCUS_ALL
	for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_load()
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func bind(id: StringName, st: StringName = &"normal", number: int = 0) -> void:
	state = st
	slot_number = number
	empty = id == &""
	unit_id = id
	queue_redraw()


func _load() -> void:
	var path := "res://assets/cards/card_%s.png" % unit_id
	_tex = load(path) if unit_id != &"" and ResourceLoader.exists(path) else null
	_role_tex = load(role_icon_path(unit_id)) if unit_id != &"" else null
	_u = null
	_card = {}
	if not Engine.is_editor_hint() and is_inside_tree() and has_node("/root/GameDataProvider"):
		var gd: GameData = get_node("/root/GameDataProvider").data
		_u = gd.unit(unit_id)
		_card = gd.cards.get(unit_id, {})
	queue_redraw()


func _enter_tree() -> void:
	if _u == null and unit_id != &"":
		_load()


static func role_icon_path(id: StringName) -> String:
	return "res://assets/ui/icons/%s.png" % ROLE_ICON.get(id, "role_tank")


## 枠を描く矩形（アスペクトを保って下寄せ・中央）。
func card_rect() -> Rect2:
	var w := size.x
	var h := size.y
	var cw := minf(w, h * ASPECT)
	var ch := cw / ASPECT
	return Rect2((w - cw) / 2.0, h - ch - lift, cw, ch)


func _draw() -> void:
	var r := card_rect()
	var dim := state == &"off" or disabled
	var tint := Color(0.5, 0.52, 0.58) if dim else Color.WHITE
	if empty:
		draw_texture_rect(EMPTY, r, false, Color(1, 1, 1, 0.85))
		if state == &"on":
			draw_rect(r.grow(2.0), TsColors.LIGHT, false, 3.0)
		if has_focus():
			_focus_lines(r)
		return
	var cost: int = _u.cost if _u else 0
	# カード絵（内窓に cover、少し上寄り）
	var wr := Rect2(r.position + Vector2(WINDOW.position.x * r.size.x, WINDOW.position.y * r.size.y) - Vector2(2, 2),
		Vector2(WINDOW.size.x * r.size.x, WINDOW.size.y * r.size.y) + Vector2(4, 4))
	draw_rect(Rect2(r.position + r.size * 0.05, r.size * 0.9), Color(0.03, 0.05, 0.1))
	if _tex:
		var ts := _tex.get_size()
		var sc := maxf(wr.size.x / ts.x, wr.size.y / ts.y)
		var sw := wr.size.x / sc
		var sh := wr.size.y / sc
		var src := Rect2((ts.x - sw) / 2.0, (ts.y - sh) * 0.2, sw, sh)
		draw_texture_rect_region(_tex, wr, src, tint)
	draw_texture_rect(FRAME, r, false, FRAME_TINT * tint)
	# 下部の帯：日本語名（＋役割）
	var plate_top := r.position.y + (WINDOW.position.y + WINDOW.size.y) * r.size.y
	var plate_bot := r.position.y + PLATE_BOTTOM * r.size.y
	var nm: String = str(_card.get("short", _u.name if _u else String(unit_id))) if compact else (_u.name if _u else String(unit_id))
	var role: String = str(_card.get("role", ""))
	var f := TsFonts.jp_display()
	var two_lines := show_role and not compact and role != ""
	var fs := int(clampf(r.size.x * (0.125 if compact else 0.085), 14.0, 34.0))
	var icon_w := 0.0
	if show_role and compact:
		icon_w = (plate_bot - plate_top) * 0.55
	var max_w := r.size.x * 0.8 - icon_w
	while fs > 12 and f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var mid := (plate_top + plate_bot) / 2.0 - (r.size.y * 0.022 if two_lines else 0.0)
	var base := mid - f.get_height(fs) / 2.0 + f.get_ascent(fs)
	var x0 := r.position.x + (r.size.x - tw - icon_w) / 2.0 + icon_w
	var name_col := TsColors.TEXT if not dim else Color(TsColors.TEXT, 0.6)
	if icon_w > 0.0 and _role_tex:
		draw_texture_rect(_role_tex, Rect2(x0 - icon_w - 4.0, mid - icon_w / 2.0, icon_w, icon_w), false, Color(1, 1, 1, 0.9) * tint)
	draw_string_outline(f, Vector2(x0, base), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 6), Color(0, 0, 0, 0.7))
	draw_string(f, Vector2(x0, base), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, name_col)
	if two_lines:
		var rf := TsFonts.body_bold()
		var rs := int(clampf(r.size.x * 0.058, 12.0, 20.0))
		var rw := rf.get_string_size(role, HORIZONTAL_ALIGNMENT_LEFT, -1, rs).x
		draw_string(rf, Vector2(r.position.x + (r.size.x - rw) / 2.0, base + rs + 6.0), role, HORIZONTAL_ALIGNMENT_LEFT, -1, rs, Color(TsColors.GOLD, 0.95 if not dim else 0.5))
	# コスト（左上、どの画面でも同じ位置）
	var gs := r.size.x * 0.32
	var gr := Rect2(r.position + Vector2(-gs * 0.14, -gs * 0.12), Vector2(gs, gs * float(GEM.get_height()) / GEM.get_width()))
	draw_texture_rect(GEM, gr, false, tint)
	var fe := TsFonts.en()
	var cs := str(cost)
	var gfs := int(gs * 0.52)
	var cw := fe.get_string_size(cs, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs).x
	var cpos := Vector2(gr.position.x + (gr.size.x - cw) / 2.0, gr.position.y + gr.size.y / 2.0 - fe.get_height(gfs) / 2.0 + fe.get_ascent(gfs))
	draw_string_outline(fe, cpos, cs, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, maxi(3, gfs / 5), Color(0.02, 0.05, 0.15, 0.9))
	draw_string(fe, cpos, cs, HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, Color.WHITE)
	# 占有マス（絵の右下。1×1 は出さない）
	if show_footprint and _u and _u.footprint_w * _u.footprint_h > 1:
		var ft := "%d×%d" % [_u.footprint_w, _u.footprint_h]
		var ffs := int(clampf(r.size.x * 0.085, 13.0, 22.0))
		var fw := fe.get_string_size(ft, HORIZONTAL_ALIGNMENT_LEFT, -1, ffs).x
		var isz := ffs + 4.0
		var fr := Rect2(wr.end.x - fw - isz - 14.0, wr.end.y - ffs - 12.0, fw + isz + 10.0, ffs + 8.0)
		draw_rect(fr, Color(0.03, 0.05, 0.1, 0.85))
		draw_texture_rect(FOOTPRINT, Rect2(fr.position + Vector2(3, 2), Vector2(isz, isz)), false, tint)
		draw_string(fe, Vector2(fr.position.x + isz + 6.0, fr.position.y + 4.0 + fe.get_ascent(ffs)), ft, HORIZONTAL_ALIGNMENT_LEFT, -1, ffs, TsColors.LIGHT if not dim else Color(TsColors.TEXT, 0.6))
	# 採用済み：右上にチェック
	if adopted:
		var cr := r.size.x * 0.22
		var cc := Rect2(r.position + Vector2(r.size.x - cr * 0.85, -cr * 0.15), Vector2(cr, cr))
		draw_circle(cc.get_center(), cr * 0.5, Color(0.07, 0.1, 0.16))
		draw_texture_rect(CHECK, cc, false, TsColors.ALLY)
	# 番号（右下の小さな札。手札順）
	if slot_number > 0:
		var ns := str(slot_number)
		var nfs := int(clampf(r.size.x * 0.1, 14.0, 24.0))
		var nw := fe.get_string_size(ns, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
		var nr := Rect2(r.end.x - r.size.x * WINDOW.position.x - nw - 14.0, r.position.y + r.size.y * WINDOW.position.y + 4.0, nw + 10.0, nfs + 6.0)
		draw_rect(nr, Color(0.03, 0.05, 0.1, 0.85))
		draw_string(fe, Vector2(nr.position.x + 5.0, nr.position.y + 3.0 + fe.get_ascent(nfs)), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, TsColors.GOLD)
	# 閲覧中・選択中：明るい外枠
	if state == &"on":
		draw_rect(r.grow(2.0), TsColors.LIGHT, false, 3.0)
	elif is_hovered() and not disabled:
		draw_rect(r.grow(2.0), Color(TsColors.LIGHT, 0.5), false, 2.0)
	# 操作フォーカス：外側の二重線
	if has_focus():
		_focus_lines(r)


func _focus_lines(r: Rect2) -> void:
	draw_rect(r.grow(7.0), TsColors.GOLD, false, 2.0)
	draw_rect(r.grow(12.0), TsColors.GOLD, false, 2.0)
