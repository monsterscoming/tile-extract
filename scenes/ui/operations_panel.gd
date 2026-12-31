class_name OperationsPanel
extends Control
## 委托板（任务）和驻地工坊（设施）的纯视图；只发出操作意图，由大厅控制器发送 Command。
signal action_requested(action: String, id: String)

@export_enum("tasks", "facilities") var page := "tasks"
var _base: OperationsModel
var _category := "主线"
var _selected := "signal"
var _body: Control
## 卡片/分类按钮的引用：每次 _rebuild() 后把键盘焦点还给原按钮（不因重建而丢失焦点）。
var _task_buttons := {}
var _category_buttons := {}

## 驻地工坊呈现层等级四阶：只映射视觉，不改 OperationsCatalog.rank_color
## （它被测试与物品品质/Notion 同步契约锁死为绿/蓝/紫/金阶）。
const WORKSHOP_RANK_INK := [
	PixelUI.ENAMEL_TIN,    # 绿阶 → 锡光
	PixelUI.ENAMEL_RAIN,   # 蓝阶 → 雨光
	PixelUI.ENAMEL_AMBER,  # 紫阶 → 琥珀
	PixelUI.ENAMEL_PAPER,  # 金阶 → 灯纸
]


static func _workshop_rank_ink(level: int) -> Color:
	return WORKSHOP_RANK_INK[clampi(level - 1, 0, WORKSHOP_RANK_INK.size() - 1)]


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
	# 全屏容器本身不接鼠标：否则它（默认 STOP）会盖住主场景顶栏的四个导航页签和「菜单 Esc」，
	# 在委托板 / 驻地工坊页时真实鼠标点击切不回其它页（页内按钮/面板是它的子节点，照常响应）。
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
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


## 委托板搪瓷框：1px 折边暗线，选中时左侧 3px 琥珀压印；悬停/按下分色，整数像素。
static func _enamel_box(selected: bool, hover: bool, pressed: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PixelUI.with_alpha(PixelUI.ENAMEL_AMBER, 0.16 if pressed else (0.08 if hover else 0.0))
	s.border_color = PixelUI.ENAMEL_AMBER if selected else PixelUI.ENAMEL_EDGE
	s.set_border_width_all(1)
	if selected:
		s.border_width_left = 3
	return s


func _style_category_button(btn: Button, selected: bool) -> void:
	btn.add_theme_stylebox_override("normal", _enamel_box(selected, false, false))
	btn.add_theme_stylebox_override("hover", _enamel_box(selected, true, false))
	btn.add_theme_stylebox_override("pressed", _enamel_box(selected, true, true))
	if selected:
		btn.add_theme_color_override("font_color", PixelUI.ENAMEL_AMBER)
		btn.add_theme_color_override("font_hover_color", PixelUI.ENAMEL_AMBER)
		btn.add_theme_color_override("font_pressed_color", PixelUI.ENAMEL_PAPER)


func _tasks() -> void:
	_label(_body, "委托板", Rect2(32, 100, 300, 45), 30)
	var categories := ["主线", "支线", "委托"]
	for i: int in range(categories.size()):
		var kind: String = categories[i]
		var cat_btn := _button(_body, kind, Rect2(32 + i * 128, 160, 116, 40),
			_choose_category.bind(kind))
		_style_category_button(cat_btn, kind == _category)
		_category_buttons[kind] = cat_btn
	var tasks := QuestLibrary.all_tasks()
	_label(_body, "完成记录  %02d / %02d" % [_base.claimed.size(), tasks.size()],
		Rect2(1000, 164, 245, 30), 13, PixelUI.TEXT_MUTE)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(32, 222)
	scroll.size = Vector2(396, 428)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_body.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	scroll.add_child(stack)
	var row := 0
	for task: Dictionary in tasks:
		if task.kind != _category:
			continue
		var id: String = task.id
		var card := Panel.new()
		card.custom_minimum_size = Vector2(378, 116)
		stack.add_child(card)
		_label(card, "%s  /  %s" % [task.department, _base.status(id)],
			Rect2(18, 12, 340, 24), 13, PixelUI.TEXT_MUTE)
		var caption := _label(card, task.title, Rect2(18, 39, 342, 32), 22)
		caption.max_lines_visible = 1
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_label(card, "%d 信用    /    %d / %d" % [task.reward,
			_base.progress.get(id, 0), task.target], Rect2(18, 78, 340, 24), 15,
			PixelUI.ENAMEL_AMBER)
		var hit := _button(card, "", Rect2(0, 0, 378, 116), _choose_task.bind(id))
		hit.tooltip_text = task.objective
		var selected := id == _selected
		hit.add_theme_stylebox_override("normal", _enamel_box(selected, false, false))
		hit.add_theme_stylebox_override("hover", _enamel_box(selected, true, false))
		hit.add_theme_stylebox_override("pressed", _enamel_box(selected, true, true))
		_task_buttons[id] = hit
		if selected:
			scroll.ensure_control_visible.call_deferred(hit)
		row += 1
	var def := OperationsCatalog.task(_selected)
	if def.is_empty():
		return
	var detail := _panel(Rect2(434, 222, 814, 428))
	_label(detail, "%s  /  %s档案" % [def.department, def.kind],
		Rect2(32, 24, 500, 28), 13, PixelUI.ENAMEL_PAPER)
	var heading := _label(detail, def.title, Rect2(32, 66, 720, 48), 22)
	heading.max_lines_visible = 1
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.tooltip_text = def.title
	heading.mouse_filter = Control.MOUSE_FILTER_PASS
	var story := _label(detail, def.brief, Rect2(32, 124, 728, 74), 15, PixelUI.TEXT_SUB)
	story.max_lines_visible = 3
	story.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	story.tooltip_text = def.brief
	story.mouse_filter = Control.MOUSE_FILTER_PASS
	var status := _base.status(_selected)
	var objective := QuestLibrary.objective(def, int(_base.progress.get(_selected, 0)))
	if status == "未解锁":
		var missing := PackedStringArray()
		for prior: String in NarrativePack.dependencies(def):
			if prior not in _base.claimed:
				missing.append(str(OperationsCatalog.task(prior).get("title", "缺失的工作票")))
		objective = "尚需交差：" + "、".join(missing)
	var goal := _label(detail, objective, Rect2(32, 204, 730, 50), 15)
	goal.max_lines_visible = 2
	goal.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	goal.tooltip_text = objective
	goal.mouse_filter = Control.MOUSE_FILTER_PASS
	var progress := ProgressBar.new()
	progress.position = Vector2(32, 266)
	progress.size = Vector2(610, 6)
	progress.show_percentage = false
	progress.max_value = int(def.target)
	progress.value = int(_base.progress.get(_selected, 0))
	detail.add_child(progress)
	_label(detail, "%d / %d" % [progress.value, def.target], Rect2(660, 247, 110, 30),
		15, PixelUI.ENAMEL_PAPER)
	_label(detail, "报酬  %d 信用" % def.reward,
		Rect2(32, 316, 360, 34), 15, PixelUI.ENAMEL_AMBER)
	var action := ""
	var button_text := status
	match status:
		"可接取":
			if String(def.get("kind", "")) == "主线":
				# 用户裁定：主要任务由局外大厅的电话来电接取；委托板只承担进度追踪 / 撤离指标与领奖双轨。
				action = ""
				button_text = "由大厅电话接取"
			else:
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
		if String(def.get("kind", "")) == "主线" and status == "可接取":
			button.tooltip_text = "主线工作由大厅电话来电派活；也可按 C 在通讯录里联系马站长主动询问。"
	if _base.tracked == _selected:
		_label(detail, "正在追踪", Rect2(600, 24, 180, 28), 13, PixelUI.ENAMEL_PAPER)


func focus_task(id: String) -> void:
	var task := OperationsCatalog.task(id)
	if task.is_empty():
		return
	_category = task.kind
	_choose_task(id)
	if _task_buttons.has(id):
		_task_buttons[id].grab_focus.call_deferred()


func _choose_category(category: String) -> void:
	_category = category
	for task: Dictionary in QuestLibrary.all_tasks():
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
	_label(_body, "驻地工坊", Rect2(32, 100, 250, 45), 30)
	_label(_body, "升级后下一次出击生效", Rect2(34, 157, 500, 30), 14, PixelUI.TEXT_SUB)
	# 4 张卡并排（库房 / 体能房 / 供能台 / 保险库）：宽 292、间距 16 → 32 + 4×292 + 3×16 = 1248 对齐右侧
	for i: int in range(OperationsCatalog.FACILITIES.size()):
		var def: Dictionary = OperationsCatalog.FACILITIES[i]
		var id: String = def.id
		var level := int(_base.levels[id])
		var card := _panel(Rect2(32 + i * 308, 211, 292, 439))
		# 1993 矿区不用 STORAGE 等现代英文代号；改用中文名 + 右上角铜印序号。
		# 不动 OperationsCatalog.FACILITIES 的 code 字段（Notion 数值表同步的可编辑列）。
		_label(card, def.title, Rect2(20, 16, 160, 24), 12, PixelUI.TEXT_SUB)
		var serial := _label(card, "%02d" % (i + 1), Rect2(232, 14, 40, 24), 14, PixelUI.ENAMEL_COPPER)
		serial.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var diagram := FacilitySchematic.new()
		diagram.kind = i
		diagram.level = level
		diagram.position = Vector2(24, 54)
		diagram.size = Vector2(244, 112)
		diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(diagram)
		_label(card, def.title, Rect2(20, 182, 160, 34), 22)
		# 等级文字保持「绿阶/蓝阶/紫阶/金阶」（测试与 Notion 契约），字色走搪瓷呈现层四阶。
		var rank := _label(card, OperationsCatalog.rank_name(level), Rect2(182, 188, 90, 26), 14,
			_workshop_rank_ink(level))
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label(card, OperationsCatalog.effect(id, level), Rect2(20, 240, 252, 26),
			15, PixelUI.ENAMEL_PAPER)
		var full := level >= OperationsCatalog.MAX_LEVEL
		_label(card, "已达上限" if full else "下一阶 %s：%s" % [OperationsCatalog.rank_name(level + 1), OperationsCatalog.effect(id, level + 1)],
			Rect2(20, 276, 252, 48), 13, PixelUI.TEXT_SUB)
		var cost := _base.upgrade_cost(id)
		var available := not full and _base.credits >= cost
		var text := "已满级" if full else "升级设施    %d 信用" % cost
		if not full and not available:
			text = "信用不足    %d / %d" % [_base.credits, cost]
		# 四张卡同屏全部用普通搪瓷按钮，避免四个 Action 橙块并列抢焦点。
		var button := _button(card, text, Rect2(20, 378, 252, 44),
			action_requested.emit.bind("upgrade", id))
		if available:
			button.add_theme_color_override("font_color", PixelUI.ENAMEL_AMBER)
		button.disabled = not available
		if button.disabled:
			button.tooltip_text = "设施已满级" if full else "信用不足：需要 %d，当前 %d" % [cost, _base.credits]


class FacilitySchematic extends Control:
	var kind := 0
	var level := 1

	## 搪瓷铭牌浮雕框：1px 暗面外沿 + 1px 锡光内沿 + 左上 1px 灯纸高光，全整数像素。
	func _frame(r: Rect2, base: Color = PixelUI.ENAMEL_TIN) -> void:
		draw_rect(r, PixelUI.ENAMEL_EDGE, false, 1)
		draw_rect(r.grow(-1), base, false, 1)
		draw_rect(Rect2(r.position, Vector2(r.size.x - 1.0, 1.0)), PixelUI.ENAMEL_PAPER)
		draw_rect(Rect2(r.position, Vector2(1.0, r.size.y - 1.0)), PixelUI.ENAMEL_PAPER)

	func _draw() -> void:
		var ink: Color = PixelUI.ENAMEL_TIN
		var cx: float = size.x * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), PixelUI.ENAMEL_DEEP)
		# 16px 间距 1×1 点阵：替代终端蓝图的实线网格。
		var grid_ink := PixelUI.with_alpha(PixelUI.ENAMEL_EDGE, 0.20)
		for x: int in range(8, int(size.x), 16):
			for y: int in range(8, int(size.y), 16):
				draw_rect(Rect2(x, y, 1, 1), grid_ink)
		match kind:
			0:
				for x: int in range(3):
					for y: int in range(2):
						var r := Rect2(cx - 67 + x * 46, 22 + y * 32, 38, 26)
						_frame(r)
						draw_rect(Rect2(r.position + Vector2(12, 6), Vector2(14, 1)), ink)
			1:
				var bar := Rect2(cx - 60, 52, 124, 4)
				draw_rect(bar, ink)
				draw_rect(Rect2(bar.position, Vector2(bar.size.x, 1)), PixelUI.ENAMEL_PAPER)
				draw_rect(Rect2(bar.position.x, bar.position.y + 3.0, bar.size.x, 1), PixelUI.ENAMEL_EDGE)
				for x: int in [cx - 60, cx - 46, cx + 48, cx + 62]:
					_frame(Rect2(x, 30, 8, 48))
			2:
				_frame(Rect2(cx - 48, 26, 100, 56))
				var plug := Rect2(cx + 52, 43, 8, 22)
				draw_rect(plug, ink)
				draw_rect(Rect2(plug.position, Vector2(plug.size.x, 1)), PixelUI.ENAMEL_PAPER)
				for j: int in range(level):
					PixelUI.bevel_fill(self, Vector2.ZERO, 1.0, int(cx - 40 + j * 22), 34, 16, 40,
						PixelUI.ENAMEL_GLINT, PixelUI.ENAMEL_RAIN, PixelUI.ENAMEL_EDGE, PixelUI.ENAMEL_GLINT)
			3:
				# 保险库：按当前规格画出 1×2 / 2×2 / 2×3 / 3×3 的安全箱格阵
				var sz: Vector2i = VaultCatalog.size_of(level)
				var cell: float = 16.0
				var gap: float = 4.0
				var total_w: float = sz.x * cell + (sz.x - 1) * gap
				var total_h: float = sz.y * cell + (sz.y - 1) * gap
				var ox: float = cx - total_w * 0.5
				var oy: float = 28.0 + (56.0 - total_h) * 0.5
				for yy: int in range(sz.y):
					for xx: int in range(sz.x):
						_frame(Rect2(ox + xx * (cell + gap), oy + yy * (cell + gap), cell, cell))
		# 底部等级条：呈现层搪瓷四阶，未达到的档位留空槽
		for j: int in range(OperationsCatalog.MAX_LEVEL):
			var pip: Color = OperationsPanel._workshop_rank_ink(j + 1) if j < level else PixelUI.SOCKET
			draw_rect(Rect2(12 + j * 13, 92, 8, 4), pip)
		# 左上角 8×8 朱砂方印：与大厅物件角标同一语法
		draw_rect(Rect2(12, 10, 8, 8), PixelUI.ENAMEL_SEAL)
		draw_rect(Rect2(12, 10, 2, 1), PixelUI.ENAMEL_PAPER)
