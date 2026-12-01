class_name RankLadder
extends RefCounted
## ランク帯のモーダル（S01 ホームのプレイヤー表示・S05 VS の自分のランクから）。
## data/rules.json の rankBands をピラミッド状に積む（上ほど高いランク・幅が狭い）。今のランク帯は金の枠で囲む。

const U = preload("res://scenes/s01_home/ui_build.gd")
const TIER_H := 100.0
const GAP := 8.0
const TOP_W := 300.0
const BOTTOM_W := 920.0
const PANEL_W := 1080.0


static func open_modal(root: Control) -> Control:
	var prev := root.get_viewport().gui_get_focus_owner()
	var layer := U.ConfirmLayer.new()
	root.add_child(layer)
	U.fill(layer)
	var dim := U.rect(layer, Color(0.01, 0.02, 0.05, 0.72))
	U.fill(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := TsKit.frame_panel(44)
	layer.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_W / 2
	panel.offset_right = PANEL_W / 2
	panel.offset_top = -430
	panel.offset_bottom = 430
	var outer := U.vbox(panel, 14)
	var hrow := U.hbox(outer, 12)
	var hl := U.label(hrow, U.t("rank.ladder_title"), TsFonts.jp_display(), 30, TsColors.GOLD)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var close_btn := U.slab_row(hrow, &"dark", "", U.t("common.close"), 30, 20)
	close_btn.custom_minimum_size = Vector2(160, 56)
	U.nb(close_btn, close_btn, close_btn, close_btn, close_btn)
	var rp := SaveData.rp()
	var cur := U.data().band_of(rp)
	var pyr := Pyramid.new()
	pyr.bands = (U.data().rules.get("rankBands", []) as Array).duplicate()
	pyr.bands.reverse()
	pyr.current = cur
	pyr.custom_minimum_size = Vector2(0, pyr.bands.size() * (TIER_H + GAP))
	pyr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(pyr)
	for i in pyr.bands.size():
		var b: Dictionary = pyr.bands[i]
		var id := StringName(str(b["id"]))
		var row := U.hbox(pyr, 14)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.anchor_right = 1.0
		row.offset_top = i * (TIER_H + GAP)
		row.offset_bottom = row.offset_top + TIER_H
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := U.image(row, U.rank_tex_path(id))
		icon.custom_minimum_size = Vector2(64, 64)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var col := U.vbox(row, -2)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var mine := id == cur
		U.label(col, U.t("rank.%s" % id), TsFonts.jp_display(), 28, TsColors.GOLD_PALE if mine else TsColors.TEXT)
		var mx := int(b["max"])
		var range_txt := U.t("rank.range_open", [U.num(int(b["min"]))]) if mx < 0 else U.t("rank.range", [U.num(int(b["min"])), U.num(mx)])
		U.label(col, range_txt, TsFonts.body(), 18, Color(TsColors.TEXT, 0.75))
		if mine:
			var tag := U.label(row, U.t("rank.current", [U.num(rp)]), TsFonts.body_bold(), 20, TsColors.NAVY)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var sb := StyleBoxFlat.new()
			sb.bg_color = TsColors.GOLD
			sb.set_corner_radius_all(3)
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			tag.add_theme_stylebox_override("normal", sb)
	var pts: Dictionary = U.data().rules.get("rankPoints", {})
	var note := U.label(outer, U.t("rank.points_note", [int(pts.get("win", 0)), int(pts.get("draw", 0)), absi(int(pts.get("lose", 0)))]), TsFonts.body(), 18, Color(TsColors.TEXT, 0.8))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close := func() -> void:
		layer.queue_free()
		if is_instance_valid(prev):
			prev.grab_focus()
	close_btn.pressed.connect(close)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close.call())
	layer.on_cancel = close
	close_btn.grab_focus()
	return layer


## 段（台形）を上から順に描く。今の段は明るく塗って金の枠で囲む。
class Pyramid extends Control:
	var bands: Array = []
	var current: StringName = &""

	func _draw() -> void:
		var n := bands.size()
		if n == 0:
			return
		var cx := size.x / 2.0
		var total := n * (TIER_H + GAP) - GAP
		for i in n:
			var y0 := i * (TIER_H + GAP)
			var y1 := y0 + TIER_H
			var w0 := TOP_W + (BOTTOM_W - TOP_W) * (y0 / total)
			var w1 := TOP_W + (BOTTOM_W - TOP_W) * (y1 / total)
			var poly := PackedVector2Array([Vector2(cx - w0 / 2, y0), Vector2(cx + w0 / 2, y0), Vector2(cx + w1 / 2, y1), Vector2(cx - w1 / 2, y1)])
			var mine := StringName(str(bands[i]["id"])) == current
			var fill := Color(0.16, 0.2, 0.32, 0.95) if mine else Color(0.06, 0.09, 0.16, 0.92)
			draw_colored_polygon(poly, fill)
			var edge := poly.duplicate()
			edge.append(poly[0])
			if mine:
				draw_polyline(edge, Color(TsColors.GOLD, 0.35), 12.0, true)
				draw_polyline(edge, TsColors.GOLD, 4.0, true)
			else:
				draw_polyline(edge, Color(TsColors.GOLD_DARK, 0.45), 1.5, true)
