class_name PixelUI
extends RefCounted
## 复古铆钉宝石风·像素绘制工具（纯函数，只调用传入 CanvasItem 的 draw_* 方法，不碰架构/Model）。
## 对应评审文档 docs/design/ui/battle_hud_review.md（v2）与配图生成脚本
## docs/design/ui/generate_mockups.py——两边的调色板、尺寸、浮雕手法保持同名同义，
## 改这边时如果调色板/尺寸要跟着变，记得回去同步那个 Python 脚本，否则评审图会跟实机脱节。
##
## 约定：所有坐标/尺寸参数单位是"虚拟像素"（vpx，1 vpx = tile_size / 32）；
## 调用方传入 origin（该元素左上角的屏幕像素坐标）与 unit（1 vpx 对应的屏幕像素数，
## 即 tile_size / 32.0，三档 zoom 下恒为 1/2/3 的整数），本文件内部按
## `origin + Vector2(x, y) * unit` 换算，不在这里重新读 tile_size。

# ---------- 色板 Token（取值与 generate_mockups.py 保持一致） ----------
const OUTLINE := Color8(10, 9, 7)
const PANEL_BG := Color8(18, 17, 14)
const DARKER := Color8(12, 12, 9)
const SOCKET := Color8(30, 30, 24)

const GOLD_SPEC := Color8(255, 255, 238)
const GOLD_HI := Color8(255, 235, 160)
const GOLD := Color8(227, 178, 86)
const GOLD_SH := Color8(130, 92, 42)
const GOLD_DEEP := Color8(74, 52, 24)

const CYAN_SPEC := Color8(235, 255, 253)
const CYAN_HI := Color8(190, 245, 244)
const CYAN := Color8(101, 201, 212)
const CYAN_SH := Color8(41, 117, 128)

const HP_SPEC := Color8(255, 255, 255)
const HP_NORMAL_HI := Color8(212, 245, 196)
const HP_NORMAL_BASE := Color8(148, 213, 144)
const HP_NORMAL_SH := Color8(74, 138, 92)
const HP_WARN_HI := Color8(255, 227, 163)
const HP_WARN_BASE := Color8(237, 182, 82)
const HP_WARN_SH := Color8(154, 106, 42)
const HP_CRIT_HI := Color8(255, 196, 174)
const HP_CRIT_BASE := Color8(248, 108, 80)
const HP_CRIT_SH := Color8(143, 59, 42)

const INTENT_HI := Color8(255, 208, 184)
const INTENT_BASE := Color8(248, 108, 80)
const INTENT_SH := Color8(143, 59, 42)
const INTENT_SPEC := Color8(255, 240, 228)

const MOVE_HI := Color8(210, 250, 204)
const MOVE_SH := Color8(68, 120, 74)

## 攻击命中预览专用浮雕色（与 HP_WARN/ENERGY_ORANGE 区分开，避免同一橙色承担两种语义）。
const ATTACK_HI := Color8(255, 199, 140)
const ATTACK_SH := Color8(168, 100, 46)

## 低血阈值：场内 / HUD 统一用这两个常量（原场内 0.30、HUD 0.25 不一致，v2 统一为 0.25 / 0.50）。
const HP_WARN_RATIO := 0.50
const HP_CRIT_RATIO := 0.25
## 濒危描边呼吸的闪烁周期（秒）。
const CRIT_BLINK_PERIOD := 0.4

# ---------- 大厅 / 菜单 UI 令牌（与 assets/art/field_theme.tres、tools/gen_ui_skin.py 同源） ----------
const TEXT := Color8(240, 230, 210)
const TEXT_SUB := Color8(184, 169, 140)
const TEXT_MUTE := Color8(125, 113, 89)
const PANEL_TOP := Color8(26, 24, 19)
const PANEL_HOVER := Color8(40, 36, 28)
const PANEL_PRESS := Color8(14, 13, 10)
const DISABLED_BG := Color8(21, 20, 17)
const DISABLED_LINE := Color8(48, 43, 34)

## 能量槽配色（素材低饱和版，按当前武器色索引；""/其他 = 未装备，灰阶）。
const ENERGY_PAL := {
	"blue": [Color8(225, 248, 245), Color8(110, 176, 184), Color8(46, 92, 98)],
	"orange": [Color8(255, 221, 176), Color8(224, 141, 61), Color8(120, 72, 34)],
	"purple": [Color8(245, 210, 232), Color8(181, 110, 156), Color8(92, 58, 80)],
}
const ENERGY_NONE := [Color8(190, 198, 210), Color8(104, 114, 130), Color8(48, 55, 66)]


static func energy_palette(weapon_color: String) -> Array:
	return ENERGY_PAL.get(weapon_color, ENERGY_NONE)


## 按血量比例返回 [高光, 主色, 暗面] 三阶色（生命条用；敌人威胁色固定为红，不走这个）。
static func hp_palette(ratio: float) -> Array:
	if ratio <= HP_CRIT_RATIO:
		return [HP_CRIT_HI, HP_CRIT_BASE, HP_CRIT_SH]
	if ratio <= HP_WARN_RATIO:
		return [HP_WARN_HI, HP_WARN_BASE, HP_WARN_SH]
	return [HP_NORMAL_HI, HP_NORMAL_BASE, HP_NORMAL_SH]


# ---------- 浮雕 / 铆钉 基础绘制 ----------

## 矩形内做"L 形"浮雕：左上边 = 高光，右下边 = 暗面，中心 = 主色，
## 左上角再叠一颗最亮高光（宝石切面观感）。x/y/w/h 单位 vpx，origin 是调用方所在元素的屏幕原点。
static func bevel_fill(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, w: int, h: int,
		hi: Color, base: Color, sh: Color, spec: Color = Color(0, 0, 0, 0)) -> void:
	for yy in range(h):
		for xx in range(w):
			var c: Color = base
			if yy == 0 or xx == 0:
				c = hi
			elif yy == h - 1 or xx == w - 1:
				c = sh
			canvas.draw_rect(Rect2(origin + Vector2(x + xx, y + yy) * unit, Vector2.ONE * unit), c)
	if spec.a > 0.0 and w > 1 and h > 1:
		canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2.ONE * unit), spec)


## 复古 RPG 窗框：黑色外描边 → 金属浮雕内沿（高光/暗面两阶）→ 黑色内凹线（w/h ≥ 6 时）→
## 四角铆钉高光点。x/y/w/h 单位 vpx。
static func draw_ornate_frame(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, w: int, h: int,
		hi: Color, sh: Color, spec: Color, bg: Color = PANEL_BG, rivets: bool = true) -> void:
	var o: Vector2 = origin + Vector2(x, y) * unit
	canvas.draw_rect(Rect2(o, Vector2(w, h) * unit), bg)
	canvas.draw_rect(Rect2(o, Vector2(w, 1) * unit), OUTLINE)
	canvas.draw_rect(Rect2(o + Vector2(0, h - 1) * unit, Vector2(w, 1) * unit), OUTLINE)
	canvas.draw_rect(Rect2(o, Vector2(1, h) * unit), OUTLINE)
	canvas.draw_rect(Rect2(o + Vector2(w - 1, 0) * unit, Vector2(1, h) * unit), OUTLINE)
	canvas.draw_rect(Rect2(o + Vector2(1, 1) * unit, Vector2(w - 2, 1) * unit), hi)
	canvas.draw_rect(Rect2(o + Vector2(1, 1) * unit, Vector2(1, h - 2) * unit), hi)
	canvas.draw_rect(Rect2(o + Vector2(1, h - 2) * unit, Vector2(w - 2, 1) * unit), sh)
	canvas.draw_rect(Rect2(o + Vector2(w - 2, 1) * unit, Vector2(1, h - 2) * unit), sh)
	if w >= 6 and h >= 6:
		canvas.draw_rect(Rect2(o + Vector2(2, 2) * unit, Vector2(w - 4, 1) * unit), OUTLINE)
		canvas.draw_rect(Rect2(o + Vector2(2, h - 3) * unit, Vector2(w - 4, 1) * unit), OUTLINE)
		canvas.draw_rect(Rect2(o + Vector2(2, 2) * unit, Vector2(1, h - 4) * unit), OUTLINE)
		canvas.draw_rect(Rect2(o + Vector2(w - 3, 2) * unit, Vector2(1, h - 4) * unit), OUTLINE)
	if rivets:
		for corner: Vector2 in [Vector2(0, 0), Vector2(w - 1, 0), Vector2(0, h - 1), Vector2(w - 1, h - 1)]:
			canvas.draw_rect(Rect2(o + corner * unit, Vector2.ONE * unit), spec)


## 卡片 1px 硬投影：强化"浮在棋盘上"的厚度感，画在窗框之前。
static func drop_shadow(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, w: int, h: int,
		offset: int = 1, color: Color = Color(4.0 / 255.0, 4.0 / 255.0, 3.0 / 255.0, 0.51)) -> void:
	canvas.draw_rect(Rect2(origin + Vector2(x + offset, y + offset) * unit, Vector2(w, h) * unit), color)


# ---------- 3x5 像素数字 ----------
const DIGIT_GLYPHS := {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
	"/": ["001", "001", "010", "100", "100"],
	"+": ["000", "010", "111", "010", "000"],
	"-": ["000", "000", "111", "000", "000"],
	" ": ["000", "000", "000", "000", "000"],
}


## 画 3x5 像素数字/符号串，返回占用宽度（vpx，含字间距），用于居中计算。
static func draw_pixel_digits(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		text: String, color: Color, shadow: Color = Color(0, 0, 0, 0)) -> int:
	var cx := x
	for i in range(text.length()):
		var ch: String = text[i]
		var glyph: Array = DIGIT_GLYPHS.get(ch, DIGIT_GLYPHS[" "])
		for ry in range(glyph.size()):
			var row: String = glyph[ry]
			for rx in range(row.length()):
				if row[rx] == "1":
					if shadow.a > 0.0:
						canvas.draw_rect(Rect2(origin + Vector2(cx + rx + 1, y + ry + 1) * unit, Vector2.ONE * unit), shadow)
					canvas.draw_rect(Rect2(origin + Vector2(cx + rx, y + ry) * unit, Vector2.ONE * unit), color)
		cx += 4
	return cx - x - 1


# ---------- 状态牌：血条 / 能量槽 / 敌人血条 ----------

## 玩家 5 格宝石血条：32x7（黑外描边 + 金属槽齿），每格做浮雕切面，格 = max_hp/5。
## x/y 是血条左上角相对 origin 的 vpx 偏移；blink_phase ∈ [0,1] 非负时，外描边在
## OUTLINE 与 HP_CRIT_BASE 间按该相位插值（caller 用 _clock 按 CRIT_BLINK_PERIOD 算好传入）。
static func draw_hp_plate(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, ratio: float,
		blink_phase: float = -1.0) -> void:
	var pal: Array = hp_palette(ratio)
	var hi: Color = pal[0]
	var base: Color = pal[1]
	var sh: Color = pal[2]
	var outline: Color = OUTLINE
	if blink_phase >= 0.0:
		outline = OUTLINE.lerp(HP_CRIT_BASE, blink_phase)
	canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2(32, 7) * unit), outline)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 1) * unit, Vector2(30, 1) * unit), DARKER)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 2) * unit, Vector2(30, 4) * unit), SOCKET)
	for i in range(5):
		var cx := x + 1 + i * 6
		canvas.draw_rect(Rect2(origin + Vector2(cx + 5, y + 1) * unit, Vector2(1, 5) * unit), outline)
		var seg: float = clampf(ratio * 5.0 - float(i), 0.0, 1.0)
		var n: int = int(round(seg * 5.0))
		if n > 0:
			bevel_fill(canvas, origin, unit, cx, y + 1, n, 5, hi, base, sh, HP_SPEC if n >= 4 else Color(0, 0, 0, 0))


## 10 格能量宝石槽：32x6，每格做浮雕切面，颜色 = 当前武器色（weapon_color 为 "" 或未知值时用灰阶）。
static func draw_energy_plate(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		energy: int, energy_max: int, weapon_color: String) -> void:
	var pal: Array = energy_palette(weapon_color)
	var hi: Color = pal[0]
	var base: Color = pal[1]
	var sh: Color = pal[2]
	canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2(32, 6) * unit), OUTLINE)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 1) * unit, Vector2(30, 1) * unit), DARKER)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 2) * unit, Vector2(30, 3) * unit), SOCKET)
	var ratio: float = float(energy) / float(maxi(1, energy_max))
	for i in range(10):
		var cx := x + 1 + i * 3
		canvas.draw_rect(Rect2(origin + Vector2(cx + 2, y + 1) * unit, Vector2(1, 4) * unit), OUTLINE)
		var seg: float = clampf(ratio * 10.0 - float(i), 0.0, 1.0)
		var n: int = int(round(seg * 2.0))
		if n > 0:
			bevel_fill(canvas, origin, unit, cx, y + 1, n, 3, hi, base, sh)


## 敌人血条：26x8，固定红色宝石槽（威胁色不随血量变化）+ 3x5 像素数字；
## dim=true（休眠未警觉）时整体压暗。
static func draw_enemy_plate(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		hp: int, max_hp: int, dim: bool = false) -> void:
	var w := 26
	var h := 8
	var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	var hi: Color = INTENT_HI
	var base: Color = INTENT_BASE
	var sh: Color = INTENT_SH
	if dim:
		hi = hi.darkened(0.40)
		base = base.darkened(0.40)
		sh = sh.darkened(0.40)
	canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2(w, h) * unit), OUTLINE)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 1) * unit, Vector2(w - 2, 1) * unit), DARKER)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 2) * unit, Vector2(w - 2, h - 3) * unit), SOCKET)
	var fw: int = int(round(float(w - 2) * ratio))
	if fw > 0:
		var spec: Color = Color(0, 0, 0, 0)
		if fw >= w - 4:
			spec = Color(1, 1, 1, 0.6) if dim else Color(1, 1, 1, 1)
		bevel_fill(canvas, origin, unit, x + 1, y + 1, fw, h - 2, hi, base, sh, spec)
	var text := str(maxi(0, hp))
	var tw: int = text.length() * 4 - 1
	draw_pixel_digits(canvas, origin, unit, x + (w - tw) / 2, y + 1, text, Color8(255, 248, 232), OUTLINE)


# ---------- 方向图标族（引力墙 / 玩家朝向 / 敌人意图） ----------

## 16x16 引力墙箭头位图（基准朝向 = 下，v）。字符含义：O=描边 S=最亮高光 H=高光 B=主色 D=暗面。
const GRAV_ROWS: PackedStringArray = [
	"................",
	"......OOOO......",
	".....OSHHSO.....",
	".....OSBBDO.....",
	".....OSBBDO.....",
	".....OSBBDO.....",
	".....OSBBDO.....",
	".....OSBBDO.....",
	"...OOOSBBDOOO...",
	"..OSHHBBBBDDDO..",
	"..OSBBBBBBDDDO..",
	"...OBBBBBBDDO...",
	"....OBBBBDDO....",
	".....OBBDDO.....",
	"......OOOO......",
	"................",
]
const GRAV_PAL := {"O": OUTLINE, "S": CYAN_SPEC, "H": CYAN_HI, "B": CYAN, "D": CYAN_SH}

## 11x11 玩家朝向箭头位图（基准朝向 = 右）。字符含义：O=描边 H=高光 B=主色 S=暗面 P=尖端最亮高光。
const FACE_ROWS: PackedStringArray = [
	"HOO........",
	"BHOOOO.....",
	"BBHHHOOO...",
	"BBBBBHHOOO.",
	"BBBBBBBHHOO",
	"BBBBBBBBBHP",
	"BBBBBBBSSOO",
	"BBBBBSSOOO.",
	"BBSSSOOO...",
	"BSOOOO.....",
	"SOO........",
]
const FACE_PAL := {"H": GOLD_HI, "B": GOLD, "S": GOLD_SH, "O": OUTLINE, "P": GOLD_SPEC}

## 9x9 敌人移动意图箭头位图（基准朝向 = 右）。字符含义：O=描边 H=高光 B=主色 P=尖端高光。
const INTENT_ROWS: PackedStringArray = [
	".OO......",
	".OHO.....",
	".OHBP....",
	"..OHBP...",
	"...OHP...",
	"..OHBP...",
	".OHBP....",
	".OHO.....",
	".OO......",
]
const INTENT_PAL := {"O": OUTLINE, "H": INTENT_HI, "B": INTENT_BASE, "P": INTENT_SPEC}


## 把 N×N 方阵（PackedStringArray，每行等长字符串）顺时针旋转 90°，返回新方阵。
static func _rotate_cw(rows: PackedStringArray) -> PackedStringArray:
	var n := rows.size()
	var result := PackedStringArray()
	result.resize(n)
	for i in range(n):
		var row := ""
		for j in range(n):
			row += rows[n - 1 - j][i]
		result[i] = row
	return result


## 应用 k 次顺时针 90° 旋转（k 取 0..3，超出范围按 mod 4 处理）。
static func _rotate_n(rows: PackedStringArray, k: int) -> PackedStringArray:
	var out := rows
	var steps := ((k % 4) + 4) % 4
	for _i in range(steps):
		out = _rotate_cw(out)
	return out


## 按位图 + 调色板逐格画出图标；origin/unit 同其余函数，x/y 是图标左上角相对 origin 的 vpx 偏移。
static func _draw_bitmap(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		rows: PackedStringArray, pal: Dictionary) -> void:
	for ry in range(rows.size()):
		var row: String = rows[ry]
		for rx in range(row.length()):
			var ch: String = row[rx]
			if pal.has(ch):
				canvas.draw_rect(Rect2(origin + Vector2(x + rx, y + ry) * unit, Vector2.ONE * unit), pal[ch])


## 引力墙箭头：kind 取 "v"/"​<"/"^"/">"（与 RaidRoom.GRAVITY 的方向字符一致）。
static func draw_gravity_arrow(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, kind: String) -> void:
	var k: int = {"v": 0, "<": 1, "^": 2, ">": 3}.get(kind, 0)
	_draw_bitmap(canvas, origin, unit, x, y, _rotate_n(GRAV_ROWS, k), GRAV_PAL)


## 玩家朝向箭头：facing 取 "right"/"down"/"left"/"up"。
static func draw_facing_arrow(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, facing: String) -> void:
	var k: int = {"right": 0, "down": 1, "left": 2, "up": 3}.get(facing, 0)
	_draw_bitmap(canvas, origin, unit, x, y, _rotate_n(FACE_ROWS, k), FACE_PAL)


## 敌人移动意图箭头：facing 同上（按意图方向转换成 "right"/"down"/"left"/"up"）。
static func draw_intent_arrow(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int, facing: String) -> void:
	var k: int = {"right": 0, "down": 1, "left": 2, "up": 3}.get(facing, 0)
	_draw_bitmap(canvas, origin, unit, x, y, _rotate_n(INTENT_ROWS, k), INTENT_PAL)


## Vector2i 方向 → "right"/"down"/"left"/"up"（用于引力墙字符、朝向、意图统一转换入口）。
static func dir4_name(dir: Vector2i) -> String:
	if dir.x > 0:
		return "right"
	if dir.x < 0:
		return "left"
	if dir.y > 0:
		return "down"
	if dir.y < 0:
		return "up"
	return "down"


# ---------- 预览框（移动 / 四消 / 攻击） ----------

## 浮雕角括号预览框：四角 L 形，2vpx 粗 × arm vpx 臂长，内缩 inset vpx，高光/暗面两阶 + 角点最亮高光
## + 深色内投影。用于移动预览（绿）与攻击预览（橙，自行传入 hi/sh）。
static func draw_corner_brackets(canvas: CanvasItem, origin: Vector2, unit: float,
		hi: Color, sh: Color, arm: int = 6, inset: int = 1, thick: int = 2) -> void:
	var a := inset
	var b := 31 - inset
	var corners := [
		{"x0": a, "y0": a, "sx": 1, "sy": 1},
		{"x0": b, "y0": a, "sx": -1, "sy": 1},
		{"x0": a, "y0": b, "sx": 1, "sy": -1},
		{"x0": b, "y0": b, "sx": -1, "sy": -1},
	]
	var shadow := Color(10.0 / 255.0, 9.0 / 255.0, 7.0 / 255.0, 0.59)
	for c: Dictionary in corners:
		var x0: int = c["x0"]
		var y0: int = c["y0"]
		var sx: int = c["sx"]
		var sy: int = c["sy"]
		var ox: int = x0 + (2 if sx > 0 else -2)
		var oy: int = y0 + (2 if sy > 0 else -2)
		var shadow_h_x: int = ox if sx > 0 else ox - arm + 1
		var shadow_h_y: int = y0 + thick if sy > 0 else y0 - thick - 1
		canvas.draw_rect(Rect2(origin + Vector2(shadow_h_x, shadow_h_y) * unit, Vector2(arm, 1) * unit), shadow)
		var shadow_v_x: int = x0 + thick if sx > 0 else x0 - thick - 1
		var shadow_v_y: int = oy if sy > 0 else oy - arm + 1
		canvas.draw_rect(Rect2(origin + Vector2(shadow_v_x, shadow_v_y) * unit, Vector2(1, arm) * unit), shadow)
	for c: Dictionary in corners:
		var x0: int = c["x0"]
		var y0: int = c["y0"]
		var sx: int = c["sx"]
		var sy: int = c["sy"]
		var hx: int = x0 if sx > 0 else x0 - arm + 1
		canvas.draw_rect(Rect2(origin + Vector2(hx, y0) * unit, Vector2(arm, 1) * unit), hi)
		canvas.draw_rect(Rect2(origin + Vector2(hx, y0 + sy * (thick - 1)) * unit, Vector2(arm, 1) * unit), sh)
		var vy: int = y0 if sy > 0 else y0 - arm + 1
		canvas.draw_rect(Rect2(origin + Vector2(x0, vy) * unit, Vector2(1, arm) * unit), hi)
		canvas.draw_rect(Rect2(origin + Vector2(x0 + sx * (thick - 1), vy) * unit, Vector2(1, arm) * unit), sh)
		canvas.draw_rect(Rect2(origin + Vector2(x0, y0) * unit, Vector2.ONE * unit), Color8(255, 255, 255, 235))


## 四消预览：双线金框（内缩 2vpx，高光/暗面两阶）+ 四角铆钉 + 右上宝石色点（pip_color 取武器色）。
static func draw_match_frame(canvas: CanvasItem, origin: Vector2, unit: float, pip_color: String) -> void:
	canvas.draw_rect(Rect2(origin + Vector2(2, 2) * unit, Vector2(28, 1) * unit), GOLD_HI)
	canvas.draw_rect(Rect2(origin + Vector2(2, 29) * unit, Vector2(28, 1) * unit), GOLD_SH)
	canvas.draw_rect(Rect2(origin + Vector2(2, 2) * unit, Vector2(1, 28) * unit), GOLD_HI)
	canvas.draw_rect(Rect2(origin + Vector2(29, 2) * unit, Vector2(1, 28) * unit), GOLD_SH)
	for corner: Vector2 in [Vector2(2, 2), Vector2(29, 2), Vector2(2, 29), Vector2(29, 29)]:
		canvas.draw_rect(Rect2(origin + corner * unit, Vector2.ONE * unit), GOLD_SPEC)
	var pal: Array = energy_palette(pip_color)
	canvas.draw_rect(Rect2(origin + Vector2(22, 22) * unit, Vector2(6, 6) * unit), OUTLINE)
	bevel_fill(canvas, origin, unit, 23, 23, 4, 4, pal[0], pal[1], pal[2], Color8(255, 255, 255, 240))
