extends Control
## 只画底图和一个阶段的差量。底图含旧版固定点位；不改 RaidRoom，也不改传入的 ops。
signal cell_pressed(cell: Vector2i, restore: bool)
signal inspected(description: String)

const LEVEL := preload("res://scenes/ui/level_workshop.gd")
const BOXES := ["white", "green", "blue", "purple", "gold"]
const NAMES := {
	"spawn": "出生", "exit": "撤离", "portal": "副本门", "item": "任务道具",
	"scavenger": "拾荒客", "melee": "近战", "crossbow": "弩手", "warden": "守望者",
	"white": "白箱", "green": "绿箱", "blue": "蓝箱", "purple": "紫箱", "gold": "金箱",
	"med": "医疗站", "power": "蓄能站", "spike": "电网", "teeth": "地刺",
	"vent": "蒸汽", "arc": "线圈", "hide": "屏蔽原物", "restore": "复原此格",
	"mark": "标记目标",
}
const GLYPHS := {
	"spawn": "起", "exit": "撤", "portal": "门", "item": "物", "scavenger": "客",
	"melee": "兵", "crossbow": "弩", "warden": "守", "med": "医", "power": "能",
	"spike": "电", "teeth": "刺", "vent": "汽", "arc": "圈",
	"~": "水", "%": "沼", "L": "岩", "B": "!", "O": "!", "P": "!",
	"1": "环", "2": "环", "3": "环", "v": "v", "^": "^", "<": "<", ">": ">",
}

var pitch := 24
var base := {}
var masked := {}
var added := {}
var portal_names := {}
var target := RaidRoom.OFF
var _rows := PackedStringArray()
var _room: RaidRoom
var _hover := ReferenceRect.new()


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	focus_mode = Control.FOCUS_CLICK
	_hover.editor_only = false
	_hover.border_color = PixelUI.GOLD_SPEC
	_hover.border_width = 1.0
	_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hover)
	mouse_exited.connect(_leave)
	_leave()


func show_stage(room: RaidRoom, stage: Dictionary) -> void:
	if room != _room:
		_room = room
		_rows = room.rows() if room != null else PackedStringArray()
		base = room.features() if room != null else {}
		if room != null:
			base[room.spawn] = "spawn"
			base[room.exit_cell] = "exit"
			for cell: Vector2i in room.sub_portals:
				base[cell] = "portal"
		set_pitch(pitch)
		_leave()
	masked.clear()
	added.clear()
	for op: Dictionary in stage.ops:
		var cell := Vector2i(op.x, op.y)
		if op.kind == "hide":
			masked[cell] = true
		else:
			added[cell] = op
	target = Vector2i(stage.x, stage.y) if stage.goal != "extract" else RaidRoom.OFF
	queue_redraw()


func fit_pitch(available: Vector2) -> int:
	if _rows.is_empty() or _rows[0].is_empty():
		return 24
	return clampi(floori(minf(available.x / _rows[0].length(), available.y / _rows.size())), 3, 56)


func set_pitch(value: int) -> void:
	pitch = value
	var width := _rows[0].length() if not _rows.is_empty() else 0
	custom_minimum_size = Vector2(width, _rows.size()) * pitch
	_hover.hide()
	queue_redraw()


func contains_cell(cell: Vector2i) -> bool:
	return (cell.y >= 0 and cell.y < _rows.size()
		and cell.x >= 0 and cell.x < _rows[cell.y].length())


func kind_at(cell: Vector2i) -> String:
	if added.has(cell):
		return added[cell].kind
	return "" if masked.has(cell) else base.get(cell, "")


func matches(cell: Vector2i, goal: String) -> bool:
	var kind := kind_at(cell)
	match goal:
		"talk":
			return kind == "scavenger"
		"collect":
			return kind == "item"
		"visit":
			return kind == "portal"
		"search":
			return kind in BOXES
	return false


func paint_error(cell: Vector2i, tool: String) -> String:
	if not contains_cell(cell):
		return "请在有效底图内选格。"
	if cell in [_room.spawn, _room.exit_cell]:
		return "出生和撤离格受保护，不能屏蔽或覆盖。"
	if tool == "hide":
		if not base.has(cell) or masked.has(cell):
			return "这里只能屏蔽底图原有的物件、人物或副本门。"
	elif _rows[cell.y][cell.x] not in ["b", "o", "p"]:
		return "请点普通色块，不能占墙、特殊地形、污染块或传送色块。"
	elif added.has(cell):
		return "每格只能新增一个点位，请先右键复原。"
	elif not kind_at(cell).is_empty():
		return "底图已有%s。要替换它，请先用「屏蔽原物」点此格。" % NAMES[kind_at(cell)]
	return ""


func describe(cell: Vector2i) -> String:
	if not contains_cell(cell):
		return ""
	var kind := kind_at(cell)
	var tile := _rows[cell.y][cell.x]
	var name_text: String = NAMES.get(kind, LEVEL.LABELS[LEVEL.TOOLS.find(tile)])
	if masked.has(cell):
		var original: String = NAMES.get(base.get(cell, ""), "原物")
		name_text = "已屏蔽" + original + (" / " + name_text if added.has(cell) else "")
	if kind == "item":
		name_text += " · " + str(added[cell].value)
	elif kind == "portal":
		var key: String = added[cell].value if added.has(cell) else _room.sub_portals[cell]
		name_text += " · " + str(portal_names.get(key, key.get_file()))
	return "(%d, %d)  %s  ·  %s" % [cell.x, cell.y, name_text, _room.area_at(cell)]


func _leave() -> void:
	_hover.hide()
	inspected.emit("")


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var cell := Vector2i((event.position / pitch).floor())
	if not contains_cell(cell):
		_leave()
		return
	_hover.position = Vector2(cell) * pitch
	_hover.size = Vector2.ONE * pitch
	_hover.show()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			accept_event()
			grab_focus()
			cell_pressed.emit(cell, event.button_index == MOUSE_BUTTON_RIGHT)
	inspected.emit(describe(cell))


func _draw() -> void:
	for y: int in range(_rows.size()):
		for x: int in range(_rows[y].length()):
			var cell := Vector2i(x, y)
			var tile := _rows[y][x]
			var rect := Rect2(Vector2(cell) * pitch, Vector2.ONE * (pitch - 1))
			draw_rect(rect, Color(LEVEL.COLORS.get(tile, "383830")))
			var kind := kind_at(cell)
			if not kind.is_empty():
				_marker(rect, kind)
			elif GLYPHS.has(tile):
				_glyph(rect, GLYPHS[tile], PixelUI.TEXT_SUB)
			if masked.has(cell):
				var end := rect.end if kind.is_empty() else rect.position + rect.size * 0.36
				draw_line(rect.position, end, PixelUI.HP_CRIT_BASE, 2.0)
			if added.has(cell):
				draw_rect(rect, PixelUI.CYAN, false, 1.0)
	if contains_cell(target):
		var box := Rect2(Vector2(target) * pitch, Vector2.ONE * (pitch - 1))
		draw_rect(box.grow(2), PixelUI.OUTLINE, false, 3.0)
		draw_rect(box.grow(1), PixelUI.GOLD_HI, false, 2.0)


func _marker(rect: Rect2, kind: String) -> void:
	var tint := PixelUI.GOLD_HI
	if kind in BOXES:
		tint = LootCatalog.tier_color(kind)
	elif kind in RaidRoom.UNITS:
		tint = PixelUI.HP_CRIT_HI
	elif kind == "portal":
		tint = Color("cca7ff")
	elif kind in ["spawn", "exit", "med", "power"]:
		tint = PixelUI.HP_NORMAL_HI
	elif kind == "item":
		tint = PixelUI.CYAN_HI
	if kind in ["portal", "scavenger", "item"]:
		draw_circle(rect.get_center(), rect.size.x * 0.43, tint)
	else:
		draw_rect(rect.grow(-floorf(pitch * 0.12)), tint)
	_glyph(rect, GLYPHS.get(kind, "箱"), PixelUI.OUTLINE)


func _glyph(rect: Rect2, text: String, color: Color) -> void:
	if pitch < 13:
		return
	var font := get_theme_default_font()
	var px := clampi(floori(pitch * 0.58), 8, 21)
	var baseline := (rect.size.y - font.get_height(px)) * 0.5 + font.get_ascent(px)
	draw_string(font, rect.position + Vector2(0, roundf(baseline)), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, color)
