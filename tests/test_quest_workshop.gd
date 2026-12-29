extends SceneTree
## 真弹层、真底图和真实鼠标命中。仅以五接口内存替身接收保存，绝不修改玩家任务。
const RELAY := "res://core/data/relay.tres"
const BASIN := "res://core/data/basin.tres"
const HOLD := "res://core/data/sunk_hold.tres"
const LOCAL := "user://sectors/test_local.cfg"
const DEEP := "user://sectors/test_nested.cfg"

class TestLibrary:
	extends RefCounted
	static var maps := {}
	static var tasks := []
	static var rejected := ""
	static var save_error := ""
	static var writes: Array[Dictionary] = []

	static func all_tasks() -> Array:
		return tasks

	static func room_key(value: RaidRoom) -> String:
		return maps.find_key(value)

	static func room(key: String) -> RaidRoom:
		return maps.get(key)

	static func validate(_task: Dictionary) -> String:
		return rejected

	static func save_task(task: Dictionary) -> String:
		if save_error.is_empty():
			writes.append(task.duplicate(true))
		return save_error


var _failures := 0
var _lib: Variant = TestLibrary
var _ui: Node
var _panel: Variant
var _sheet: Variant
var _saved: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: ", message)


func _run() -> void:
	_ui = root.get_node("UIManager")
	_lib.maps[RELAY] = load(RELAY)
	_lib.maps[BASIN] = load(BASIN)
	_lib.maps[HOLD] = load(HOLD)
	_lib.maps[LOCAL] = _lib.maps[RELAY].duplicate(true)
	_lib.maps[LOCAL].title = "废弃车间"
	_lib.maps[DEEP] = _lib.maps[BASIN].duplicate(true)
	_lib.maps[DEEP].title = "含子门的自制图"
	_lib.tasks = [OperationsCatalog.TASKS[0].duplicate(true), _task("busy"), _task("own")]
	var source: Array = _lib.tasks.duplicate(true)
	var base: Dictionary = _lib.maps[RELAY].features()
	var script := load("res://scenes/ui/quest_workshop.gd") as Script
	if script == null or not script.can_instantiate():
		print("FAIL: cannot load QuestWorkshop")
		quit(1)
		return
	_panel = script.new()
	_panel._library = _lib
	var rooms: Array[RaidRoom] = [_lib.maps[BASIN], _lib.maps[RELAY], null,
		_lib.maps[LOCAL], _lib.maps[DEEP]]
	_panel.setup(rooms, _lib.maps[RELAY], ["busy"])
	_panel.saved.connect(_on_saved)
	_ui.push_panel_node(_panel)
	_sheet = _panel._sheet
	await process_frame
	await process_frame
	_layout()
	await _map_edit()
	_goals()
	_stages()
	_templates()
	_validation_and_save()
	_check(_lib.tasks == source and _lib.maps[RELAY].features() == base, "sources never mutated")
	if _ui.get_top() == _panel:
		_ui.pop_panel()
	await process_frame
	await process_frame
	_check(not is_instance_valid(_panel), "panel released on pop")
	await _integration(script)
	_lib.maps.clear()
	_lib.tasks.clear()
	_lib.writes.clear()
	print("QUEST_WORKSHOP_TEST: all passed" if _failures == 0 else
		"QUEST_WORKSHOP_TEST: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _integration(script: Script) -> void:
	# 不注入替身：有真实库时只读目录，不执行保存；并行开发期间验证缺库分支。
	var panel: Variant = script.new()
	var rooms: Array[RaidRoom] = [_lib.maps[RELAY]]
	panel.setup(rooms, rooms[0], [])
	var registered := false
	for info: Dictionary in ProjectSettings.get_global_class_list():
		if info["class"] == &"QuestLibrary":
			registered = true
	_ui.push_panel_node(panel)
	await process_frame
	if registered:
		_check(panel._library != null and panel._sheet.selected("map") == RELAY,
			"real QuestLibrary resolves current room")
		_check(panel._sheet.selected("portal") == HOLD, "real library provides built-in sub-room")
		print("QuestLibrary: real read-only catalog")
	else:
		_key(KEY_S, true)
		_check(panel._sheet.buttons.save.disabled and panel._sheet.status.text.contains("任务库"),
			"missing provider disables editing and shortcuts")
		print("QuestLibrary: not registered; used in-memory contract double")
	_key(KEY_ESCAPE)
	_check(_ui.get_top() != panel, "clean Escape closes even without provider")
	await process_frame


func _task(id: String) -> Dictionary:
	return {"id": id, "kind": "委托", "department": "补给组", "title": "回收工单",
		"brief": "找到旧工牌。", "objective": "将工牌带回", "requires": "signal",
		"metric": "stages", "reward": 420, "target": 1,
		"stages": [{"map": RELAY, "goal": "collect", "objective": "拾取工牌",
			"x": 1, "y": 1, "ops": [{"x": 1, "y": 1, "kind": "item", "value": "旧工牌"}]}]}


func _layout() -> void:
	_check(_panel._step().map == RELAY, "prefers current map over first map")
	_check(_sheet.lists.portal.item_count == 2 and _sheet.selected("portal") == HOLD,
		"hold plus only non-nested custom maps")
	_check(_sheet.board.kind_at(Vector2i(4, 4)) == "white", "legacy cache on base")
	for key: String in RaidRoom.EXTRAS:
		_check(_sheet.pens.has(key), "brush available for " + key)
	for key: String in _sheet.pens:
		var btn: Button = _sheet.pens[key]
		_check(btn.size.x <= 96 and btn.size.y <= 42, "brush fits grid: " + key)
	for node: Node in _sheet.get_children():
		if node is Control:
			_check(Rect2(Vector2.ZERO, _sheet.size).encloses(node.get_rect()),
				"fits 1280x720: " + str(node.name))
	var previous: Vector2 = _panel.size
	_panel.size = Vector2(960, 540)
	_check(_sheet.scale.is_equal_approx(Vector2(0.75, 0.75)), "scales down with parent")
	_panel.size = Vector2(1600, 720)
	_check(is_equal_approx(_sheet.position.x, 160), "centers on a wide screen")
	_panel.size = previous


func _select(key: String, value: String) -> void:
	_sheet.select(key, value)
	var node: OptionButton = _sheet.lists[key]
	_check(node.selected >= 0, "option exists: " + key + " " + value)
	if node.selected >= 0:
		node.item_selected.emit(node.selected)


func _press(key: String) -> void:
	_sheet.buttons[key].pressed.emit()


func _text(key: String, value: String) -> void:
	var node: LineEdit = _sheet.fields[key]
	node.text = value
	node.text_changed.emit(value)


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = pos
		event.global_position = pos
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _key(code: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = true
	root.push_input(event, true)


func _paint(tool: String, cell: Vector2i) -> void:
	_sheet.pens[tool].pressed.emit()
	_sheet.board.cell_pressed.emit(cell, false)


func _answer(yes: bool) -> void:
	_check(_panel._confirm.visible, "confirmation shown")
	_panel._confirm.hide()
	if yes:
		_panel._confirm.confirmed.emit()
	else:
		_panel._confirm.canceled.emit()


func _map_edit() -> void:
	var box := Vector2i(4, 4)
	for cell: Vector2i in [_lib.maps[RELAY].spawn, _lib.maps[RELAY].exit_cell,
		Vector2i.ZERO, Vector2i(6, 5), Vector2i(8, 5), Vector2i(10, 3), Vector2i(-1, 1)]:
		_paint("white", cell)
		_paint("hide", cell)
	_paint("scavenger", box)
	_check(_panel._undo.is_empty(), "protected, occupied and invalid cells do not dirty history")
	await _click(_sheet.pens.hide.get_global_rect().get_center())
	var board: Control = _sheet.board
	var center: Vector2 = (Vector2(box) + Vector2.ONE * 0.5) * board.pitch
	var pos := board.get_global_transform() * center
	await _click(pos)
	_check(board.kind_at(box).is_empty() and _panel._step().ops.size() == 1,
		"real click hides fixed point")
	_paint("scavenger", box)
	_paint("green", box)
	_check(board.kind_at(box) == "scavenger" and _panel._step().ops.size() == 2,
		"one replacement per hidden cell")
	_select("goal", "talk")
	_paint("mark", Vector2i(2, 2))
	_check(board.target == RaidRoom.OFF, "talk rejects a non-NPC")
	_paint("mark", box)
	_check(board.target == box, "talk binds effective NPC")
	await _click(pos, MOUSE_BUTTON_RIGHT)
	_check(board.target == RaidRoom.OFF and board.kind_at(box).is_empty(), "peel added layer")
	_key(KEY_Z, true)
	_check(board.target == box and board.kind_at(box) == "scavenger", "undo restores marker too")
	_key(KEY_Y, true)
	_paint("restore", box)
	_check(board.kind_at(box) == "white" and _panel._step().ops.is_empty(), "peel hidden layer")
	var previous: Vector2 = _panel.size
	_panel.size = Vector2(960, 540)
	_sheet.zoom.value = 56
	await process_frame
	await process_frame
	var scroll: ScrollContainer = _sheet.scroll
	var expected := (board.size - scroll.size) * 0.5
	var actual := Vector2(scroll.scroll_horizontal, scroll.scroll_vertical)
	_check(actual.distance_to(expected) < 3.0 and actual.x > 0,
		"zoom centers the enlarged board: %s vs %s" % [actual, expected])
	_sheet.pens.hide.pressed.emit()
	center = (Vector2(box) + Vector2.ONE * 0.5) * board.pitch
	await _click(board.get_global_transform() * center)
	_check(board.masked.has(box), "real click after parent scale, zoom and scroll")
	_press("undo")
	_panel.size = previous
	_press("fit")
	await process_frame
	_check(_sheet.scroll.scroll_horizontal == 0 and board.kind_at(box) == "white", "fit resets")


func _goals() -> void:
	var cell := Vector2i(1, 1)
	_select("goal", "search")
	_paint("mark", Vector2i(4, 4))
	_check(_panel._step().x == 4, "search original box")
	_select("goal", "collect")
	_paint("item", cell)
	_check(_panel._step().ops.is_empty(), "item name required")
	_sheet.item.text = "  矿灯  "
	_paint("item", cell)
	_paint("mark", cell)
	_check(_panel._step().x == 1 and _sheet.board.added.get(cell, {}).get("value") == "矿灯",
		"named plot item")
	_select("goal", "visit")
	_select("portal", LOCAL)
	_paint("portal", Vector2i(2, 1))
	_paint("mark", Vector2i(2, 1))
	_check(_panel._step().x == 2 and _sheet.board.added.get(Vector2i(2, 1), {}).get("value") == LOCAL,
		"visit uses selected room key")
	_check(_sheet.board.describe(Vector2i(2, 1)).contains("废弃车间"), "portal shows custom title")
	_select("map", BASIN)
	_answer(false)
	_check(_panel._step().map == RELAY and _sheet.selected("map") == RELAY, "cancel map change")
	_select("map", BASIN)
	_answer(true)
	_check(_panel._step().ops.is_empty() and _panel._step().x == -1, "new map resets overlays")
	_paint("mark", Vector2i(6, 21))
	_check(_panel._step().y == 21, "original sub-portal is a target")
	_press("undo")
	_press("undo")
	_check(_panel._step().map == RELAY and _panel._step().ops.size() == 2, "undo map change")


func _stages() -> void:
	_press("add")
	_select("map", LOCAL)
	_check(_sheet.lists.portal.item_count == 1, "cannot recursively visit this custom map")
	_text("step", "从车间安全撤离")
	_check(_panel._draft.target == 2 and _panel._step().goal == "extract", "add one goal")
	_press("up")
	_check(_panel._draft.stages[0].map == LOCAL and _panel._draft.stages[1].ops.size() == 2,
		"move whole stages, never share overlays")
	_press("down")
	_press("remove")
	_press("remove")
	_check(_panel._draft.target == 1 and _panel._step().map == RELAY, "protect last stage")
	_press("undo")
	_check(_panel._draft.target == 2 and _sheet.fields.step.text == "从车间安全撤离",
		"undo delete with selected stage and description")
	_text("title", "保留草稿")
	_check(_sheet.buttons.redo.disabled, "new edit clears redo")
	_key(KEY_ESCAPE)
	_answer(false)
	_check(_ui.get_top() == _panel and _panel._draft.title == "保留草稿", "cancel Escape")
	_press("new")
	_answer(true)
	_check(_panel._undo.is_empty() and _panel._draft.title == "", "new resets undo")


func _templates() -> void:
	_select("source", "signal")
	_check(_sheet.buttons.load.disabled, "built-ins are copy only")
	_press("copy")
	_check(_panel._draft.id != "signal" and _panel._draft.kind == "支线"
		and _panel._draft.metric == "stages" and _panel._draft.target == 1, "legacy conversion")
	_text("id", "signal")
	_press("save")
	_select("source", "busy")
	_check(_sheet.buttons.load.disabled, "accepted or completed IDs are copy only")
	_press("copy")
	_answer(true)
	_check(_panel._draft.id != "busy" and _panel._step().ops.size() == 1, "locked deep copy")
	_paint("restore", Vector2i(1, 1))
	_text("id", "busy")
	_press("save")
	_check(_lib.writes.is_empty() and _sheet.status.text.contains("锁定"), "no locked overwrite")
	_select("source", "own")
	_press("load")
	_answer(false)
	_check(_panel._step().ops.is_empty(), "cancel load preserves copy")
	_press("load")
	_answer(true)
	_check(_panel._draft.id == "own" and not _sheet.fields.id.editable
		and _sheet.selected("requires") == "signal", "edit own task with stable ID")
	_select("requires", "busy")
	_text("title", "修订版")
	_press("undo")
	_check(_sheet.fields.title.text == "回收工单", "whole form supports undo")
	_press("redo")


func _on_saved(id: String) -> void:
	_check(_ui.get_top() == _panel, "signal before pop")
	_saved.append(id)


func _validation_and_save() -> void:
	_text("reward", "abc")
	_press("save")
	_check(_sheet.status.text.contains("整数"), "bad input not coerced to zero")
	_text("reward", "800")
	_lib.rejected = "测试校验错误"
	_press("save")
	_check(_sheet.status.text.contains(_lib.rejected) and _lib.writes.is_empty(),
		"validate gates save")
	_lib.rejected = ""
	_lib.save_error = "测试写入失败"
	_press("save")
	_check(_sheet.status.text.contains(_lib.save_error) and _saved.is_empty()
		and _ui.get_top() == _panel, "failed save retains dirty panel")
	_lib.save_error = ""
	_key(KEY_S, true)
	_check(_saved == ["own"] and _ui.get_top() != _panel and _lib.writes.size() == 1,
		"successful Ctrl+S saves once and pops")
	if _lib.writes.size() == 1:
		var expected := _task("own")
		expected.title = "修订版"
		expected.reward = 800
		expected.requires = "busy"
		_check(_lib.writes[0] == expected, "exact schema and integer reward")
