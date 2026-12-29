@tool
class_name BattleCatalog
extends RefCounted
## 战斗数据表：武器、敌人、示例关卡（12×8）。纯静态数据，规则在 BattleSystem。

## 槽位色（与背包稀有度撞色不冲突：这里只用于战斗盘色块与武器）
## COLOR_ORDER 同时决定多色同时满足时的并列优先级（蓝 > 橙 > 紫）与日志顺序。
const COLOR_ORDER: Array[String] = ["blue", "orange", "purple"]

## 色块地形字符 → 颜色：b/o/p 普通色块；B/O/P「污染惩罚色块」（同色、照常参与四消，
## 但被清掉时不给能量并给玩家挂负面状态）；1/2/3「传送门色块」（同色、照常参与四消，
## 被清掉后原地开门，按行序两两配成一对，一对都打开后互通）。
const TILE_COLOR_GLYPHS := {
	"b": "blue", "o": "orange", "p": "purple",
	"B": "blue", "O": "orange", "P": "purple",
	"1": "blue", "2": "orange", "3": "purple",
}
const PENALTY_GLYPHS := "BOP"
const PORTAL_GLYPHS := "123"

## 玩家负面状态表：id → {name, desc, move_tax, color}。
## 只剩在 BattleModel.statuses 里按「剩余回合」计时，效果在 BattleSystem 对应规则函数里累加：
## move_tax = 生效时每次移动额外消耗的回合数（BattleSystem.move_turn_extra）。
## 以后加新负面效果（例如每回合掉血、攻击力下降）：在这里加一行并加效果字段，再在对应规则处读它。
const STATUSES := {
	"drag": {
		"name": "滞重",
		"desc": "每次移动额外消耗 1 回合",
		"move_tax": 1,
		"color": Color(0.86, 0.42, 0.30),
	},
}

const COLORS := {
	"blue": Color(0.33, 0.64, 1.0),
	"orange": Color(1.0, 0.58, 0.22),
	"purple": Color(0.72, 0.45, 1.0),
}

const COLOR_NAMES := {
	"blue": "蓝",
	"orange": "橙",
	"purple": "紫",
}

## 武器：颜色即槽位色；cost = 每次攻击耗能，pattern = 形态
# >>> NOTION TUNING:WEAPONS >>>
const WEAPONS := {
	"blue": {"name": "阔剑", "cost": 3, "damage": 35, "pattern": "fan"},
	"orange": {"name": "战锤", "cost": 4, "damage": 45, "pattern": "front"},
	"purple": {"name": "连弩", "cost": 2, "damage": 20, "pattern": "line3"},
}
# <<< NOTION TUNING:WEAPONS <<<

## 敌人：hp / damage / pattern / period（每 period 个玩家行动攻击一次）
## aggro_range：触发范围（与玩家的曼哈顿距离 <= 该值才"发现玩家"开始启动；之前休眠不动也不攻击）。
## 可选 "important": true —— 重要单位（精英/资源单位）在棋盘上用更大的高亮 token 画，突出格子之外；当前示例关卡未使用。
## 可选 "chest_tier": "corpse" —— 死亡后掉落的「死亡宝箱」用 LootCatalog.CONTAINERS 的哪个档位（不填默认 corpse）。
# >>> NOTION TUNING:ENEMIES >>>
const ENEMIES := {
	"warden": {"name": "守望者", "hp": 145, "damage": 26, "pattern": "pulse", "period": 3, "aggro_range": 6, "important": true, "color": Color("f2aa4e"), "chest_tier": "purple"},
	"melee": {"name": "近战兵", "hp": 80, "damage": 20, "pattern": "cross", "period": 2, "aggro_range": 4, "color": Color(1.0, 0.42, 0.42), "chest_tier": "corpse"},
	"crossbow": {"name": "弩手", "hp": 55, "damage": 15, "pattern": "line3", "period": 2, "aggro_range": 6, "color": Color(0.55, 0.75, 0.95), "chest_tier": "corpse"},
}
# <<< NOTION TUNING:ENEMIES <<<

## 关卡：cells 字符画（# 墙 / b 蓝块 / o 橙块 / p 紫块）。四消规则：除墙外每格都铺色块，
## 主角是万能格 —— 站上某格后，经主角连起来的同色块 >= 3（同色块 + 主角 = 4）即触发四消。
## player / enemies 坐标（x,y）。reward_tier：胜利时从 LootCatalog 这个档位抽 1 件塞进背包。
const LEVELS := {
	"demo_room": {
		"w": 12, "h": 8,
		"reward_tier": "blue",
		"cells": [
			"############",
			"#bobpopbo#p#",
			"#opbpoopbpo#",
			"#bopob##poo#",
			"#pobpobopbo#",
			"#opbopobpbo#",
			"#bobopbopbo#",
			"############",
		],
		"player": [1, 6],
		"enemies": [
			{"type": "melee", "x": 9, "y": 2},
			{"type": "crossbow", "x": 10, "y": 5},
		],
	},
}


static func weapon(color: String) -> Dictionary:
	var def: Variant = WEAPONS.get(color, null)
	if def is Dictionary:
		return def
	return {}


static func enemy(kind: String) -> Dictionary:
	var def: Variant = ENEMIES.get(kind, null)
	if def is Dictionary:
		return def
	return {}


## 单位定义查找：先查敌人表，再查中立者表（被激怒的中立者以敌人身份行动时也走这里）。
static func unit_def(kind: String) -> Dictionary:
	var def: Dictionary = enemy(kind)
	if def.is_empty():
		def = NeutralCatalog.neutral(kind)
	return def


static func level(level_id: String) -> Dictionary:
	var def: Variant = LEVELS.get(level_id, null)
	if def is Dictionary:
		return def
	return {}


## 地形字符对应的色块颜色（普通 / 污染 / 传送门色块；墙、引力墙、空白返回空字符串）。
static func tile_color_for(glyph: String) -> String:
	var c: Variant = TILE_COLOR_GLYPHS.get(glyph, null)
	if c is String:
		return c
	return ""


## 是不是污染惩罚色块的地形字符（B/O/P）。
static func is_penalty_glyph(glyph: String) -> bool:
	return glyph.length() == 1 and PENALTY_GLYPHS.contains(glyph)


## 是不是传送门色块的地形字符（1/2/3）。
static func is_portal_glyph(glyph: String) -> bool:
	return glyph.length() == 1 and PORTAL_GLYPHS.contains(glyph)


## 负面状态定义（未知 id 返回空字典）。
static func status(id: String) -> Dictionary:
	var def: Variant = STATUSES.get(id, null)
	if def is Dictionary:
		return def
	return {}


static func color_of(color: String) -> Color:
	var col: Variant = COLORS.get(color, null)
	if col is Color:
		return col
	return Color(0.7, 0.7, 0.7)


static func color_name(color: String) -> String:
	var n: Variant = COLOR_NAMES.get(color, null)
	if n is String:
		return n
	return color
