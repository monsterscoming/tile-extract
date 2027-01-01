class_name PixelUI
extends RefCounted
## 复古铆钉宝石风·像素绘制工具（纯函数，只调用传入 CanvasItem 的 draw_* 方法，不碰架构/Model）。
## 对应评审文档 docs/design/ui/battle_hud_review.md（v2）与配图脚本 generate_mockups.py
## —— 两者已于 2027-01-01 归档到 archive/legacy 分支（取回见 docs/ARCHIVE.md），调色板、尺寸、浮雕手法同名同义；
## 改这边时如果调色板/尺寸要跟着变，取回后记得同步那个 Python 脚本，否则评审图会跟实机脱节。
##
## 约定：所有坐标/尺寸参数单位是"虚拟像素"（vpx，1 vpx = tile_size / 32）；
## 调用方传入 origin（该元素左上角的屏幕像素坐标）与 unit（1 vpx 对应的屏幕像素数，
## 即 tile_size / 32.0，三档 zoom 下恒为 1/2/3 的整数），本文件内部按
## `origin + Vector2(x, y) * unit` 换算，不在这里重新读 tile_size。

# 云岭夜班：黑铁蓝灰托底，灯纸与铜只标交互，不与撤离、危险语义共用。
const OUTLINE := Color8(8, 15, 23)
const PANEL_BG := Color8(13, 21, 30)
const DARKER := Color8(11, 18, 27)
const SOCKET := Color8(27, 41, 52)

const GOLD_SPEC := Color8(255, 240, 198)
const GOLD_HI := Color8(255, 224, 163)
const GOLD := Color8(240, 187, 112)
const GOLD_SH := Color8(195, 122, 52)
const GOLD_DEEP := Color8(70, 83, 102)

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

# 与 assets/art/yunling/enamel/porcelain.aseprite 及 field_theme.tres 共同维护。
const TEXT := Color8(241, 229, 206)
const TEXT_SUB := Color8(184, 201, 208)
const TEXT_MUTE := Color8(148, 166, 174)
const PANEL_TOP := Color8(24, 37, 47)
const PANEL_HOVER := Color8(42, 61, 75)
const PANEL_PRESS := Color8(12, 21, 29)
const DISABLED_BG := Color8(20, 30, 37)
const DISABLED_LINE := Color8(53, 67, 77)

# 云岭搪瓷 16 色（与 tools/art/enamel.lua 色表同名同义；已有常量作别名保留，不改既有值）。
# 语义唯一：琥珀=玩家当前操作；朱砂=危险/印记；雨光=信息/进度；绿=生命/撤离。
const ENAMEL_INK := OUTLINE            # #080f17 铁壳最外描边
const ENAMEL_DEEP := Color8(17, 27, 33)   # #111b21 铁壳底
const ENAMEL_IRON := Color8(32, 47, 58)   # #202f3a 搪瓷暗面
const ENAMEL_STEEL := Color8(50, 65, 81)  # #324151 搪瓷主色
const ENAMEL_EDGE := GOLD_DEEP         # #465366 折边
const ENAMEL_TIN := Color8(136, 156, 169) # #889ca9 锡光
const ENAMEL_AMBER := GOLD             # #f0bb70 琥珀（主动作/焦点）
const ENAMEL_PAPER := GOLD_HI          # #ffe0a3 灯纸（高光/眉标）
const ENAMEL_COPPER := GOLD_SH         # #c37a34 铜（主动作暗面）
const ENAMEL_RUST := Color8(143, 70, 42)  # #8f462a 锈（按下底）
const ENAMEL_SEAL := Color8(163, 72, 52)  # #a34834 朱砂印记
const ENAMEL_DAWN := Color8(224, 183, 167)# #e0b7a7 晨光
const ENAMEL_GLINT := GOLD_SPEC        # #fff0c6 最亮高光（铆钉）
const ENAMEL_RAIN := Color8(184, 219, 225)# #b8dbe1 雨光（信息/进度）
const ENAMEL_ASH := Color8(100, 119, 134) # #647786 灰烬（次级）
const ENAMEL_BLACK := DARKER           # #0b121b 黑铁（内凹线）
## 全游戏唯一遮罩基色，按层级只改 alpha（弹窗/子页 0.86、首页 Shade 0.10、对话黑边 1.0）。
const DIM := Color8(8, 15, 23)


## 给具名色附 alpha，避免各处散写裸 Color(r,g,b,a)。
static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)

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

## 玩家血条 / 能量条（v1.0）：与小兵血条同一套像素牌——26×8 黑描边 + 深槽 + 单色浮雕填充 + 居中 3×5 当前数值，
## 不再用分段宝石切片（分段不够直观、也和小兵长得不一样）。能量与小兵血条一样只显示当前数值（上限=条满）。
## pal = [高光, 主色, 暗面]：生命传 hp_palette(ratio)（绿→琥珀→红），能量传 energy_palette(weapon_color)。
## text 为空时居中显示当前数值；blink_phase >= 0 时外描边在 OUTLINE 与 HP_CRIT_BASE 间插值（濒危呼吸）。
static func draw_player_plate(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		value: int, max_value: int, pal: Array, text: String = "", blink_phase: float = -1.0, ghost_value: int = -1) -> void:
	var w := 26
	var h := 8
	var ratio: float = clampf(float(value) / float(maxi(1, max_value)), 0.0, 1.0)
	var ghost_ratio: float = clampf(float(maxi(ghost_value, value)) / float(maxi(1, max_value)), 0.0, 1.0)
	# 玩家配色的原色（嫩绿 / 琥珀 / 浅蓝等）偏亮，白字压不住：统一压暗一档做底，白色 3×5 数字才看得清
	# （小兵血条用红色威胁色，天然对比度够，所以不压）
	var hi: Color = (pal[0] as Color).darkened(0.10)
	var base: Color = (pal[1] as Color).darkened(0.26)
	var sh: Color = (pal[2] as Color).darkened(0.14)
	var outline: Color = OUTLINE
	if blink_phase >= 0.0:
		outline = OUTLINE.lerp(HP_CRIT_BASE, blink_phase)
	canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2(w, h) * unit), outline)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 1) * unit, Vector2(w - 2, 1) * unit), DARKER)
	canvas.draw_rect(Rect2(origin + Vector2(x + 1, y + 2) * unit, Vector2(w - 2, h - 3) * unit), SOCKET)
	var fw: int = int(round(float(w - 2) * ratio))
	var gw: int = int(round(float(w - 2) * ghost_ratio))
	# 假血（v1.3）：受伤后旧血量先以亮色滞留块显示在真实血量右侧，等待后由 BattleBoardView 排空
	if ghost_value > value and gw > fw:
		canvas.draw_rect(Rect2(origin + Vector2(x + 1 + fw, y + 1) * unit, Vector2(gw - fw, h - 2) * unit), Color8(255, 240, 198, 238))
		canvas.draw_rect(Rect2(origin + Vector2(x + 1 + fw, y + 1) * unit, Vector2(gw - fw, 1) * unit), Color(1, 1, 1, 0.55))
	if fw > 0:
		var spec: Color = Color(1, 1, 1, 1) if fw >= w - 4 else Color(0, 0, 0, 0)
		bevel_fill(canvas, origin, unit, x + 1, y + 1, fw, h - 2, hi, base, sh, spec)
	var label: String = text if text != "" else str(maxi(0, value))
	var tw: int = label.length() * 4 - 1
	draw_pixel_digits(canvas, origin, unit, x + (w - tw) / 2, y + 1, label, Color8(255, 248, 232), OUTLINE)


## 敌人血条：26x8，固定红色宝石槽（威胁色不随血量变化）+ 3x5 像素数字；
## dim=true（休眠未警觉）时整体压暗。
static func draw_enemy_plate(canvas: CanvasItem, origin: Vector2, unit: float, x: int, y: int,
		hp: int, max_hp: int, dim: bool = false, ghost_hp: int = -1) -> void:
	var w := 26
	var h := 8
	var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	var ghost_ratio: float = clampf(float(maxi(ghost_hp, hp)) / float(maxi(1, max_hp)), 0.0, 1.0)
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
	var gw: int = int(round(float(w - 2) * ghost_ratio))
	# 假血（v1.3）：受伤后旧血量先以亮色滞留块显示在真实血量右侧，等待后由 BattleBoardView 排空
	if ghost_hp > hp and gw > fw:
		var ghost_col: Color = Color8(255, 236, 184, 238) if not dim else Color8(196, 182, 146, 210)
		canvas.draw_rect(Rect2(origin + Vector2(x + 1 + fw, y + 1) * unit, Vector2(gw - fw, h - 2) * unit), ghost_col)
		canvas.draw_rect(Rect2(origin + Vector2(x + 1 + fw, y + 1) * unit, Vector2(gw - fw, 1) * unit), Color(1, 1, 1, 0.45 if not dim else 0.22))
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
