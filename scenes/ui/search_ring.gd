class_name SearchRingView
extends Control
## 搜索进度环：环上刻度 = 需要搜的回合数；亮起的刻度 = 已搜回合；中间显示 done / total。

var _tier: String = ""
var _done: int = 0
var _total: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(172, 172)


func set_progress(tier: String, done: int, total: int) -> void:
	_tier = tier
	_done = done
	_total = total
	queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 20.0
	draw_arc(center, radius, 0.0, TAU, 72, Color(0.20, 0.22, 0.28), 3.0)
	if _total <= 0:
		draw_string(font, center + Vector2(-70, 6), "选容器开始搜索", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, Color(0.60, 0.63, 0.70))
		return
	var col: Color = LootCatalog.tier_color(_tier)
	var frac: float = clampf(float(_done) / float(_total), 0.0, 1.0)
	if frac > 0.0:
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * frac, 72, col, 5.0)
	for i: int in range(_total):
		var ang: float = -PI * 0.5 + TAU * float(i) / float(_total)
		var pos: Vector2 = center + Vector2(cos(ang), sin(ang)) * radius
		var pip: Color = col if i < _done else Color(0.30, 0.32, 0.38)
		draw_circle(pos, 5.0, pip)
	draw_string(font, center + Vector2(-70, 4), "%d / %d" % [_done, _total], HORIZONTAL_ALIGNMENT_CENTER, 140.0, 24, Color.WHITE)
	var container: Dictionary = LootCatalog.container_def(_tier)
	var container_name: String = String(container.get("name", ""))
	draw_string(font, center + Vector2(-70, 30), container_name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, Color(0.75, 0.78, 0.85))
