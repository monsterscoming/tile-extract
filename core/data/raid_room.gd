@tool
class_name RaidRoom
extends Resource
## 关卡数据与编辑器校验。原来的三个固定点保留，设为 (-1,-1) 即不放置。
const NEUTRALS := ["scavenger"]
const EXTRAS := ["melee", "crossbow", "warden", "white", "green", "blue", "purple", "gold", "med", "power", "spike", "teeth", "vent", "arc", "scavenger"]
const UNITS := ["melee", "crossbow", "warden"]
const PADS := ["med", "power", "spike", "teeth", "vent", "arc"]
const OFF := Vector2i(-1, -1)
## 只存在于出击副本，不序列化入场景文件或自制地图。
var quest_cells: Dictionary = {}
## 地形里的墙字符：`#` 普通墙；`v` / `^` / `<` / `>` 是带吸力的引力墙（同样是墙、不可站立，按箭头方向吸同线色块）；
## `L` 岩浆是特殊地形里的不可通行格（规则同墙：挡路、挡射线与四消连线，见 TerrainCatalog）。
const LAVA_SYMBOLS := "L"
const WALL_SYMBOLS := "#v^<>L"
## 污染（惩罚）色块字符：B 蓝 / O 橙 / P 紫（同色块的污染版：照常参与四消，被清掉时不给能量并挂负面状态）。
const PENALTY_SYMBOLS := "BOP"
## 传送门色块字符：1 蓝 / 2 橙 / 3 紫（照常参与四消，被清掉后原地开门；按行序两两配成一对）。
const PORTAL_SYMBOLS := "123"
## 特殊地形字符（v1.0）：~ 水域 / % 沼泽 / L 岩浆（见 TerrainCatalog；不和色块格混用，不能压点位）。
const TERRAIN_SYMBOLS := "~%L"
## 地形合法字符全集（墙 + 普通色块 + 污染色块 + 传送门色块 + 特殊地形）。
const TILE_SYMBOLS := "#bopv^<>BOP123~%L"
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
## 群落绑定：{区域中心 Vector2i: 群落 id}（键必须已在 regions 里；值来自 BiomeCatalog）。
## 不绑定的区域没有群落，没绑定群落的区域按「最近绑定了群落的区域中心」决定 biome_at（没有则空）。
@export var region_biomes: Dictionary = {}:
	set(value):
		region_biomes = value
		emit_changed()
## 副本入口（v1.0）：{入口格 Vector2i: 子关卡资源路径 String}。站在入口格按 E 进入独立限时副本；
## 入口格必须是空地（非墙 / 非特殊地形 / 非污染或传送门色块 / 不压其它点位）；
## 目标为可读取且校验通过的 RaidRoom（built-in .tres 或自制 .cfg），且子关卡不能再带自己的副本入口（只支持一层嵌套）。
@export var sub_portals: Dictionary = {}:
	set(value):
		sub_portals = value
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
## 撤离点开放条件（v1.1）：空数组 = 无条件开放（默认）。每项 {"type": "...", ...参数}，见 ExitCatalog：
##   {"type": "backpack_empty"} / {"type": "credits", "amount": 150} /
##   {"type": "flag", "flag": "gate_open", "label": "打开闸门"} / {"type": "enemies_clear"}
## 条件未满足时撤离点锁定（不能开始/推进撤离读条，HUD 显示缺什么）。
@export var exit_conditions: Array = []:
	set(value):
		exit_conditions = value
		emit_changed()
## 场上随机散布的回合道具（延时罐）数量：开局按此数从 pickup_candidates() 空地里随机抽格摆放；0 = 不摆。
@export_range(0, 12) var turn_pickups := 3:
	set(value):
		turn_pickups = value
		emit_changed()
## 天气（v1.3，整局固定、只改数值）：clear 晴朗 / rain 酸雨 / fog 浓雾 / heat 高温 / cold 严寒（见 WeatherCatalog）。
@export_enum("clear", "rain", "fog", "heat", "cold") var weather := "clear":
	set(value):
		weather = value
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


## 可随机摆放回合道具（延时罐）的空地：界内、非墙（含引力墙）、非污染 / 传送门色块、
## 非出生 / 撤离、不压任何已摆点位（箱子 / 机关 / 补给站 / 敌人 / 中立者）。
func pickup_candidates() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lines := rows()
	if lines.is_empty() or lines[0].is_empty():
		return out
	var taken := features()
	taken[spawn] = true
	taken[exit_cell] = true
	taken.merge(quest_cells)
	for portal_cell: Variant in sub_portals:
		if portal_cell is Vector2i:
			taken[portal_cell] = true
	for y: int in range(lines.size()):
		var line: String = lines[y]
		for x: int in range(line.length()):
			var sym: String = line[x]
			if is_wall_symbol(sym) or PENALTY_SYMBOLS.contains(sym) or PORTAL_SYMBOLS.contains(sym):
				continue
			if TerrainCatalog.is_terrain_glyph(sym):
				continue
			var cell := Vector2i(x, y)
			if taken.has(cell):
				continue
			out.append(cell)
	return out


## 所在群落 id：按最近「绑定了群落的区域中心」判定；没有绑定任何群落返回 ""。
func biome_at(pos: Vector2i) -> String:
	var best := INF
	var biome_id := ""
	for marker: Variant in region_biomes:
		if marker is Vector2i:
			var d := pos.distance_squared_to(marker)
			if d < best:
				best = d
				biome_id = str(region_biomes[marker])
	return biome_id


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
				return "地图只支持 # b o p v ^ < > B O P 1 2 3 ~ % L。"
	if exit_turns < 1 or turn_limit < 1:
		return "撤离和行动回合必须为正数。"
	if turn_pickups < 0 or turn_pickups > 12:
		return "回合道具（延时罐）数量必须在 0–12 之间。"
	if not WeatherCatalog.has_weather(weather):
		return "天气 id 无效：%s（可选 clear / rain / fog / heat / cold）。" % weather
	for raw: Variant in exit_conditions:
		var invalid: String = ExitCatalog.validate_condition(raw)
		if not invalid.is_empty():
			return invalid
	var occupied := {}
	var markers: Array = [spawn, exit_cell]
	for cell: Vector2i in [cache_cell, melee, crossbow]:
		if cell != OFF:
			markers.append(cell)
	for cell: Variant in points:
		if not cell is Vector2i or not points[cell] in EXTRAS:
			return "附加点位或类型错误。"
		markers.append(cell)
	for portal_cell: Variant in sub_portals:
		if not portal_cell is Vector2i:
			return "副本入口格无效。"
		markers.append(portal_cell)
	for cell: Vector2i in markers:
		if not bounds.has_point(cell) or is_wall_symbol(lines[cell.y][cell.x]) or occupied.has(cell) or TerrainCatalog.is_terrain_glyph(lines[cell.y][cell.x]):
			return "点位越界、重叠、占墙或压在特殊地形上：%s" % cell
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
	for key: Variant in region_biomes:
		if not key is Vector2i or not regions.has(key) or not BiomeCatalog.has_biome(str(region_biomes[key])):
			return "群落绑定必须指向已有区域中心，并使用已定义的群落 id。"
	for portal_cell: Variant in sub_portals:
		var target: Variant = sub_portals[portal_cell]
		if not target is String or String(target).strip_edges().is_empty():
			return "副本入口必须填写子关卡资源路径：%s" % str(portal_cell)
		var path: String = String(target).strip_edges()
		if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
			return "副本入口的子关卡不存在：%s" % path
		var sub_room: RaidRoom = RoomLibrary.load_path(path)
		if sub_room == null:
			return "副本入口的子关卡无法读取：%s" % path
		if sub_room.title == title:
			return "副本入口的子关卡不能是当前关卡自己：%s" % path
		if not sub_room.sub_portals.is_empty():
			return "子关卡不能再带副本入口（只支持一层嵌套）：%s" % path
		if not sub_room.problem().is_empty():
			return "副本入口的子关卡校验失败：%s（%s）" % [path, sub_room.problem()]
	var boxes := {}
	var features_by_cell := features()
	for cell: Vector2i in features_by_cell:
		var kind: String = features_by_cell[cell]
		if not kind in UNITS and not kind in PADS and not kind in NEUTRALS:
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
	if turn_pickups > pickup_candidates().size():
		return "可放回合道具（延时罐）的空位不足（需要 %d 个）。" % turn_pickups
	return ""


func definition() -> Dictionary:
	var lines := rows()
	var enemies: Array[Dictionary] = []
	var neutrals: Array[Dictionary] = []
	var all := features()
	for cell: Vector2i in all:
		if all[cell] in UNITS:
			enemies.append({"type": all[cell], "x": cell.x, "y": cell.y})
		elif all[cell] in NEUTRALS:
			neutrals.append({"type": all[cell], "x": cell.x, "y": cell.y})
	return {"w": lines[0].length(), "h": lines.size(), "cells": Array(lines),
		"player": [spawn.x, spawn.y], "enemies": enemies, "neutrals": neutrals}
