class_name SearchRingView
extends Control
## 搜索进度环：环上刻度 = 需要搜的回合数；亮起的刻度 = 已搜回合；中间显示 done / total。
## 搜索中（spinning = true）外圈会持续转圈，表示"正在搜索"；尺寸由场景里的 custom_minimum_size 决定。

var _tier: String = ""
var _done: int = 0
var _total: int = 0
var _spinning: bool = false
var _angle: float = 0.0


func set_progress(tier: String, done: int, total: int, spinning: bool = false) -> void:
	_tier = tier
	_done = done
	_total = total
	_spinning = spinning
	if not _spinning:
		_angle = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not _spinning:
		return
	_angle = fmod(_angle + delta * TAU * 0.9, TAU)
	queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 22.0
	draw_arc(center, radius, 0.0, TAU, 72, Color(0.20, 0.22, 0.28), 3.0)
	if _total <= 0:
		draw_string(font, center + Vector2(-70, 6), "点容器开始", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, Color(0.60, 0.63, 0.70))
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
	# 转圈：搜索中外圈一段亮弧持续旋转
	if _spinning:
		var spin_radius: float = radius + 11.0
		draw_arc(center, spin_radius, _angle, _angle + PI * 0.65, 24, col.lightened(0.35), 4.0)
	draw_string(font, center + Vector2(-70, 4), "%d / %d" % [_done, _total], HORIZONTAL_ALIGNMENT_CENTER, 140.0, 24, Color.WHITE)
	var container: Dictionary = LootCatalog.container_def(_tier)
	var container_name: String = String(container.get("name", ""))
	draw_string(font, center + Vector2(-70, 28), container_name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, Color(0.75, 0.78, 0.85))
	if _spinning:
		draw_string(font, center + Vector2(-70, 46), "搜索中…", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 12, Color(0.62, 0.65, 0.72))
