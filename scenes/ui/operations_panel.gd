class_name OperationsPanel
extends Control
## 部门和特勤处的纯视图；只发出操作意图，由大厅控制器发送 Command。
signal action_requested(action: String, id: String)

@export_enum("tasks", "facilities") var page := "tasks"
var _base: OperationsModel
var _category := "主线"
var _selected := "signal"
var _body: Control
## 卡片/分类按钮的引用：每次 _rebuild() 后把键盘焦点还给原按钮（不因重建而丢失焦点）。
var _task_buttons := {}
var _category_buttons := {}


func set_state(base: OperationsModel) -> void:
	_base = base
	_rebuild()


func _rebuild() -> void:
	if _base == null:
		return
	if is_instance_valid(_body):
		remove_child(_body)
		_body.queue_free()
	_task_buttons.clear()
	_category_buttons.clear()
	_body = Control.new()
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_body)
	if page == "tasks":
		_tasks()
	else:
		_facilities()


func _label(parent: Control, text: String, rect: Rect2, font_size := 16,
		color := PixelUI.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, rect: Rect2, callback: Callable,
		primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.position = rect.position
	button.size = rect.size
	if primary:
		button.theme_type_variation = &"Action"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _panel(rect: Rect2) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	_body.add_child(panel)
	return panel


func _tasks() -> void:
	_label(_body, "部门", Rect2(32, 100, 300, 45), 30)
	_label(_body, "任务档案  /  接取目标，带着成果归来。", Rect2(130, 109, 720, 30),
		15, PixelUI.TEXT_SUB)
	var categories := ["主线", "支线", "委托"]
	for i: int in range(categories.size()):
		var kind: String = categories[i]
		var cat_btn := _button(_body, kind, Rect2(32 + i * 128, 160, 116, 40),
			_choose_category.bind(kind), kind == _category)
		_category_buttons[kind] = cat_btn
	_label(_body, "完成记录  %02d / %02d" % [_base.claimed.size(), OperationsCatalog.TASKS.size()],
		Rect2(1000, 164, 245, 30), 14, PixelUI.TEXT_SUB)
	var row := 0
	for task: Dictionary in OperationsCatalog.TASKS:
		if task.kind != _category:
			continue
		var id: String = task.id
		var card := _panel(Rect2(32, 222 + row * 132, 378, 116))
		_label(card, "%s  /  %s" % [task.department, _base.status(id)],
			Rect2(18, 12, 340, 24), 13, PixelUI.TEXT_SUB)
		_label(card, task.title, Rect2(18, 39, 342, 32), 23)
		_label(card, "%d 信用    /    %d / %d" % [task.reward,
			_base.progress.get(id, 0), task.target], Rect2(18, 78, 340, 24), 14,
			PixelUI.GOLD)
		var hit := _button(card, "", Rect2(0, 0, 378, 116), _choose_task.bind(id))
		hit.tooltip_text = task.objective
		var selected := id == _selected
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0, 0, 0, 0)
		normal.border_color = PixelUI.GOLD_HI if selected else PixelUI.GOLD_DEEP
		normal.set_border_width_all(1)
		normal.border_width_left = 3 if selected else 1
		hit.add_theme_stylebox_override("normal", normal)
		var hover: StyleBoxFlat = normal.duplicate()
		hover.bg_color = Color(1, 0.922, 0.627, 0.07)
		hit.add_theme_stylebox_override("hover", hover)
		var pressed: StyleBoxFlat = hover.duplicate()
		pressed.bg_color = Color(1, 0.922, 0.627, 0.14)
		hit.add_theme_stylebox_override("pressed", pressed)
		_task_buttons[id] = hit
		row += 1
	_label(_body, "行动规则\n接取后开始累计；成功撤离才计入目标。\n委托为一次性订单，完成后留在档案中。",
		Rect2(34, 524, 370, 110), 14, PixelUI.TEXT_MUTE)
	var def := OperationsCatalog.task(_selected)
	if def.is_empty():
		return
	var detail := _panel(Rect2(434, 222, 814, 428))
	_label(detail, "%s  /  %s档案" % [def.department, def.kind],
		Rect2(32, 24, 500, 28), 14, PixelUI.GOLD_HI)
	_label(detail, def.title, Rect2(32, 66, 720, 48), 32)
	_label(detail, def.brief, Rect2(32, 127, 728, 65), 17, PixelUI.TEXT_SUB)
	var status := _base.status(_selected)
	var objective: String = def.objective
	if status == "未解锁":
		objective = "前置任务：" + String(OperationsCatalog.task(def.requires).title)
	_label(detail, objective, Rect2(32, 211, 730, 32), 18)
	var progress := ProgressBar.new()
	progress.position = Vector2(32, 260)
	progress.size = Vector2(610, 6)
	progress.show_percentage = false
	progress.max_value = int(def.target)
	progress.value = int(_base.progress.get(_selected, 0))
	detail.add_child(progress)
	_label(detail, "%d / %d" % [progress.value, def.target], Rect2(660, 247, 110, 30),
		17, PixelUI.GOLD_HI)
	_label(detail, "任务报酬\n%d  据点信用" % def.reward,
		Rect2(32, 316, 360, 70), 17, PixelUI.GOLD)
	var action := ""
	var button_text := status
	match status:
		"可接取":
			action = "accept"
			button_text = "接取任务"
		"可领取":
			action = "claim"
			button_text = "领取报酬"
		"进行中":
			action = "track"
			button_text = "取消追踪" if _base.tracked == _selected else "追踪任务"
	var button := _button(detail, button_text, Rect2(540, 335, 242, 52),
		action_requested.emit.bind(action, _selected), not action.is_empty())
	button.disabled = action.is_empty()
	if button.disabled:
		button.tooltip_text = "当前任务状态：%s" % status
	if _base.tracked == _selected:
		_label(detail, "正在追踪", Rect2(600, 24, 180, 28), 14, PixelUI.GOLD_HI)


func _choose_category(category: String) -> void:
	_category = category
	for task: Dictionary in OperationsCatalog.TASKS:
		if task.kind == category:
			_selected = task.id
			break
	_rebuild()
	var restore: Button = _category_buttons.get(category)
	if is_instance_valid(restore):
		restore.grab_focus()


func _choose_task(id: String) -> void:
	_selected = id
	_rebuild()
	var restore: Button = _task_buttons.get(id)
	if is_instance_valid(restore):
		restore.grab_focus()


func _facilities() -> void:
	_label(_body, "特勤处", Rect2(32, 100, 250, 45), 30)
	_label(_body, "设施建设  /  为每一次归来，准备更好的出发。", Rect2(164, 109, 770, 30),
		15, PixelUI.TEXT_SUB)
	_label(_body, "升级后立即扩展仓库，角色属性加成将在下一次出击生效。",
		Rect2(34, 157, 1100, 30), 14, PixelUI.TEXT_SUB)
	for i: int in range(OperationsCatalog.FACILITIES.size()):
		var def: Dictionary = OperationsCatalog.FACILITIES[i]
		var id: String = def.id
		var level := int(_base.levels[id])
		var card := _panel(Rect2(32 + i * 410, 211, 396, 439))
		_label(card, def.code, Rect2(24, 16, 348, 24), 12, PixelUI.TEXT_SUB)
		var diagram := FacilitySchematic.new()
		diagram.kind = i
		diagram.level = level
		diagram.position = Vector2(24, 54)
		diagram.size = Vector2(348, 112)
		diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(diagram)
		_label(card, def.title, Rect2(24, 182, 260, 34), 26)
		_label(card, "LV.%02d" % level, Rect2(292, 184, 85, 32), 20, PixelUI.GOLD_HI)
		_label(card, def.brief, Rect2(24, 230, 348, 47), 15, PixelUI.TEXT_SUB)
		_label(card, OperationsCatalog.effect(id, level), Rect2(24, 294, 348, 28),
			17, PixelUI.GOLD_HI)
		var full := level >= OperationsCatalog.MAX_LEVEL
		_label(card, "已达设施等级上限" if full else "下一级：" + OperationsCatalog.effect(id, level + 1),
			Rect2(24, 326, 348, 28), 14, PixelUI.TEXT_SUB)
		var cost := _base.upgrade_cost(id)
		var available := not full and _base.credits >= cost
		var text := "已满级" if full else "升级设施    %d 信用" % cost
		if not full and not available:
			text = "信用不足    %d / %d" % [_base.credits, cost]
		var button := _button(card, text, Rect2(24, 374, 348, 44),
			action_requested.emit.bind("upgrade", id), available)
		button.disabled = not available
		if button.disabled:
			button.tooltip_text = "设施已满级" if full else "信用不足：需要 %d，当前 %d" % [cost, _base.credits]


class FacilitySchematic extends Control:
	var kind := 0
	var level := 1

	func _draw() -> void:
		var ink: Color = PixelUI.CYAN_HI
		draw_rect(Rect2(Vector2.ZERO, size), PixelUI.DARKER)
		for x: int in range(0, int(size.x), 16):
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.51, 0.36, 0.16, 0.22))
		for y: int in range(0, int(size.y), 16):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.51, 0.36, 0.16, 0.22))
		match kind:
			0:
				for x: int in range(3):
					for y: int in range(2):
						var r := Rect2(105 + x * 46, 22 + y * 32, 38, 26)
						draw_rect(r, ink, false, 1.5)
						draw_line(r.position + Vector2(12, 6), r.position + Vector2(26, 6), ink)
			1:
				draw_line(Vector2(112, 54), Vector2(236, 54), ink, 5)
				for x: int in [112, 126, 220, 234]:
					draw_rect(Rect2(x, 30, 8, 48), ink, false, 2)
			2:
				draw_rect(Rect2(124, 26, 100, 56), ink, false, 2)
				draw_rect(Rect2(224, 43, 8, 22), ink)
				for j: int in range(level):
					draw_rect(Rect2(132 + j * 22, 34, 16, 40), PixelUI.CYAN_SH)
		for j: int in range(4):
			draw_rect(Rect2(12 + j * 13, 92, 8, 4), ink if j < level else PixelUI.SOCKET)
