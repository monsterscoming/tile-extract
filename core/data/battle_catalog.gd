class_name BattleCatalog
extends RefCounted
## 战斗数据表：武器、敌人、示例关卡（12×8）。纯静态数据，规则在 BattleSystem。

## 槽位色（与背包稀有度撞色不冲突：这里只用于战斗盘充能格与武器）
const COLORS := {
	"blue": Color(0.33, 0.64, 1.0),
	"orange": Color(1.0, 0.58, 0.22),
	"purple": Color(0.72, 0.45, 1.0),
}

## 武器：颜色即槽位色；cost = 每次攻击耗能，pattern = 形态
const WEAPONS := {
	"blue": {"name": "阔剑", "cost": 3, "damage": 35, "pattern": "fan"},
	"orange": {"name": "战锤", "cost": 4, "damage": 45, "pattern": "front"},
	"purple": {"name": "连弩", "cost": 2, "damage": 20, "pattern": "line3"},
}

## 敌人：hp / damage / pattern / period（每 period 个玩家行动攻击一次）
const ENEMIES := {
	"melee": {"name": "近战兵", "hp": 80, "damage": 20, "pattern": "cross", "period": 2, "color": Color(1.0, 0.42, 0.42)},
	"crossbow": {"name": "弩手", "hp": 55, "damage": 15, "pattern": "line3", "period": 2, "color": Color(0.55, 0.75, 0.95)},
}

## 关卡：cells 字符画（# 墙 / . 地板 / b 蓝槽 / o 橙槽 / p 紫槽），player / enemies 坐标（x,y）
const LEVELS := {
	"demo_room": {
		"w": 12, "h": 8,
		"cells": [
			"############",
			"#..b..o..#.#",
			"#.bbb.oo...#",
			"#.....##...#",
			"#.p..b.....#",
			"#.pp.oo..p.#",
			"#....b...o.#",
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


static func level(level_id: String) -> Dictionary:
	var def: Variant = LEVELS.get(level_id, null)
	if def is Dictionary:
		return def
	return {}


static func color_of(color: String) -> Color:
	var col: Variant = COLORS.get(color, null)
	if col is Color:
		return col
	return Color(0.7, 0.7, 0.7)
