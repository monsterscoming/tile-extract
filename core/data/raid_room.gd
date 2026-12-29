@tool
class_name RaidRoom
extends Resource
## 关卡数据与编辑器校验。原来的三个固定点保留，设为 (-1,-1) 即不放置。
const EXTRAS := ["melee", "crossbow", "warden", "white", "green", "blue", "purple", "gold", "med", "power", "spike", "teeth", "vent", "arc"]
const UNITS := ["melee", "crossbow", "warden"]
const PADS := ["med", "power", "spike", "teeth", "vent", "arc"]
const OFF := Vector2i(-1, -1)
## 地形里的墙字符：`#` 普通墙；`v` / `^` / `<` / `>` 是带吸力的引力墙（同样是墙、不可站立，按箭头方向吸同线色块）。
const WALL_SYMBOLS := "#v^<>"
## 污染（惩罚）色块字符：B 蓝 / O 橙 / P 紫（同色块的污染版：照常参与四消，被清掉时不给能量并挂负面状态）。
const PENALTY_SYMBOLS := "BOP"
## 传送门色块字符：1 蓝 / 2 橙 / 3 紫（照常参与四消，被清掉后原地开门；按行序两两配成一对）。
const PORTAL_SYMBOLS := "123"
## 地形合法字符全集（墙 + 普通色块 + 污染色块 + 传送门色块）。
const TILE_SYMBOLS := "#bopv^<>BOP123"
## 引力墙字符 → 吸力方向（与 BattleModel.GRAVITY_PULL 一致）。
const GRAVITY := {
	"v": Vector2i(0, 1),
	"^": Vector2i(0, -1),
	"<": Vector2i(-1, 0),
	">": Vector2i(1, 0),
}


## 地形字符是否算墙（普通墙或引力墙）。
static func is_wall_symbol(symbol: String) -> bool:
	return symbol.length() == 1 and WALL_SYMBOLS.contains(symbol)

@export var title := "北岭中继站"
@export_multiline var brief := "短程练习 · 熟悉四消、搜索与撤离"
@export var accent := Color("72d6bb")
## 区域名配置：以最近的地标为区域中心。
@export var regions: Dictionary = {}:
	set(value):
		regions = value
		emit_changed()
@export_multiline var terrain: String = "":
	set(value):
		terrain = value
		emit_changed()
@export var spawn := Vector2i(1, 6):
	set(value):
		spawn = value
		emit_changed()
@export var exit_cell := Vector2i(10, 1):
	set(value):
		exit_cell = value
		emit_changed()
@export var cache_cell := Vector2i(4, 4):
	set(value):
		cache_cell = value
		emit_changed()
@export var melee := Vector2i(9, 2):
	set(value):
		melee = value
		emit_changed()
@export var crossbow := Vector2i(10, 5):
	set(value):
		crossbow = value
		emit_changed()
## Vector2i → 类型，用画笔放置或擦除。
@export var points: Dictionary = {}:
	set(value):
		points = value
		emit_changed()
@export_range(4, 3000) var turn_limit := 55:
	set(value):
		turn_limit = value
		emit_changed()
@export_range(1, 10) var exit_turns := 3:
	set(value):
		exit_turns = value
		emit_changed()
@export_enum("white", "green", "blue", "purple", "gold") var cache_tier := "white":
	set(value):
		cache_tier = value
		emit_changed()


func rows() -> PackedStringArray:
	return terrain.replace("\r", "").strip_edges().split("\n")


func features() -> Dictionary:
	var cells := {}
	if cache_cell != OFF:
		cells[cache_cell] = cache_tier
	if melee != OFF:
		cells[melee] = "melee"
	if crossbow != OFF:
		cells[crossbow] = "crossbow"
	cells.merge(points)
	return cells


func area_at(pos: Vector2i) -> String:
	var best := INF
	var label := title
	for marker: Variant in regions:
		if marker is Vector2i:
			var d := pos.distance_squared_to(marker)
			if d < best:
				best = d
				label = str(regions[marker])
	return label


func problem() -> String:
	var lines := rows()
	if lines.size() < 6 or lines.size() > 96 or lines[0].length() < 8 or lines[0].length() > 128:
		return "地图应为 8×6 至 128×96。"
	var bounds := Rect2i(0, 0, lines[0].length(), lines.size())
	for line: String in lines:
		if line.length() != bounds.size.x:
			return "各行长度必须相同。"
		for symbol: String in line:
			if not TILE_SYMBOLS.contains(symbol):
				return "地图只支持 # b o p v ^ < > B O P 1 2 3。"
	if exit_turns < 1 or turn_limit < 1:
		return "撤离和行动回合必须为正数。"
	var occupied := {}
	var markers: Array = [spawn, exit_cell]
	for cell: Vector2i in [cache_cell, melee, crossbow]:
		if cell != OFF:
			markers.append(cell)
	for cell: Variant in points:
		if not cell is Vector2i or not points[cell] in EXTRAS:
			return "附加点位或类型错误。"
		markers.append(cell)
	for cell: Vector2i in markers:
		if not bounds.has_point(cell) or is_wall_symbol(lines[cell.y][cell.x]) or occupied.has(cell):
			return "点位越界、重叠或占墙：%s" % cell
		occupied[cell] = true
	# 特殊色块（污染 B/O/P、传送门 1/2/3）：不能压在出生点 / 撤离点 / 点位上；传送门必须成对
	var portal_count: int = 0
	for y: int in range(bounds.size.y):
		var line: String = lines[y]
		for x: int in range(bounds.size.x):
			var sym: String = line[x]
			if not (PENALTY_SYMBOLS.contains(sym) or PORTAL_SYMBOLS.contains(sym)):
				continue
			var special := Vector2i(x, y)
			if occupied.has(special):
				return "污染/传送门色块不能压在出生点、撤离点或点位上：%s" % special
			if PORTAL_SYMBOLS.contains(sym):
				portal_count += 1
	if portal_count % 2 != 0:
		return "传送门色块必须成对出现（当前 %d 个）。" % portal_count
	for key: Variant in regions:
		if not key is Vector2i or not bounds.has_point(key) or str(regions[key]).is_empty():
			return "区域中心或名称无效。"
	var boxes := {}
	var features_by_cell := features()
	for cell: Vector2i in features_by_cell:
		var kind: String = features_by_cell[cell]
		if not kind in UNITS and not kind in PADS:
			boxes[cell] = false
	var distance := {spawn: 0}
	var queue: Array[Vector2i] = [spawn]
	var index := 0
	while index < queue.size():
		var here := queue[index]
		index += 1
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var to := here + d
			if boxes.has(to):
				boxes[to] = true
				continue
			if distance.has(to) or not bounds.has_point(to) or is_wall_symbol(lines[to.y][to.x]):
				continue
			distance[to] = int(distance[here]) + 1
			queue.append(to)
	if not distance.has(exit_cell) or boxes.values().has(false):
		return "有撤离点或物资箱不可达。"
	for cell: Vector2i in features_by_cell:
		if not boxes.has(cell) and not distance.has(cell):
			return "无法到达 %s。" % cell
	if int(distance[exit_cell]) + exit_turns > turn_limit:
		return "回合不足以走完最短路径并撤离。"
	return ""


func definition() -> Dictionary:
	var lines := rows()
	var enemies: Array[Dictionary] = []
	var all := features()
	for cell: Vector2i in all:
		if all[cell] in UNITS:
			enemies.append({"type": all[cell], "x": cell.x, "y": cell.y})
	return {"w": lines[0].length(), "h": lines.size(), "cells": Array(lines),
		"player": [spawn.x, spawn.y], "enemies": enemies}
