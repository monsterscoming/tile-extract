class_name ThemeFactory
extends RefCounted
## 纯表现层帮助类：统一生成本项目场景共用的深色 UI 主题。
## 不碰架构、不含业务逻辑，和 search_ring.gd / grid_view.gd 一样放在 scenes/ui/。
## 原来 main.gd / battle.gd 里各写一份 _make_theme()，新增 start/pause/settings
## 三个场景后会变成 5 份重复，收成一处。


## 基础主题：中文字体 + 深色按钮样式（默认态）。
static func make_default() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Arial"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.17, 0.19, 0.24)
	box.border_color = Color(0.30, 0.33, 0.40)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 5.0
	box.content_margin_bottom = 5.0
	theme.set_stylebox("normal", "Button", box)
	theme.set_color("font_color", "Button", Color(0.92, 0.93, 0.96))
	return theme


## 完整主题：在 make_default() 基础上补 hover/pressed/disabled 态（main.gd 原有的那一套）。
static func make_full() -> Theme:
	var theme := make_default()
	var backgrounds := {
		"hover": Color(0.24, 0.27, 0.34),
		"pressed": Color(0.18, 0.20, 0.26),
		"disabled": Color(0.11, 0.12, 0.16),
	}
	for state_name: String in backgrounds.keys():
		var box := StyleBoxFlat.new()
		box.bg_color = backgrounds[state_name]
		box.border_color = Color(0.30, 0.33, 0.40)
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		box.content_margin_left = 10.0
		box.content_margin_right = 10.0
		box.content_margin_top = 5.0
		box.content_margin_bottom = 5.0
		theme.set_stylebox(state_name, "Button", box)
	theme.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.55))
	return theme
