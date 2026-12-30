class_name QuestWorkshop
extends Control
## 大厅入栈前传入地图和锁定快照。只编辑本地草稿，持久化成功后通知大厅。
signal saved(id: String)

const Sheet := preload("res://scenes/ui/quest_sheet.gd")
const HOLD := "res://core/data/sunk_hold.tres"
const HISTORY_LIMIT := 60

var _library: Variant
var _rooms: Array[RaidRoom] = []
var _initial: RaidRoom
var _locked: Array = []
var _maps := {}
var _portals := {}
var _tasks := {}
var _default_map := ""
var _sheet := Sheet.new()
var _confirm := ConfirmationDialog.new()
var _pending := Callable()
var _draft := {}
var _clean := {}
var _editing := ""
var _index := 0
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _typing := ""


func setup(rooms: Array[RaidRoom], current: RaidRoom, locked: Array) -> void:
	_rooms = rooms.duplicate()
	_initial = current
	_locked = locked.duplicate()


func _ready() -> void:
	theme = preload("res://assets/art/field_theme.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = PixelUI.PANEL_BG
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_sheet)
	resized.connect(_resize_sheet)
	_resize_sheet()
	add_child(_confirm)
	_confirm.title = "任务工坊"
	_confirm.cancel_button_text = "继续编辑"
	_confirm.confirmed.connect(_confirmed)
	_confirm.canceled.connect(_canceled)
	# 只约定全局类名，不硬编码数据层脚本路径。测试可在入树前注入五接口替身。
	if _library == null:
		for info: Dictionary in ProjectSettings.get_global_class_list():
			if info["class"] == &"QuestLibrary":
				_library = load(info.path)
				break
	_sheet.action.connect(_action)
	if _library == null:
		_sheet.notice("任务库尚未注册，请完成 QuestLibrary 集成并刷新项目类缓存。", true)
		for child: Node in _sheet.get_children():
			if child is BaseButton and child != _sheet.buttons.close:
				child.disabled = true
			elif child is LineEdit or child is TextEdit:
				child.editable = false
		return
	_sheet.picked.connect(_pick)
	_sheet.edited.connect(_edit)
	_sheet.editing_ended.connect(_stop_typing)
	_sheet.board.cell_pressed.connect(_paint)
	_catalog()
	_open()


func _resize_sheet() -> void:
	var ratio := size / Sheet.DESIGN
	_sheet.scale = Vector2.ONE * minf(ratio.x, ratio.y)
	_sheet.position = (size - Sheet.DESIGN * _sheet.scale) / 2.0


func _catalog() -> void:
	var hold: RaidRoom = _library.room(HOLD)
	if hold != null:
		_portals[HOLD] = hold.title
	var exchange: RaidRoom = _library.room(NightOrders.EXCHANGE)
	if exchange != null:
		_portals[NightOrders.EXCHANGE] = exchange.title
	var preferred: String = _library.room_key(_initial) if _initial != null else ""
	for room: RaidRoom in _rooms:
		if room == null:
			continue
		var key: String = _library.room_key(room)
		if key.is_empty() or _maps.has(key) or key == HOLD:
			continue
		_maps[key] = room
		_sheet.option("map", "地图  /  " + room.title, key)
		if _default_map.is_empty() or key == preferred:
			_default_map = key
		if key.begins_with("user://sectors/") and key.ends_with(".cfg"):
			if room.sub_portals.is_empty():
				_portals[key] = room.title
	_sheet.board.portal_names = _portals
	for goal: String in Sheet.GOALS:
		_sheet.option("goal", Sheet.GOALS[goal], goal)
	for task: Dictionary in _library.all_tasks():
		var tag := "自制" if task.metric == "stages" else "原版"
		if task.id in _locked:
			tag = "锁定"
		elif task.has("requires_all"):
			tag = "叙事"
		elif task in NightOrders.TASKS:
			tag = "原版"
			_locked.append(task.id)
		_tasks[task.id] = task
		_sheet.option("source", "[%s]  %s  /  %s" % [tag, task.title, task.id], task.id)
	_source_changed()


func _source_changed() -> void:
	var id := _sheet.selected("source")
	var editable := _can_edit(id)
	_sheet.buttons.load.disabled = not editable
	_sheet.buttons.load.tooltip_text = "载入自制任务" if editable else "原版或锁定任务只能复制"
	_sheet.buttons.copy.disabled = not _tasks.has(id)


func _can_edit(id: String) -> bool:
	return _tasks.has(id) and _tasks[id].metric == "stages" and id not in _locked and not _tasks[id].has("requires_all")


func _transfer() -> void:
	var window := get_node_or_null("NarrativeTransfer") as ConfirmationDialog
	if window == null:
		window = preload("res://scenes/ui/narrative_transfer.gd").new()
		window.name = "NarrativeTransfer"
		add_child(window)
		window.connect("message", _sheet.notice)
		window.connect("imported", _on_imported)
	window.call("open", _rooms, _locked, _clean != _draft)


func _on_imported(id: String) -> void:
	saved.emit(id)
	_pop()


func _next_id() -> String:
	var n := 1
	while _tasks.has("work_%03d" % n) or "work_%03d" % n in _locked:
		n += 1
	return "work_%03d" % n


func _new_stage(key: String) -> Dictionary:
	return {"map": key, "goal": "extract", "objective": Sheet.GOALS.extract,
		"x": -1, "y": -1, "ops": []}


func _open(id := "", as_copy := false) -> void:
	if not id.is_empty() and not as_copy and not _can_edit(id):
		_sheet.notice("原版和锁定任务只能复制为新工单。", true)
		return
	var source: Dictionary = _tasks.get(id, {})
	var staged: bool = source.get("metric", "") == "stages"
	var stages: Array = source.stages.duplicate(true) if staged else [_new_stage(_default_map)]
	if stages.is_empty():
		stages.append(_new_stage(_default_map))
	_editing = "" if as_copy else id
	_draft = {
		"id": _next_id() if _editing.is_empty() else id,
		"kind": "委托" if source.get("kind") == "委托" else "支线",
		"title": str(source.get("title", "")) + (" 副本" if as_copy else ""),
		"brief": source.get("brief", ""), "department": source.get("department", "勘探组"),
		"objective": source.get("objective", "按顺序完成各阶段并成功撤离"),
		"requires": source.get("requires", ""), "reward": str(source.get("reward", 500)),
		"metric": "stages", "target": stages.size(), "stages": stages,
	}
	_clean = {} if as_copy else _draft.duplicate(true)
	_index = 0
	_undo.clear()
	_redo.clear()
	_sheet.lists.requires.clear()
	_sheet.option("requires", "无前置任务", "")
	for key: String in _tasks:
		if key != _editing:
			_sheet.option("requires", str(_tasks[key].title) + "  /  " + key, key)
	if not _draft.requires.is_empty() and not _tasks.has(_draft.requires):
		_sheet.option("requires", "已失效：" + _draft.requires, _draft.requires)
	_sheet.choose("mark")
	_sheet.item.clear()
	_refresh(true)
	if _maps.is_empty():
		_sheet.notice("没有可选主地图，无法保存。请先在大厅准备地图。", true)
	elif as_copy and not staged:
		_sheet.notice("已复制原版文案。原统计规则不沿用，请改写总目标并设置阶段，默认只要求成功撤离。")
	elif as_copy:
		_sheet.notice("已复制完整阶段并分配新编号，原工单不受影响。")
	else:
		_sheet.notice("每个阶段选一张主地图、一个目标。完成目标并成功撤离才计一次。")


func _step() -> Dictionary:
	return _draft.stages[_index]


func _refresh(fit := false) -> void:
	_stop_typing()
	var stage := _step()
	var count: int = _draft.stages.size()
	_sheet.show_fields(_draft, _index, not _editing.is_empty())
	_sheet.counter.text = "02   阶段   %02d / %02d" % [_index + 1, count]
	_sheet.buttons.remove.disabled = count <= 1
	_sheet.buttons.up.disabled = _index == 0
	_sheet.buttons.down.disabled = _index == count - 1
	_sheet.lists.stage.clear()
	for i: int in range(count):
		var s: Dictionary = _draft.stages[i]
		var title: String = _maps[s.map].title if _maps.has(s.map) else "地图失效"
		_sheet.option("stage", "%02d   %s · %s" % [i + 1, title, Sheet.GOALS[s.goal]], str(i))
	_sheet.select("stage", str(_index))
	_sheet.select("map", stage.map)
	_sheet.select("goal", stage.goal)
	var room: RaidRoom = _maps.get(stage.map)
	var previous := _sheet.selected("portal")
	_sheet.lists.portal.clear()
	for key: String in _portals:
		if key == stage.map or (room != null and _portals[key] == room.title):
			continue
		_sheet.option("portal", _portals[key], key)
		if key == previous:
			_sheet.select("portal", key)
	_sheet.board.show_stage(room, stage)
	if fit:
		_sheet.fit()
	_update_state()
	_hint()


func _update_state() -> void:
	_sheet.state.text = "新单" if _editing.is_empty() else "编辑"
	_sheet.state.text += " · 未保存" if _clean != _draft else " · 无改动"
	_sheet.buttons.undo.disabled = _undo.is_empty()
	_sheet.buttons.redo.disabled = _redo.is_empty()


func _hint() -> void:
	var stage := _step()
	var goal: String = Sheet.GOALS[stage.goal]
	var label := "无需选格" if stage.goal == "extract" else "待标记"
	if _sheet.board.target != RaidRoom.OFF:
		label = "(%d, %d)" % [stage.x, stage.y]
	_sheet.marker.text = "目标 %s   /   改动 %d" % [label, stage.ops.size()]
	var text := "左键点普通色块放置。替换原物前，请先屏蔽。"
	match _sheet.pen:
		"mark":
			text = "左键点图中对应点位：" + goal + "。"
			if stage.goal == "extract":
				text = "撤离无需选格。要设置交谈、拾取等目标，请切换地图下方的目标类型。"
		"item":
			text = "填好道具中文名，再点图中空格放置。"
		"portal":
			text = "选好副本，再点空格放门。不允许嵌套或指向本图。"
		"hide":
			text = "点底图已有点位将其屏蔽，原格可再新增一个点位。"
		"restore":
			text = "点改动格逐层撤回：先移除新增，再恢复底图原物。"
	_sheet.instruction.text = text


func _snapshot() -> Dictionary:
	return {"task": _draft.duplicate(true), "index": _index}


func _checkpoint() -> void:
	_undo.append(_snapshot())
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_stop_typing()
	_sheet.notice("")


func _history(forward: bool) -> void:
	var src := _redo if forward else _undo
	var dst := _undo if forward else _redo
	if src.is_empty():
		return
	dst.append(_snapshot())
	var old_map: String = _step().map
	var snap: Dictionary = src.pop_back()
	_draft = snap.task
	_index = snap.index
	_refresh(old_map != _step().map)
	_sheet.notice("已重做。" if forward else "已撤销。")


func _stop_typing() -> void:
	_typing = ""


func _edit(key: String, value: String) -> void:
	if key == "id" and not _editing.is_empty():
		return
	var obj := _step() if key in ["step", "line"] else _draft
	var field := "objective" if key == "step" else key
	if obj.get(field, "") == value:
		return
	if _typing != key:
		_checkpoint()
		_typing = key
	obj[field] = value
	_update_state()


func _pick(key: String, value: String) -> void:
	_stop_typing()
	match key:
		"source":
			_source_changed()
		"pen":
			_hint()
		"portal":
			_sheet.choose("portal")
			_hint()
		"kind", "requires":
			_edit(key, value)
			_stop_typing()
		"stage":
			_index = int(value)
			_refresh(true)
		"map":
			if value == _step().map:
				return
			if not _step().ops.is_empty() or _sheet.board.target != RaidRoom.OFF:
				_sheet.select("map", _step().map)
				_ask("切换地图会清空本阶段的点位改动和目标坐标。", "切换地图", _change_map.bind(value))
			else:
				_change_map(value)
		"goal":
			var stage := _step()
			if stage.goal != value:
				_checkpoint()
				if stage.objective in ["", Sheet.GOALS[stage.goal]]:
					stage.objective = Sheet.GOALS[value]
				stage.goal = value
				_target(RaidRoom.OFF)
			_sheet.choose("mark")
			_refresh()


func _change_map(key: String) -> void:
	_checkpoint()
	_step().map = key
	_step().ops = []
	_target(RaidRoom.OFF)
	_refresh(true)


func _reorder(key: String) -> void:
	var stages: Array = _draft.stages
	if _sheet.buttons[key].disabled:
		return
	_checkpoint()
	match key:
		"add":
			stages.insert(_index + 1, _new_stage(_step().map))
			_index += 1
		"remove":
			stages.remove_at(_index)
			_index = mini(_index, stages.size() - 1)
		"up", "down":
			var stage := _step()
			stages.remove_at(_index)
			_index += -1 if key == "up" else 1
			stages.insert(_index, stage)
	_draft.target = stages.size()
	_refresh(true)


func _target(cell: Vector2i) -> void:
	_step().x = cell.x
	_step().y = cell.y


func _paint(cell: Vector2i, restore: bool) -> void:
	var board := _sheet.board
	if not board.contains_cell(cell):
		return
	var stage := _step()
	var tool := "restore" if restore else _sheet.pen
	if tool == "mark":
		if stage.goal == "extract":
			_sheet.notice("成功撤离不需要标记。要布置物件，请选右侧画笔。")
			return
		if not board.matches(cell, stage.goal):
			_sheet.notice("目标不匹配：请先布置或点选对应物件。当前目标：" + Sheet.GOALS[stage.goal], true)
			return
		if cell == board.target:
			return
		_checkpoint()
		_target(cell)
	elif tool == "restore":
		var removed := false
		for i: int in range(stage.ops.size() - 1, -1, -1):
			var op: Dictionary = stage.ops[i]
			if Vector2i(op.x, op.y) == cell:
				_checkpoint()
				stage.ops.remove_at(i)
				removed = true
				break
		if cell == board.target:
			if not removed:
				_checkpoint()
			_target(RaidRoom.OFF)
		elif not removed:
			return
	else:
		var problem := board.paint_error(cell, tool)
		if not problem.is_empty():
			_sheet.notice(problem, true)
			return
		var value := ""
		if tool == "portal":
			value = _sheet.selected("portal")
		elif tool == "item":
			value = _sheet.item.text.strip_edges()
		if tool in ["item", "portal"] and value.is_empty():
			_sheet.notice("请先填道具中文名。" if tool == "item" else "请先选择有效副本。", true)
			return
		_checkpoint()
		stage.ops.append({"x": cell.x, "y": cell.y, "kind": tool, "value": value})
		if tool == "hide" and board.target == cell:
			_target(RaidRoom.OFF)
	_refresh()
	_sheet.notice("%s   /   %s" % [board.NAMES[tool], board.describe(cell)])


func _payload() -> Dictionary:
	var task := _draft.duplicate(true)
	for key: String in ["id", "title", "brief", "department", "objective"]:
		task[key] = task[key].strip_edges()
	task.reward = str(task.reward).strip_edges().to_int()
	for stage: Dictionary in task.stages:
		stage.objective = stage.objective.strip_edges()
	return task


func _problem(task: Dictionary) -> String:
	if task.id in _locked or (not _editing.is_empty() and task.id != _editing):
		return "不能覆盖锁定工单或修改已存编号。"
	if _editing.is_empty():
		for existing: Dictionary in _library.all_tasks():
			if existing.id == task.id:
				return "编号已存在。请换一个编号，或载入可编辑的自制工单。"
	var id: String = task.id
	if id.is_empty() or id.to_lower() != id or not ("q" + id).is_valid_identifier():
		return "编号只允许英文小写字母、数字、下划线。"
	if not str(_draft.reward).strip_edges().is_valid_int():
		return "信用报酬必须填写整数。"
	for i: int in range(task.stages.size()):
		var stage: Dictionary = task.stages[i]
		if not _maps.has(stage.map):
			return "第 %d 阶段缺少可用主地图，请重新选择。" % (i + 1)
		if stage.goal != "extract" and (stage.x < 0 or stage.y < 0):
			return "第 %d 阶段尚未标记目标，请用「标记目标」点击对应格。" % (i + 1)
	return _library.validate(task)


func _validate(save: bool) -> void:
	var task := _payload()
	var problem := _problem(task)
	if not problem.is_empty():
		_sheet.notice("校验未通过：" + problem, true)
		return
	if not save:
		_sheet.notice("校验通过。共 %d 个阶段，完成后获得 %d 信用。" % [task.target, task.reward])
		return
	var error: String = _library.save_task(task)
	if not error.is_empty():
		_sheet.notice("保存失败：" + error, true)
		return
	_clean = _draft.duplicate(true)
	saved.emit(task.id)
	_pop()


func _action(key: String) -> void:
	if _confirm.visible or UIManager.get_top() != self:
		return
	if _library == null:
		if key == "close":
			_pop()
		return
	_stop_typing()
	match key:
		"bundle":
			_transfer()
		"close", "new", "load", "copy":
			var id := _sheet.selected("source")
			if key == "load" and not _can_edit(id):
				_sheet.notice("网站工单请在叙事工坊修改；原版和锁定任务只能复制。", true)
				return
			if key == "copy" and _tasks.has(id) and NarrativePack.dependencies(_tasks[id]).size() > 1:
				_sheet.notice("多前置汇合任务请在网站复制，游戏内单前置编辑会丢失条件。", true)
				return
			var next := _open.bind("" if key == "new" else id, key == "copy")
			if key == "close":
				next = _pop
			if _clean == _draft:
				next.call()
			else:
				_ask("当前工单还有未保存的修改，确定放弃吗？", "放弃修改", next)
		"undo", "redo":
			_history(key == "redo")
		"validate", "save":
			_validate(key == "save")
		"add", "remove", "up", "down":
			_reorder(key)
		"fit":
			_sheet.fit()


func _pop() -> void:
	if UIManager.get_top() == self:
		UIManager.pop_panel()


func _ask(text: String, ok: String, next: Callable) -> void:
	_pending = next
	_confirm.dialog_text = text
	_confirm.ok_button_text = ok
	_confirm.popup_centered()
	_confirm.get_cancel_button().grab_focus()


func _canceled() -> void:
	_pending = Callable()


func _confirmed() -> void:
	var next := _pending
	_pending = Callable()
	if next.is_valid() and UIManager.get_top() == self:
		next.call()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if UIManager.get_top() != self or _confirm.visible:
		return
	var key := ""
	if event.keycode == KEY_ESCAPE:
		key = "close"
	elif event.is_command_or_control_pressed():
		if event.keycode == KEY_S:
			key = "save"
		elif event.keycode in [KEY_Z, KEY_Y]:
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit or focus is TextEdit:
				return
			key = "redo" if event.shift_pressed or event.keycode == KEY_Y else "undo"
	if not key.is_empty():
		get_viewport().set_input_as_handled()
		_action(key)
