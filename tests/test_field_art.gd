extends SceneTree
## 独立模型，不初始化战斗控制器、不读写存档。透过渲染入口检查实战和地图都经过雾筛选。
const Marks := preload("res://scenes/ui/field_marks.gd")
const Chart := preload("res://scenes/ui/field_chart.gd")
const ART := preload("res://assets/art/field.tres")
const ROOM := preload("res://core/data/relay.tres")
var failures := 0


# 模型分支尚未合入时用动态属性提供同一字典契约。真实字段存在时走原生属性。
class Fixture extends BattleModel:
	var test_items: Dictionary = {}
	var test_goals: Dictionary = {}

	func _get(property: StringName) -> Variant:
		if property == &"quest_items":
			return test_items
		if property == &"quest_targets":
			return test_goals
		return null


class Probe extends BattleBoardView:
	var stamps: Array[String] = []

	func _draw() -> void:
		stamps.clear()
		super._draw()

	func _stamp(key: String, rect: Rect2, tint := Color.WHITE, fallback := Color.TRANSPARENT) -> void:
		stamps.append(key)
		super._stamp(key, rect, tint, fallback)


class ChartProbe extends Chart:
	var envelopes := 0
	var diamonds := 0

	func _draw() -> void:
		envelopes = 0
		diamonds = 0
		super._draw()

	func _envelope(at: Vector2, side: float) -> void:
		envelopes += 1
		super._envelope(at, side)

	func _diamond(at: Vector2, radius: float) -> void:
		diamonds += 1
		super._diamond(at, radius)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		print("FIELD_ART FAIL: ", description)


func _atlas() -> void:
	var slots := ["floor_blue", "floor_orange", "floor_purple", "blue", "orange", "purple", "wall", "runner", "melee", "crossbow", "warden", "scavenger", "chest", "power", "med", "spike", "teeth", "vent", "arc", "exit", "sub_portal", "portal", "time_can", "quest_item", "quest_target"]
	var img := ART.night_sheet.get_image()
	_check(img != null and img.get_size() == Vector2i(256, 192), "sheet extent")
	if img == null:
		return
	var used := {}
	for slot: String in slots + FieldArt.DETAIL_CELLS.keys():
		var part := (ART.get(slot) if slot in slots else ART.detail(slot)) as AtlasTexture
		_check(part != null and part.atlas == ART.night_sheet, slot + " texture")
		if part == null:
			continue
		var r := Rect2i(part.region)
		_check(not used.has(r.position) and r.position.x % 32 == 0 and r.position.y % 32 == 0, slot + " grid")
		used[r.position] = true
		_check(r.size == Vector2i.ONE * (10 if r.position.y == 160 else 32), slot + " size")
		var bounds := img.get_region(r).get_used_rect()
		_check(bounds.has_area(), slot + " nonempty")
		if slot in ["runner", "melee", "crossbow", "warden", "scavenger", "chest"]:
			_check(bounds.position.x > 0 and bounds.end.x < 32 and bounds.position.y > 0, slot + " transparent edges")
	_check(used.size() == 48, "no missing region")
	var blue := img.get_pixel(14, 13)
	var orange := img.get_pixel(46, 13)
	var purple := img.get_pixel(78, 13)
	_check(blue.b > blue.r and orange.r > orange.b and purple.r > purple.g and purple.b > purple.r, "three floor hues")
	var other := FieldArt.new()
	other.night_sheet = ART.night_sheet
	var cell := other.detail("water")
	_check(cell != null and other.detail("water") == cell, "cached terrain")
	other.detail_overrides = {"water": ART.runner}
	_check(other.detail("water") == ART.runner and ART.detail("water") != ART.runner, "local override")
	other.detail_overrides = {}
	other.night_sheet = null
	_check(other.detail("water") == null, "sheet invalidation")


func _scene() -> Fixture:
	var m := Fixture.new()
	m.begin_level("field_art", 12, 8)
	m.turn_limit = 40
	m.weather = "rain"
	m.exit_cell = Vector2i(10, 1)
	m.set_player_pos(Vector2i(4, 4))
	for y: int in range(8):
		for x: int in range(12):
			var pos := Vector2i(x, y)
			if x == 0 or x == 11 or y == 0 or y == 7:
				m.add_wall(pos)
			else:
				m.set_charge(pos, BattleCatalog.COLOR_ORDER[(x * 7 + y + x * y) % 3])
	m.add_gravity_wall(Vector2i(0, 4), ">")
	m.add_neutral("scavenger", Vector2i(3, 4), 90, 2)
	m.add_enemy("melee", Vector2i(5, 4), 80, 2, {"kind": "attack", "cells": [m.player_pos]}, {"alerted": true})
	m.add_enemy("warden", Vector2i(8, 2), 145, 3, {"kind": "move", "dir": Vector2i.LEFT}, {"alerted": true})
	m.add_enemy("crossbow", Vector2i(7, 5), 55, 2)
	m.damage_enemy(m.add_enemy("melee", Vector2i(4, 3), 80, 2), 90)
	m.pads[Vector2i(2, 1)] = "power"
	m.pads[Vector2i(8, 5)] = "med"
	m.devices[Vector2i(9, 4)] = "vent"
	m.devices[Vector2i(6, 2)] = "arc"
	m.pickups[Vector2i(6, 6)] = PickupCatalog.SCATTER_KIND
	m.sub_portals[Vector2i(2, 5)] = "room"
	m.add_penalty_tile(Vector2i(2, 3), "blue")
	m.add_portal_tile(Vector2i(6, 3), "purple", 0)
	m.set_terrain(Vector2i(1, 6), "water")
	m.set_terrain(Vector2i(2, 6), "swamp")
	m.set_terrain(Vector2i(3, 6), "ice", 3)
	m.set_terrain(Vector2i(8, 6), "steam", 2)
	m.set_terrain(Vector2i(9, 6), "fire", 1)
	m.set_terrain(Vector2i(10, 6), "lava")
	var items: Dictionary = m.get("quest_items")
	var goals: Dictionary = m.get("quest_targets")
	items[Vector2i(4, 5)] = "旧工牌"
	goals[Vector2i(4, 5)] = "collect"
	goals[Vector2i(3, 4)] = "talk"
	goals[Vector2i(4, 3)] = "search"
	goals[Vector2i(2, 5)] = "visit"
	goals[m.exit_cell] = "extract"
	return m


func _visibility(m: Fixture) -> void:
	_check(Marks.targets(m, true).size() == 5, "all five goal types")
	_check(Marks.items(m, true).get(Vector2i(4, 5)) == "旧工牌", "item name")
	_check(not Marks.visible_at(m, Vector2i(-1, 0), true), "bounds before known")
	m.sight_radius = 2
	_check(Marks.targets(m, true).size() == 3 and Marks.targets(m, false).size() == 3, "fog cuts visit and extract")
	_check(Marks.bearing(m) == Vector2i(-1, 0), "nearest unknown, coarse direction only")
	m.sight_radius = 0
	m.reveal_radius = 2
	m.explored[m.exit_cell] = true
	_check(Marks.targets(m, false).has(m.exit_cell) and not Marks.targets(m, true).has(m.exit_cell), "memory only on chart")
	m.reveal_radius = 0
	m.set_sub_context(true)
	_check(Marks.items(m, false).is_empty() and Marks.targets(m, true).is_empty() and Marks.bearing(m) == Vector2i.ZERO, "sub room")
	m.set_sub_context(false)


func _run() -> void:
	_atlas()
	var m := _scene()
	_visibility(m)
	var board := Probe.new()
	board.art = ART
	board.room = ROOM
	board.exit_blocked = true
	board.fit_board = false
	board.size = Vector2(768, 512)
	board.set_state(m, [Vector2i(4, 5)], [Vector2i(5, 4)], {Vector2i(4, 5): "blue"})
	root.add_child(board)
	var map := ChartProbe.new()
	map.size = Vector2(768, 380)
	map.configure(ROOM, m)
	root.add_child(map)
	for side: int in [32, 96, 64]:
		board.tile_size = side
		await process_frame
		await process_frame
		_check(board.stamps.count("quest_item") == 1 and board.stamps.count("quest_target") == 5, "live marks at %d" % side)
		_check(board.stamps.find("chest") >= 0 and board.stamps.find("chest") < board.stamps.find("runner") and board.stamps.find("runner") < board.stamps.find("lock"), "layer order")
		_check(map.diamonds >= 5 and map.envelopes > 0, "chart markers")
	if "--field-preview" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		map.size = Vector2(768, 208)
		map.position = Vector2(0, 512)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/field-art-preview.png")
	m.sight_radius = 2
	board.set_state(m)
	map.configure(ROOM, m)
	await process_frame
	await process_frame
	_check(board.stamps.count("quest_target") == 3 and not board.stamps.has("sub_portal"), "fog fringe never gets map pins")
	m.set_sub_context(true)
	board.set_state(m)
	map.configure(ROOM, m)
	await process_frame
	await process_frame
	_check(not board.stamps.has("quest_item") and not board.stamps.has("quest_target"), "sub room board")
	_check(map.diamonds == 0 and map.envelopes == 0, "sub room chart")
	_check(m.turn == 0 and m.get("quest_targets").size() == 5, "no state mutation")
	board.free()
	map.free()
	print("FIELD_ART_TEST: all passed" if failures == 0 else "FIELD_ART_TEST: %d failures" % failures)
	quit(0 if failures == 0 else 1)
