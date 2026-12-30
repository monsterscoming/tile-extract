extends Control
## 1280×720 工单版面。输入框、下拉框只发意图；业务字典不存放在控件内。
signal action(key: String)
signal edited(key: String, value: String)
signal picked(key: String, value: String)
signal editing_ended

const Board := preload("res://scenes/ui/quest_board.gd")
const DESIGN := Vector2(1280, 720)
const GOALS := {
	"extract": "成功撤离", "talk": "与拾荒客交谈", "collect": "拾取任务道具",
	"visit": "进入副本并返回", "search": "搜完指定容器",
}
const TOOLS := [
	"mark", "hide", "restore", "scavenger", "item", "portal",
	"white", "green", "blue", "purple", "gold", "med", "power", "spike", "teeth",
	"vent", "arc", "melee", "crossbow", "warden",
]

var buttons := {}
var fields := {}
var lists := {}
var pens := {}
var pen := "mark"
var board := Board.new()
var scroll := ScrollContainer.new()
var zoom := HSlider.new()
var item := LineEdit.new()
var brief := TextEdit.new()
var state: Label
var counter: Label
var marker: Label
var cursor: Label
var status: Label
var instruction: Label
var _refreshing := false


func _ready() -> void:
	size = DESIGN
	_bar()
	_details()
	_stages()
	_palette()
	_rect(16, 658, 1248, 48, PixelUI.PANEL_TOP)
	status = _label("", 30, 659, 930, 46)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("Ctrl+S 保存    Ctrl+Z 撤销    Esc 返回", 982, 662, 276, 40, &"Caption")


func _bar() -> void:
	_rect(0, 0, 1280, 62, PixelUI.PANEL_TOP)
	_rect(16, 13, 4, 36, PixelUI.GOLD)
	_label("任务工坊", 32, 10, 132, 42, &"Title")
	_list("source", 158, 11, 266)
	_button("load", "载入", 432, 11, 80)
	_button("copy", "复制模板", 520, 11, 108)
	_button("new", "新建", 636, 11, 72)
	_button("bundle", "叙事互通", 716, 11, 104).tooltip_text = "从叙事工坊导入游戏包，或导出本机地图目录"
	_button("undo", "撤销", 828, 11, 68)
	_button("redo", "重做", 904, 11, 68)
	_button("validate", "校验", 980, 11, 68)
	_button("save", "保存工单", 1056, 11, 110).theme_type_variation = &"Action"
	_button("close", "返回", 1174, 11, 90)


func _details() -> void:
	_rect(16, 74, 310, 572, PixelUI.PANEL_TOP)
	_label("01   工单信息", 32, 82, 134, 34, &"PanelTitle")
	state = _label("", 166, 82, 144, 34, &"Accent")
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("编号", 32, 124, 52, 36)
	_field("id", "小写字母、数字、下划线", 88, 124, 222)
	_label("名称", 32, 170, 52, 36)
	_field("title", "给任务起个名字", 88, 170, 222)
	_list("kind", 32, 216, 105)
	for kind: String in ["支线", "委托"]:
		option("kind", kind, kind)
	_field("department", "发布部门", 145, 216, 165)
	_label("前置任务", 32, 262, 72, 38)
	_list("requires", 110, 262, 200)
	_label("信用报酬", 32, 310, 72, 36)
	_field("reward", "整数", 110, 310, 200)
	_label("委托叙述", 32, 356, 278, 28, &"Accent")
	brief.placeholder_text = "谁发来的工单？需要带回什么？"
	brief.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	brief.text_changed.connect(_on_brief)
	brief.focus_exited.connect(_end_edit)
	_place(brief, 32, 390, 278, 127)
	_label("委托板总目标", 32, 526, 278, 28, &"Accent")
	_field("objective", "用一句话概括整张工单", 32, 560, 278)
	_label("每次成功撤离最多推进一个阶段。", 32, 603, 278, 34, &"Caption")


func _stages() -> void:
	_rect(338, 74, 594, 572, PixelUI.PANEL_TOP)
	counter = _label("", 354, 82, 208, 36, &"PanelTitle")
	_button("add", "新增", 592, 82, 76)
	_button("remove", "删除", 674, 82, 76)
	_button("up", "上移", 756, 82, 76)
	_button("down", "下移", 838, 82, 78)
	_list("stage", 354, 130, 272)
	_list("map", 634, 130, 282)
	_list("goal", 354, 178, 200)
	_field("step", "阶段目标说明", 562, 178, 354)
	_rect(354, 228, 562, 318, PixelUI.OUTLINE)
	_place(scroll, 354, 228, 562, 318)
	var center := CenterContainer.new()
	center.size_flags_horizontal = SIZE_EXPAND_FILL
	center.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(center)
	center.add_child(board)
	board.inspected.connect(_inspect)
	marker = _label("", 354, 552, 231, 38, &"Accent")
	_label("缩放", 592, 552, 46, 38, &"Caption")
	zoom.min_value = 3
	zoom.max_value = 56
	zoom.step = 1
	zoom.value_changed.connect(_zoom_changed)
	_place(zoom, 638, 552, 184, 38)
	_button("fit", "全图", 838, 552, 78)
	cursor = _label("", 354, 599, 562, 34, &"Caption")
	_inspect("")


func _palette() -> void:
	_rect(944, 74, 320, 572, PixelUI.PANEL_TOP)
	_label("03   点位布置", 960, 82, 288, 34, &"PanelTitle")
	for index: int in range(TOOLS.size()):
		var key: String = TOOLS[index]
		var btn := Button.new()
		btn.text = Board.NAMES[key]
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(_choose.bind(key))
		pens[key] = btn
		var x := 960 + index % 3 * 98
		var y := 123 + floori(index / 3.0) * 42
		_place(btn, x, y, 92, 38)
	_label("道具", 960, 418, 46, 36)
	item.placeholder_text = "剧情道具中文名"
	item.focus_entered.connect(_choose.bind("item"))
	_place(item, 1012, 418, 236, 36)
	_label("副本", 960, 459, 46, 38)
	_list("portal", 1012, 459, 236)
	_label("台词", 960, 502, 46, 36)
	_field("line", "交谈开场白（选填）", 1012, 502, 236)
	fields.line.max_length = 60
	instruction = _label("", 960, 541, 288, 49, &"Accent")
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("金框 目标      青框 新增      红线 屏蔽", 960, 588, 288, 24, &"Caption")
	_label("左键使用画笔，右键逐层复原。", 960, 612, 288, 24, &"Caption")
	choose("mark")


func _place(node: Control, x: int, y: int, w: int, h: int) -> void:
	add_child(node)
	node.position = Vector2(x, y)
	node.size = Vector2(w, h)


func _rect(x: int, y: int, w: int, h: int, color: Color) -> void:
	var node := ColorRect.new()
	node.color = color
	node.mouse_filter = MOUSE_FILTER_IGNORE
	_place(node, x, y, w, h)


func _label(text: String, x: int, y: int, w: int, h: int, style := &"") -> Label:
	var node := Label.new()
	node.text = text
	node.theme_type_variation = style
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.clip_text = true
	node.mouse_filter = MOUSE_FILTER_IGNORE
	_place(node, x, y, w, h)
	return node


func _button(key: String, text: String, x: int, y: int, w: int) -> Button:
	var node := Button.new()
	node.text = text
	node.pressed.connect(_send.bind(key))
	buttons[key] = node
	_place(node, x, y, w, 40)
	return node


func _send(key: String) -> void:
	action.emit(key)


func _field(key: String, hint: String, x: int, y: int, w: int) -> void:
	var node := LineEdit.new()
	node.placeholder_text = hint
	node.text_changed.connect(_on_text.bind(key))
	node.focus_exited.connect(_end_edit)
	fields[key] = node
	_place(node, x, y, w, 36)


func _end_edit() -> void:
	editing_ended.emit()


func _on_brief() -> void:
	_on_text(brief.text, "brief")


func _on_text(text: String, key: String) -> void:
	if not _refreshing:
		edited.emit(key, text)


func _list(key: String, x: int, y: int, w: int) -> void:
	var node := OptionButton.new()
	node.fit_to_longest_item = false
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.get_popup().max_size = Vector2i(640, 450)
	node.item_selected.connect(_on_pick.bind(key))
	lists[key] = node
	_place(node, x, y, w, 40)


func option(key: String, caption: String, value: String) -> void:
	var node: OptionButton = lists[key]
	node.add_item(caption)
	node.set_item_metadata(node.item_count - 1, value)
	node.get_popup().set_item_tooltip(node.item_count - 1, value)


func select(key: String, value: String) -> void:
	var node: OptionButton = lists[key]
	for i: int in range(node.item_count):
		if str(node.get_item_metadata(i)) == value:
			node.select(i)
			node.tooltip_text = node.get_item_text(i) + "  " + value
			return
	node.select(-1)
	node.tooltip_text = value


func selected(key: String) -> String:
	var node: OptionButton = lists[key]
	return str(node.get_selected_metadata()) if node.selected >= 0 else ""


func _on_pick(index: int, key: String) -> void:
	var node: OptionButton = lists[key]
	var value := str(node.get_item_metadata(index))
	node.tooltip_text = node.get_item_text(index) + "  " + value
	picked.emit(key, value)


func show_fields(draft: Dictionary, index: int, existing: bool) -> void:
	_refreshing = true
	var stage: Dictionary = draft.stages[index]
	for key: String in fields:
		var value := str(draft.get(key, ""))
		if key == "step":
			value = stage.objective
		elif key == "line":
			value = stage.get("line", "")
			fields.line.editable = stage.goal == "talk"
			fields.line.tooltip_text = "指定交谈目标的开场白，留空沿用原对话" if stage.goal == "talk" else "选择交谈目标后可填写"
		if fields[key].text != value:
			fields[key].text = value
	fields.id.editable = not existing
	fields.id.tooltip_text = "已保存的编号不能改，另存请复制模板。" if existing else "小写字母、数字、下划线"
	if brief.text != draft.brief:
		brief.text = draft.brief
	select("kind", draft.kind)
	select("requires", draft.requires)
	_refreshing = false


func _choose(key: String) -> void:
	choose(key)
	picked.emit("pen", key)


func choose(key: String) -> void:
	pen = key
	for tool: String in pens:
		var btn: Button = pens[tool]
		btn.theme_type_variation = &"Action" if tool == pen else &""
		btn.add_theme_font_size_override("font_size", 13 if tool == pen else 14)


func _inspect(text: String) -> void:
	cursor.text = text if not text.is_empty() else "悬停查看坐标和物件。大图可用滚动条移动。"


func fit() -> void:
	var px := board.fit_pitch(scroll.size - Vector2(2, 2))
	zoom.set_value_no_signal(px)
	board.set_pitch(px)
	scroll.scroll_horizontal = 0
	scroll.scroll_vertical = 0


func _zoom_changed(value: float) -> void:
	var center := Vector2(scroll.scroll_horizontal, scroll.scroll_vertical)
	center += scroll.size / 2.0 - board.position
	var scale_by := value / board.pitch
	board.set_pitch(int(value))
	_scroll_to.call_deferred(center * scale_by - scroll.size / 2.0, int(value))


func _scroll_to(offset: Vector2, pitch: int) -> void:
	# Board → CenterContainer → ScrollContainer 逐级更新最小尺寸后才有新的滚动范围。
	await get_tree().process_frame
	if pitch != board.pitch:
		return
	scroll.scroll_horizontal = maxi(0, roundi(offset.x))
	scroll.scroll_vertical = maxi(0, roundi(offset.y))


func notice(text: String, bad := false) -> void:
	status.text = text
	status.tooltip_text = text
	status.mouse_filter = MOUSE_FILTER_PASS
	status.add_theme_color_override("font_color", PixelUI.HP_CRIT_HI if bad else PixelUI.GOLD_HI)
