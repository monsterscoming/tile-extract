extends Control
## 大厅内独立关卡工作台。始终编辑副本，存盘后才通知大厅重新选图。
signal saved(title: String)
const TOOLS := ["#","b","o","p","v","^","<",">","B","O","P","1","2","3","spawn","exit","melee","crossbow","warden","white","green","blue","purple","gold","med","power","spike","teeth","vent","arc","zone","erase"]
const LABELS := ["墙体","蓝剑","橙锤","紫弩","引力下","引力上","引力左","引力右","污·蓝","污·橙","污·紫","门·蓝","门·橙","门·紫","出生","撤离","近战","弩手","守望者","白箱","绿箱","蓝箱","紫箱","金箱","医疗站","蓄能站","电网","地刺 3","蒸汽 4","线圈 2","区域名","擦除"]
const COLORS := {"#":"383830","b":"273f46","o":"583821","p":"443147","v":"1d4650","^":"1d4650","<":"1d4650",">":"1d4650","B":"4e2733","O":"5c3222","P":"55304a","1":"1c4a55","2":"1c4a55","3":"1c4a55"}
const ART := preload("res://assets/art/field.tres")
var library: Array[RaidRoom] = []
var built_count := 0
var initial: RaidRoom
var draft: RaidRoom
var source_name := ""
var pick := OptionButton.new()
var title := LineEdit.new()
var zone := LineEdit.new()
var width_edit := SpinBox.new()
var height_edit := SpinBox.new()
var turns := SpinBox.new()
var extract := SpinBox.new()
var board := Control.new()
var scroll := ScrollContainer.new()
var status := Label.new()
var cursor := Label.new()
var pen := "#"
var pitch := 18
var undo: Array[RaidRoom] = []
var redo: Array[RaidRoom] = []
var dirty := false
var buttons: Array[Button] = []
var stroke := false
var previous := RaidRoom.OFF
var erasing := false
var pending := Callable()
var confirm := ConfirmationDialog.new()


func setup(rooms: Array[RaidRoom], count: int, current: RaidRoom) -> void:
	library = rooms.duplicate()
	built_count = count
	initial = current


func _place(node: Control, x: int, y: int, w: int, h: int) -> void:
	add_child(node)
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)


func _label(text: String, x: int, y: int, w: int, h := 32) -> Label:
	var node := Label.new()
	node.text = text
	_place(node,x,y,w,h)
	return node


func _button(text: String, x: int, y: int, w: int, callback: Callable, h: int = 38) -> Button:
	var node := Button.new()
	node.text = text
	node.pressed.connect(callback)
	_place(node,x,y,w,h)
	return node


func _number(node: SpinBox, x: int, y: int, low: int, high: int, start: int) -> void:
	node.min_value = low
	node.max_value = high
	node.value = start
	_place(node,x,y,102,36)


func _ready() -> void:
	theme = preload("res://assets/art/field_theme.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = PixelUI.PANEL_BG
	_place(bg,0,0,1280,720)
	_label("关卡编辑器   /   06",24,16,224,40).theme_type_variation = &"Section"
	_place(pick,241,17,216,40)
	for i: int in range(library.size()):
		if library[i] != null:
			pick.add_item(library[i].title, i)
			if library[i] == initial:
				pick.select(pick.item_count - 1)
	_button("载入",466,17,85,_open_selected)
	_button("撤销",574,17,86,_history.bind(false))
	_button("重做",672,17,86,_history.bind(true))
	_button("校验",770,17,86,_validate)
	_button("导出资源",870,17,125,_export)
	_button("保存并选用",1008,17,144,_save).theme_type_variation = &"Action"
	_button("返回",1166,17,92,_close)
	_label("名称",24,77,53)
	title.max_length = 18
	_place(title,76,74,223,39)
	_label("回合",318,77,52)
	_number(turns,374,74,4,3000,100)
	_label("撤离拍数",495,77,83)
	_number(extract,584,74,1,10,3)
	_label("缩放",710,77,54)
	var zoom := HSlider.new()
	zoom.min_value = 10
	zoom.max_value = 48
	zoom.step = 2
	zoom.value = pitch
	_place(zoom,768,77,160,32)
	zoom.value_changed.connect(func(v: float) -> void:
		pitch = int(v)
		_layout()
	)
	_label("新图尺寸",958,77,90)
	_number(width_edit,1048,74,8,128,28)
	_number(height_edit,1156,74,6,96,18)
	var mat := ColorRect.new()
	mat.color = PixelUI.OUTLINE
	_place(mat,20,132,913,502)
	_place(scroll,24,136,905,494)
	scroll.add_child(board)
	board.mouse_default_cursor_shape = Control.CURSOR_CROSS
	board.draw.connect(_draw_grid)
	board.gui_input.connect(_canvas_input)
	_label("布局画笔",958,137,112)
	_button("新建空图",1100,132,157,_new_requested)
	# 工具按钮 4 列 × 8 行（32 个工具：墙 / 色块 / 引力墙 / 污染块 / 传送门块 / 点位 / 区域 / 擦除）
	for i: int in range(TOOLS.size()):
		var btn := _button(LABELS[i], 956 + (i % 4)*77, 172 + floori(i / 4.0)*34, 72, _choose.bind(i), 32)
		buttons.append(btn)
	zone.placeholder_text = "分区名称"
	zone.max_length = 12
	_place(zone,1060,504,197,38)
	var help := _label("左键连续绘制，右键清除点位、墙或特殊块。\n引力墙 v↓ ^↑ <← >→ 吸彩块（范围 10 格）。\n污·蓝/橙/紫（B O P）：消掉不给能量并挂滞重。\n门·蓝/橙/紫（1 2 3）：消掉开门，按行序两两成对。\n地刺每 3 拍，蒸汽每 4 拍，线圈每 2 拍。\n标记区中心可自定义探索区域。",958,548,304,96)
	help.theme_type_variation = &"Caption"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(status,24,649,900,53)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(cursor,953,650,306,48)
	add_child(confirm)
	confirm.title = "关卡编辑器"
	confirm.confirmed.connect(_confirmed)
	confirm.canceled.connect(func() -> void: pending = Callable())
	_choose(0)
	if initial == null:
		_new()
	else:
		_load(initial)
	title.text_changed.connect(func(_s: String) -> void: dirty = true)
	turns.value_changed.connect(func(_n: float) -> void: dirty = true)
	extract.value_changed.connect(func(_n: float) -> void: dirty = true)


func _choose(i: int) -> void:
	pen = TOOLS[i]
	for j: int in range(buttons.size()):
		buttons[j].theme_type_variation = &"Action" if j == i else &""


func _ask(action: Callable) -> void:
	if not dirty:
		action.call()
		return
	pending = action
	confirm.dialog_text = "当前地图还有未保存的修改。确定放弃吗？"
	confirm.popup_centered()


func _confirmed() -> void:
	var action := pending
	pending = Callable()
	if action.is_valid():
		action.call()


func _close() -> void:
	_ask(func() -> void: UIManager.pop_panel())


func _open_selected() -> void:
	if pick.selected >= 0:
		_ask(_load.bind(library[pick.get_selected_id()]))


func _new_requested() -> void:
	_ask(_new)


func _new() -> void:
	var room := RaidRoom.new()
	var w := int(width_edit.value)
	var h := int(height_edit.value)
	room.title = "未命名区段"
	room.brief = "自制探索区"
	room.spawn = Vector2i(1,h-2)
	room.exit_cell = Vector2i(w-2,1)
	room.cache_cell = RaidRoom.OFF
	room.melee = RaidRoom.OFF
	room.crossbow = RaidRoom.OFF
	room.turn_limit = 3*(w+h)
	var lines := PackedStringArray()
	for y: int in range(h):
		var line := ""
		for x: int in range(w):
			line += "#" if x == 0 or y == 0 or x == w-1 or y == h-1 else "bop"[(x + 2*y + floori(x / 4.0) + floori(y / 3.0)) % 3]
		lines.append(line)
	lines[h-3] = "#bbb" + lines[h-3].substr(4)
	room.terrain = "\n".join(lines)
	_load(room)
	dirty = true


func _load(room: RaidRoom) -> void:
	draft = room.duplicate(true) as RaidRoom
	draft.points = room.features()
	draft.cache_cell = RaidRoom.OFF
	draft.melee = RaidRoom.OFF
	draft.crossbow = RaidRoom.OFF
	var index := library.find(room)
	source_name = room.title if index >= built_count else ""
	title.text = room.title + (" 副本" if index >= 0 and index < built_count else "")
	turns.value = room.turn_limit
	extract.value = room.exit_turns
	undo.clear()
	redo.clear()
	dirty = false
	scroll.scroll_horizontal = 0
	scroll.scroll_vertical = 0
	_layout()
	_validate()


func _layout() -> void:
	var rows := draft.rows()
	board.custom_minimum_size = Vector2(rows[0].length(), rows.size()) * pitch
	board.queue_redraw()


func _history(forward: bool) -> void:
	var src := redo if forward else undo
	var dst := undo if forward else redo
	if src.is_empty():
		return
	dst.append(draft)
	draft = src.pop_back() as RaidRoom
	dirty = true
	_layout()
	_validate()


func _input(event: InputEvent) -> void:
	if UIManager.get_top() != self or confirm.visible:
		return
	if event is InputEventMouseButton and not event.pressed and stroke and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		stroke = false
		_validate()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close()
		elif event.ctrl_pressed and event.keycode == KEY_S:
			get_viewport().set_input_as_handled()
			_save()
		elif event.ctrl_pressed and event.keycode in [KEY_Z, KEY_Y] and not get_viewport().gui_get_focus_owner() is LineEdit:
			get_viewport().set_input_as_handled()
			_history(event.shift_pressed or event.keycode == KEY_Y)


func _canvas_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var c := Vector2i((event.position / pitch).floor())
	var lines := draft.rows()
	if c.y < 0 or c.y >= lines.size() or c.x < 0 or c.x >= lines[c.y].length():
		return
	cursor.text = "X %d    Y %d     /     %s" % [c.x, c.y, draft.regions.get(c,draft.points.get(c,lines[c.y][c.x]))]
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		board.focus_mode = Control.FOCUS_CLICK
		board.grab_focus()
		stroke = true
		erasing = event.button_index == MOUSE_BUTTON_RIGHT
		previous = RaidRoom.OFF
		undo.append(draft.duplicate(true) as RaidRoom)
		if undo.size() > 60:
			undo.pop_front()
		redo.clear()
	if not stroke or c == previous:
		return
	var tool := "erase" if erasing else pen
	var steps := 1
	if previous != RaidRoom.OFF and (tool in COLORS or tool == "erase"):
		steps = maxi(absi(c.x - previous.x), absi(c.y - previous.y))
	for i: int in range(1,steps+1):
		var cell := Vector2i(Vector2(previous).lerp(Vector2(c), float(i) / steps).round())
		_paint(cell, tool, lines)
	previous = c
	draft.terrain = "\n".join(lines)
	dirty = true
	board.queue_redraw()


func _paint(c: Vector2i, tool: String, lines: PackedStringArray) -> void:
	var tile := lines[c.y][c.x]
	if tool == "erase":
		draft.points.erase(c)
		draft.regions.erase(c)
		if RaidRoom.is_wall_symbol(tile) or RaidRoom.PENALTY_SYMBOLS.contains(tile) or RaidRoom.PORTAL_SYMBOLS.contains(tile):
			tile = "b"
	elif tool == "zone":
		if not zone.text.strip_edges().is_empty():
			draft.regions[c] = zone.text.strip_edges()
	elif tool in COLORS:
		var blocking: bool = tool == "#" or RaidRoom.GRAVITY.has(tool) or RaidRoom.PENALTY_SYMBOLS.contains(tool) or RaidRoom.PORTAL_SYMBOLS.contains(tool)
		if blocking:
			if c in [draft.spawn, draft.exit_cell]:
				return
			draft.points.erase(c)
		tile = tool
	elif not RaidRoom.is_wall_symbol(tile) and c not in [draft.spawn,draft.exit_cell]:
		if tool in ["spawn", "exit"]:
			draft.points.erase(c)
			draft.set("spawn" if tool == "spawn" else "exit_cell", c)
		else:
			draft.points[c] = tool
	lines[c.y] = lines[c.y].left(c.x) + tile + lines[c.y].substr(c.x + 1)


func _draw_grid() -> void:
	if draft == null:
		return
	var rows := draft.rows()
	var all := draft.points.duplicate()
	all[draft.spawn] = "runner"
	all[draft.exit_cell] = "exit"
	for y: int in range(rows.size()):
		for x: int in range(rows[y].length()):
			var c := Vector2i(x,y)
			var rect := Rect2(Vector2(c)*pitch, Vector2.ONE*(pitch-1))
			var tile := rows[y][x]
			board.draw_rect(rect, Color(COLORS[tile]))
			var kind: String = all.get(c, "wall" if RaidRoom.is_wall_symbol(tile) else "")
			if not kind.is_empty():
				var icon := ART.get(kind) as Texture2D if kind in ART else ART.chest
				if icon != null:
					board.draw_texture_rect(icon, rect, false)
				if kind in ["white","green","blue","purple","gold"]:
					if ART.chest != null:
						board.draw_texture_rect(ART.chest, rect, false)
					board.draw_rect(rect, LootCatalog.tier_color(kind), false, 2)
				if RaidRoom.GRAVITY.has(tile) and pitch >= 14:
					# 引力墙方向符改用与局内棋盘同源的 7×7 像素箭头（PixelUI.draw_gravity_arrow），不再用 Unicode 字形。
					var unit: float = float(maxi(1, int(pitch / 10.0)))
					var arrow_size: float = 7.0 * unit
					var arrow_origin: Vector2 = rect.position + Vector2(floor((rect.size.x - arrow_size) * 0.5), floor((rect.size.y - arrow_size) * 0.5))
					PixelUI.draw_gravity_arrow(board, arrow_origin, unit, 0, 0, tile)
			elif pitch >= 24 and tile in ["b","o","p","B","O","P","1","2","3"]:
				var symbol := ART.get(BattleCatalog.tile_color_for(tile)) as Texture2D
				if symbol != null:
					board.draw_texture_rect(symbol, rect, false)
			if RaidRoom.PENALTY_SYMBOLS.contains(tile):
				# 污染块：暗红内框 + 「!」（与局内棋盘同一套辨识：形状 + 文字）
				board.draw_rect(rect.grow(-2), Color(1.0, 0.36, 0.22, 0.95), false, 2)
				if pitch >= 16:
					board.draw_string(get_theme_default_font(), rect.position + Vector2(2, pitch * 0.72), "!", HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, clampi(int(pitch * 0.62), 8, 16), Color(1.0, 0.55, 0.35))
			elif RaidRoom.PORTAL_SYMBOLS.contains(tile):
				# 门色块：断开四段的青色圆环（未打开的门）
				var pcenter: Vector2 = rect.position + rect.size * 0.5
				board.draw_arc(pcenter, rect.size.x * 0.36, 0.0, TAU, 16, Color(0.55, 0.92, 1.0, 0.95), 2.0)
			if draft.regions.has(c):
				board.draw_rect(rect, Color.GOLD, false, 2)


func _validate() -> bool:
	draft.title = title.text.strip_edges()
	draft.turn_limit = int(turns.value)
	draft.exit_turns = int(extract.value)
	var problem := draft.problem()
	if draft.title.is_empty():
		problem = "请填写地图名称。"
	var rows := draft.rows()
	status.modulate = PixelUI.GOLD_HI if problem.is_empty() else PixelUI.HP_CRIT_BASE
	status.text = "%d × %d    /    %d 个点位    /    %s" % [rows[0].length(), rows.size(), draft.points.size(), "路径与点位校验通过" if problem.is_empty() else problem]
	return problem.is_empty()


func _save() -> void:
	if not _validate():
		return
	for room: RaidRoom in library:
		if room != null and room.title == draft.title and source_name != draft.title:
			status.text = "已有同名地图。请换名保存，或先载入那张自制图。"
			return
	var result := RoomLibrary.store(draft)
	if result != OK:
		status.text = "保存失败：" + error_string(result)
		return
	dirty = false
	saved.emit(draft.title)
	UIManager.pop_panel()


func _export() -> void:
	if not _validate():
		return
	var folder := "user://exports/"
	var path := folder + draft.title.validate_filename() + "_" + str(Time.get_ticks_msec()) + ".tres"
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error == OK:
		error = ResourceSaver.save(draft,path)
	status.text = "导出到 " + ProjectSettings.globalize_path(path) if error == OK else error_string(error)
