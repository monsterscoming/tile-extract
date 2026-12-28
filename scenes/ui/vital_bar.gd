class_name VitalBar
extends Control
## HUD 生命 / 能量条（v2 复古铆钉宝石风）：黑外描边 + 深槽 + 分段宝石切面填充。
## 与棋盘内状态牌（PixelUI.draw_hp_plate / draw_energy_plate）同语法，
## 生命按比例在绿 → 琥珀 → 红三阶间切换（PixelUI.hp_palette），能量取当前武器色。
## 只读 Model 的 value/max_value，由 battle.gd 写入后自动重绘；不碰架构层。

@export_enum("hp", "energy") var kind: String = "hp"
## 分段数：生命 5 段，能量 10 段（对应棋盘内状态牌的格数）。
@export var segments: int = 5
@export var bar_height: int = 8

var max_value: float = 100.0:
	set(v):
		max_value = maxf(0.0, v)
		queue_redraw()
var value: float = 0.0:
	set(v):
		value = maxf(0.0, v)
		queue_redraw()
## 仅能量条使用：当前武器色键（"" → 灰阶，与画布内能量槽一致）。
var energy_color: String = "":
	set(v):
		energy_color = v
		queue_redraw()


func _ready() -> void:
	if custom_minimum_size.y < float(bar_height):
		custom_minimum_size.y = float(bar_height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	var w: int = int(size.x)
	var h: int = int(size.y)
	if w < 6 or h < 4:
		return
	var ratio: float = clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	var pal: Array = PixelUI.hp_palette(ratio) if kind == "hp" else PixelUI.energy_palette(energy_color)
	var hi: Color = pal[0]
	var base: Color = pal[1]
	var sh: Color = pal[2]
	# 外描边 → 顶部 1px 暗影 → 深槽
	draw_rect(Rect2(0, 0, w, h), PixelUI.OUTLINE)
	draw_rect(Rect2(1, 1, w - 2, 1), PixelUI.DARKER)
	draw_rect(Rect2(1, 2, w - 2, h - 3), PixelUI.SOCKET)
	var n_seg: int = maxi(1, segments)
	var inner: int = w - 2
	var seg_w: int = int(floor(float(inner - (n_seg - 1)) / float(n_seg)))
	if seg_w < 1:
		seg_w = 1
	var used: int = seg_w * n_seg + (n_seg - 1)
	var x0: int = 1 + int(floor(float(inner - used) / 2.0))
	var fh: int = h - 4
	for i in range(n_seg):
		var sx: int = x0 + i * (seg_w + 1)
		var seg: float = clampf(ratio * float(n_seg) - float(i), 0.0, 1.0)
		var n: int = int(round(seg * float(seg_w)))
		if n <= 0:
			continue
		for yy in range(fh):
			for xx in range(n):
				var c: Color = base
				if yy == 0 or xx == 0:
					c = hi
				elif yy == fh - 1 or xx == n - 1:
					c = sh
				draw_rect(Rect2(sx + xx, 2 + yy, 1, 1), c)
		if n >= 3 and fh >= 3:
			# 左上角最亮高光点（宝石反光角）
			draw_rect(Rect2(sx, 2, 1, 1), hi.lightened(0.45))
