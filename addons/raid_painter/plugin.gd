@tool
extends EditorPlugin
## 在 Room 自身的 Inspector 中附加轻量画板。不接管 2D 画布的鼠标事件。

var _inspector: EditorInspectorPlugin


func _enter_tree() -> void:
	_inspector = RoomInspector.new(get_undo_redo())
	add_inspector_plugin(_inspector)


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
	_inspector = null


class RoomInspector extends EditorInspectorPlugin:
	var history: EditorUndoRedoManager

	func _init(manager: EditorUndoRedoManager) -> void:
		history = manager

	func _can_handle(object: Object) -> bool:
		return object is RaidRoom

	func _parse_begin(object: Object) -> void:
		var brush := Brush.new()
		brush.room = object as RaidRoom
		brush.history = history
		add_custom_control(brush)


class Brush extends VBoxContainer:
	const KEYS := ["b", "o", "p", "#", "v", "^", "<", ">", "B", "O", "P", "1", "2", "3", "~", "%", "L", "spawn", "exit_cell", "cache_cell", "melee", "crossbow"]
	const LABELS := ["蓝 · 阔剑", "橙 · 战锤", "紫 · 连弩", "墙", "引力 · 向下", "引力 · 向上", "引力 · 向左", "引力 · 向右", "污染 · 蓝", "污染 · 橙", "污染 · 紫", "门 · 蓝", "门 · 橙", "门 · 紫", "水域", "沼泽", "岩浆", "出生点", "撤离点", "物资箱", "近战兵", "弩手"]
	const MARKS := ["", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "我", "撤", "箱", "近", "弩"]
	const COLORS := {"b": Color("3779b1"), "o": Color("c27032"), "p": Color("8854ac"), "#": Color("253039"), "v": Color("1d4650"), "^": Color("1d4650"), "<": Color("1d4650"), ">": Color("1d4650"), "B": Color("7a3a49"), "O": Color("8a4a33"), "P": Color("7d456b"), "1": Color("2a6b7a"), "2": Color("2a6b7a"), "3": Color("2a6b7a"), "~": Color("1d4457"), "%": Color("3f5230"), "L": Color("7a2f1d")}
	const TERRAIN_TOOLS := 17
	var room: RaidRoom
	var history: EditorUndoRedoManager
	var select := OptionButton.new()
	var board := Control.new()
	var info := Label.new()
	var pitch := 16.0
	var zoom := HSlider.new()
	var zone := LineEdit.new()
	var scroll := ScrollContainer.new()
	const EXTRA_NAMES := ["追加近战", "追加弩手", "守望者", "普通箱", "军用箱", "精密箱", "加密箱", "首领箱", "医疗站", "蓄能站", "电网", "升降地刺 / 3", "蒸汽阀 / 4", "放电线圈 / 2", "拾荒客", "擦除附加点", "区域命名", "擦除区域名"]
	const SYMBOLS := ["近", "弩", "守", "白", "绿", "蓝", "紫", "金", "+", "能", "!", "刺", "汽", "电", "拾"]

	func _ready() -> void:
		var title := Label.new()
		title.text = "关卡画笔  /  选画笔后点击格子"
		add_child(title)
		for text: String in LABELS + EXTRA_NAMES:
			select.add_item(text)
		add_child(select)
		zone.placeholder_text = "区域名称，输入后点击地图"
		zone.visible = false
		add_child(zone)
		select.item_selected.connect(func(i: int) -> void: zone.visible = i == KEYS.size() + RaidRoom.EXTRAS.size() + 1)
		zoom.min_value = 10
		zoom.max_value = 36
		zoom.step = 2
		zoom.value = 20
		zoom.value_changed.connect(func(_v: float) -> void: _layout())
		add_child(zoom)
		scroll.custom_minimum_size.y = 290
		add_child(scroll)
		scroll.add_child(board)
		board.mouse_default_cursor_shape = Control.CURSOR_CROSS
		board.draw.connect(_draw_board)
		board.gui_input.connect(_paint)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(info)
		room.changed.connect(_layout)
		_layout()

	func _layout() -> void:
		var lines := room.rows()
		var columns := 1
		for line: String in lines:
			columns = maxi(columns, line.length())
		pitch = zoom.value
		board.custom_minimum_size = Vector2(mini(columns, 128), mini(lines.size(), 96)) * pitch
		var error := room.problem()
		info.text = error if not error.is_empty() else "%d × %d    /    Ctrl+Z 撤销，Ctrl+S 保存" % [columns, lines.size()]
		info.modulate = Color.SALMON if not error.is_empty() else Color.AQUAMARINE
		board.queue_redraw()

	func _draw_board() -> void:
		if pitch < 2.0:
			return
		var lines := room.rows()
		for y: int in range(mini(lines.size(), 96)):
			for x: int in range(mini(lines[y].length(), 128)):
				var cell := Vector2i(x, y)
				var rect := Rect2(Vector2(cell) * pitch, Vector2.ONE * pitch).grow(-0.8)
				var tile: String = lines[y][x]
				board.draw_rect(rect, COLORS.get(tile, Color.DARK_RED))
				if RaidRoom.GRAVITY.has(tile):
					var arrow: String = {"v": "↓", "^": "↑", "<": "←", ">": "→"}.get(tile, "")
					board.draw_string(get_theme_default_font(), rect.position + Vector2(0, pitch * 0.75), arrow, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, clampi(int(pitch * 0.65), 8, 19), Color(0.80, 0.98, 1.0))
				if RaidRoom.PENALTY_SYMBOLS.contains(tile):
					board.draw_rect(rect.grow(-1), Color(1.0, 0.36, 0.22, 0.95), false, 1.5)
					board.draw_string(get_theme_default_font(), rect.position + Vector2(0, pitch * 0.75), "!", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, clampi(int(pitch * 0.65), 8, 19), Color(1.0, 0.55, 0.35))
				elif RaidRoom.PORTAL_SYMBOLS.contains(tile):
					var pc: Vector2 = rect.position + rect.size * 0.5
					board.draw_arc(pc, rect.size.x * 0.36, 0.0, TAU, 14, Color(0.55, 0.92, 1.0, 0.95), 1.5)
				elif TerrainCatalog.is_terrain_glyph(tile):
					var tkind: String = TerrainCatalog.by_glyph(tile)
					var tcol: Color = TerrainCatalog.color_of(tkind)
					board.draw_rect(rect.grow(-0.8), Color(tcol.r, tcol.g, tcol.b, 0.95), false, 1.5)
					board.draw_string(get_theme_default_font(), rect.position + Vector2(0, pitch * 0.75), TerrainCatalog.name_of(tkind).substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, clampi(int(pitch * 0.65), 8, 19), tcol)
				if room.regions.has(cell):
					board.draw_rect(rect, Color.YELLOW, false, 2)
				if room.points.has(cell):
					var ix := RaidRoom.EXTRAS.find(room.points[cell])
					if ix >= 0:
						board.draw_rect(rect, Color("1e282c"))
						board.draw_string(get_theme_default_font(), rect.position + Vector2(0, pitch * 0.75), SYMBOLS[ix], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, clampi(int(pitch * 0.65), 8, 19), Color.GOLD)
				for i: int in range(TERRAIN_TOOLS, KEYS.size()):
					if room.get(KEYS[i]) == cell:
						board.draw_rect(rect, Color.WHITE, false, 1.0)
						board.draw_string(get_theme_default_font(), rect.position + Vector2(0, pitch * 0.73), MARKS[i], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, clampi(int(pitch * 0.64), 8, 18))

	func _paint(event: InputEvent) -> void:
		if not event is InputEventMouseButton or pitch < 2.0:
			return
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var cell := Vector2i((mb.position / pitch).floor())
		var lines := room.rows()
		if cell.y < 0 or cell.y >= lines.size() or cell.x < 0 or cell.x >= lines[cell.y].length():
			return
		var field: String = KEYS[select.selected] if select.selected < KEYS.size() else "points"
		var value: Variant = cell
		if select.selected < TERRAIN_TOOLS:
			var row := lines[cell.y]
			lines[cell.y] = row.left(cell.x) + field + row.substr(cell.x + 1)
			field = "terrain"
			value = "\n".join(lines)
		elif field == "points":
			var ix := select.selected - KEYS.size()
			var count := RaidRoom.EXTRAS.size()
			if ix > count:
				field = "regions"
			var changed: Dictionary = room.get(field).duplicate()
			if ix < count:
				changed[cell] = RaidRoom.EXTRAS[ix]
			elif ix == count + 1:
				if zone.text.strip_edges().is_empty():
					info.text = "请先填写区域名。"
					return
				changed[cell] = zone.text.strip_edges()
			else:
				changed.erase(cell)
			value = changed
		var before: Variant = room.get(field)
		if before == value:
			return
		var trial := room.duplicate() as RaidRoom
		trial.set(field, value)
		if room.problem().is_empty() and not trial.problem().is_empty():
			info.text = "未修改：" + trial.problem()
			info.modulate = Color.SALMON
			return
		history.create_action("关卡画笔：" + select.get_item_text(select.selected), UndoRedo.MERGE_DISABLE, room)
		history.add_do_property(room, field, value)
		history.add_undo_property(room, field, before)
		history.commit_action()
