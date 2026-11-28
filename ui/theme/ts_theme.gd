class_name TsTheme
extends RefCounted
## 全画面共通のテーマ（コードで組み立て、App がルートに設定する）。


static func build() -> Theme:
	var th := Theme.new()
	th.default_font = TsFonts.body()
	th.default_font_size = 22
	for c in ["Label", "Button", "LineEdit", "RichTextLabel", "CheckBox", "OptionButton"]:
		th.set_color("font_color", c, TsColors.TEXT)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	# ボタン（共通。SlabButton は自前で描く）
	var normal := _box(Color(0.086, 0.125, 0.22, 0.92), TsColors.GOLD.darkened(0.5))
	var hover := _box(Color(0.13, 0.19, 0.31, 0.95), TsColors.GOLD)
	var pressed := _box(Color(0.2, 0.17, 0.1, 0.95), TsColors.GOLD)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = TsColors.GOLD
	focus.set_border_width_all(3)
	focus.shadow_color = Color(TsColors.GOLD, 0.45)
	focus.shadow_size = 8
	for c in ["Button", "OptionButton", "CheckBox"]:
		th.set_stylebox("normal", c, normal)
		th.set_stylebox("hover", c, hover)
		th.set_stylebox("pressed", c, pressed)
		th.set_stylebox("focus", c, focus)
		th.set_stylebox("disabled", c, _box(Color(0.06, 0.08, 0.13, 0.6), Color(0.3, 0.3, 0.3)))
	th.set_stylebox("normal", "LineEdit", _box(Color(0.05, 0.08, 0.14, 0.95), TsColors.GOLD.darkened(0.3)))
	th.set_stylebox("focus", "LineEdit", focus)
	# スライダー
	var grabber_area := StyleBoxFlat.new()
	grabber_area.bg_color = TsColors.GOLD
	grabber_area.content_margin_top = 4
	grabber_area.content_margin_bottom = 4
	var slider := StyleBoxFlat.new()
	slider.bg_color = Color(1, 1, 1, 0.15)
	slider.content_margin_top = 4
	slider.content_margin_bottom = 4
	th.set_stylebox("slider", "HSlider", slider)
	th.set_stylebox("grabber_area", "HSlider", grabber_area)
	th.set_stylebox("grabber_area_highlight", "HSlider", grabber_area)
	# パネル
	var panel := _box(TsColors.PANEL_TOP, Color(TsColors.GOLD, 0.28))
	th.set_stylebox("panel", "Panel", panel)
	th.set_stylebox("panel", "PanelContainer", panel)
	# ツールチップ
	th.set_stylebox("panel", "TooltipPanel", _box(TsColors.NAVY, TsColors.GOLD))
	return th


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
