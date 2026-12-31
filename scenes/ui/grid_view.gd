@tool
class_name GridGridView
extends Control
## 通用网格库存视图：背包 / 仓库 / 容器战利品格 共用同一个脚本。
## 只负责画（按物品真实占格绘制）与命中测试；拖拽由 main.gd 统一驱动（每帧对齐鼠标，跟手），
## 本类提供 payload_at / can_drop_at / drop_origin_at 给 main 调用。
## 在场景里用导出属性配置：source（本网格的拖拽来源名）、grid_width/height、cell_size、accept_drop、accept_sources。

signal item_pressed(payload: DragPayload, mouse_global: Vector2)
signal item_double_clicked(payload: DragPayload, mouse_global: Vector2)

@export var source: String = "backpack"
@export var grid_width: int = GridModel.DEFAULT_WIDTH
@export var grid_height: int = GridModel.DEFAULT_HEIGHT
@export_range(24, 96) var cell_size: int = 48:
	set(value):
		cell_size = value
		update_minimum_size()
		queue_redraw()
@export_range(0, 24) var padding: float = 6.0:
	set(value):
		padding = value
		update_minimum_size()
		queue_redraw()
@export var art: FieldArt:
	set(value):
		if art != null and art.changed.is_connected(queue_redraw):
			art.changed.disconnect(queue_redraw)
		art = value
		if art != null:
			art.changed.connect(queue_redraw)
		queue_redraw()
## 只在编辑器绘制示例物品。运行时始终使用真实库存。
@export var preview_items := true:
	set(value):
		preview_items = value
		queue_redraw()
var _drop_rect := Rect2()
var _drop_valid := false
@export var accept_drop: bool = true
@export var accept_sources: PackedStringArray = PackedStringArray(["backpack", "stash", "loot"])

## main.gd 注入：can_drop_cross(source, uid, def_id, x, y, rotated) -> bool（从别的网格拖进来的校验：空格可放或交换可行）
var can_drop_cross: Callable = Callable()
## main.gd 注入：can_drop_same(uid, def_id, x, y, rotated) -> bool（同网格内移动/交换的校验）
var can_drop_same: Callable = Callable()

var _items: Array[Dictionary] = []
var _dragging_uid := -1
var _reveal_hidden: Dictionary = {}
var _reveal_loading_uid := -1
var _reveal_spin_count := 1
var _reveal_spin_duration := 1.0
var _reveal_phase := 0.0


func _get_minimum_size() -> Vector2:
	return Vector2(grid_width, grid_height) * cell_size + Vector2.ONE * padding * 2


func _get_tooltip(at_position: Vector2) -> String:
	var item := item_at_cell(cell_at(at_position))
	if item.is_empty():
		return ""
	if _reveal_hidden.has(int(item.get("uid", -1))):
		return ""
	var def := LootCatalog.item_def(String(item["def_id"]))
	if def.has("desc"):
		return "%s   /   %s\n%s" % [def["tag"], def["name"], def["desc"]]
	return "%s · %s  |  %d×%d  |  价值 %d" % [def["name"], def["tag"], def["w"], def["h"], def["value"]]


func show_drop(payload: DragPayload, at: Vector2 = Vector2.ZERO) -> void:
	var next := Rect2()
	var valid := false
	if payload != null and cell_at(at).x >= 0:
		var origin := drop_origin_at(payload, at)
		var cells := LootCatalog.item_size(payload.def_id, payload.rotated)
		next = Rect2(Vector2(origin) * cell_size + Vector2.ONE * padding, Vector2(cells) * cell_size)
		next = next.intersection(Rect2(Vector2.ONE * padding, Vector2(grid_width, grid_height) * cell_size))
		valid = can_drop_at(payload, at)
	if next != _drop_rect or valid != _drop_valid:
		_drop_rect = next
		_drop_valid = valid
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_state(items: Array[Dictionary]) -> void:
	_items = items
	queue_redraw()


## 容器鉴定表现：隐藏 uid 的真实图标/名称，并禁止它生成拖拽载荷。
## loading_uid 仍然保持黑斜线，只在中央显示转圈。
func set_reveal_state(hidden_uids: Array[int], loading_uid: int = -1, loading_tier: String = "", loading_duration: float = 1.0) -> void:
	_reveal_hidden.clear()
	for uid: int in hidden_uids:
		_reveal_hidden[uid] = true
	_reveal_loading_uid = loading_uid
	_reveal_spin_count = ItemDraw.reveal_spin_count(loading_tier)
	_reveal_spin_duration = maxf(0.1, loading_duration)
	_reveal_phase = 0.0
	set_process(not _reveal_hidden.is_empty())
	queue_redraw()


func clear_reveal_state() -> void:
	_reveal_hidden.clear()
	_reveal_loading_uid = -1
	_reveal_phase = 0.0
	set_process(false)
	queue_redraw()


func is_reveal_hidden(uid: int) -> bool:
	return _reveal_hidden.has(uid)


func _process(delta: float) -> void:
	if _reveal_hidden.is_empty():
		set_process(false)
		return
	_reveal_phase = fmod(_reveal_phase + delta * TAU * float(_reveal_spin_count) / _reveal_spin_duration, TAU)
	queue_redraw()


## 拖拽时把来源格子里的这件物品藏起来（松手/取消后传 -1 恢复）。
func set_dragging_uid(uid: int) -> void:
	if _dragging_uid == uid:
		return
	_dragging_uid = uid
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var payload: DragPayload = payload_at(mb.position)
			if payload == null:
				return
			if mb.double_click:
				# 双击：不开始拖拽，抛双击信号（容器格子用它"双击放进背包"）
				item_double_clicked.emit(payload, get_global_transform() * mb.position)
			else:
				item_pressed.emit(payload, get_global_transform() * mb.position)


## 鼠标点到的物品 → 拖拽载荷（含"光标在物品里的相对位置"与当前朝向）；空处返回 null。
func payload_at(local_pos: Vector2) -> DragPayload:
	var cell: Vector2i = cell_at(local_pos)
	if cell.x < 0:
		return null
	var item: Dictionary = item_at_cell(cell)
	if item.is_empty():
		return null
	if _reveal_hidden.has(int(item.get("uid", -1))):
		return null
	var def_id: String = String(item.get("def_id", ""))
	var rotated: bool = bool(item.get("rotated", false))
	var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return null
	var origin := Vector2(padding + int(item.get("x", 0)) * cell_size, padding + int(item.get("y", 0)) * cell_size)
	var size_px: Vector2 = Vector2(size_cells) * float(cell_size)
	var frac: Vector2 = (local_pos - origin) / size_px
	frac = Vector2(clampf(frac.x, 0.0, 1.0), clampf(frac.y, 0.0, 1.0))
	return DragPayload.new(
		source,
		int(item.get("uid", 0)),
		def_id,
		rotated,
		frac,
		float(cell_size),
	)


func cell_at(local_pos: Vector2) -> Vector2i:
	var local: Vector2 = local_pos - Vector2(padding, padding)
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var cx: int = int(local.x / float(cell_size))
	var cy: int = int(local.y / float(cell_size))
	if cx >= grid_width or cy >= grid_height:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


func item_at_cell(cell: Vector2i) -> Dictionary:
	for item: Dictionary in _items:
		var size_cells: Vector2i = LootCatalog.item_size(String(item.get("def_id", "")), bool(item.get("rotated", false)))
		var x: int = int(item.get("x", 0))
		var y: int = int(item.get("y", 0))
		if cell.x >= x and cell.x < x + size_cells.x and cell.y >= y and cell.y < y + size_cells.y:
			return item
	return {}


## 这个落点（本地坐标）能不能放下 payload。
func can_drop_at(payload: DragPayload, local_pos: Vector2) -> bool:
	if not accept_drop or payload == null:
		return false
	if not accept_sources.has(payload.source):
		return false
	var target: Vector2i = drop_origin_at(payload, local_pos)
	if target.x < 0 or target.y < 0:
		return false
	if payload.source == source:
		# 同一网格内拖：普通移动 或 与压到的那一件交换位置（由 can_drop_same 判定）
		if not can_drop_same.is_valid():
			return false
		return bool(can_drop_same.call(payload.uid, payload.def_id, target.x, target.y, payload.rotated))
	# 跨网格拖：落点空可放入，压到物品可交换（由 can_drop_cross 判定）
	if not can_drop_cross.is_valid():
		return false
	return bool(can_drop_cross.call(payload.source, payload.uid, payload.def_id, target.x, target.y, payload.rotated))


## 落点换算成被拖物品的左上角格子（按像素精确算：鼠标 - 抓取点在物品里的相对位置 → 最近的格）。
## 鼠标不在网格范围内时返回 (-1, -1)。
func drop_origin_at(payload: DragPayload, local_pos: Vector2) -> Vector2i:
	if payload == null:
		return Vector2i(-1, -1)
	if local_pos.x < padding or local_pos.y < padding:
		return Vector2i(-1, -1)
	var grid_px: Vector2 = Vector2(grid_width, grid_height) * float(cell_size)
	if local_pos.x >= padding + grid_px.x or local_pos.y >= padding + grid_px.y:
		return Vector2i(-1, -1)
	var size_cells: Vector2i = LootCatalog.item_size(payload.def_id, payload.rotated)
	if size_cells.x <= 0 or size_cells.y <= 0:
		return Vector2i(-1, -1)
	if payload.source in RigModel.PORTS or source in RigModel.PORTS:
		return cell_at(local_pos)
	var size_px: Vector2 = Vector2(size_cells) * float(cell_size)
	var top_left: Vector2 = local_pos - payload.grab_frac * size_px
	var gx: int = int(roundf((top_left.x - padding) / float(cell_size)))
	var gy: int = int(roundf((top_left.y - padding) / float(cell_size)))
	return Vector2i(gx, gy)


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var cell_bg: Color = PixelUI.ENAMEL_DEEP
	var cell_line: Color = PixelUI.ENAMEL_EDGE
	for y: int in range(grid_height):
		for x: int in range(grid_width):
			var rect := Rect2(Vector2(padding + x * cell_size, padding + y * cell_size), Vector2(cell_size, cell_size)).grow(-1.5)
			if art != null and art.cell != null:
				draw_texture_rect(art.cell, rect, false)
			else:
				draw_rect(rect, cell_bg, true)
				draw_rect(rect, cell_line, false, 1.0)
	var shown: Array[Dictionary] = _items
	if Engine.is_editor_hint() and preview_items:
		shown = [{"x":0, "y":0, "def_id":"gear"}, {"x":1, "y":0, "def_id":"ration"}, {"x":2, "y":0, "def_id":"saw_disk"}]
	for item: Dictionary in shown:
		var uid: int = int(item.get("uid", 0))
		if uid == _dragging_uid:
			continue
		var def_id: String = String(item.get("def_id", ""))
		var rotated: bool = bool(item.get("rotated", false))
		var size_cells: Vector2i = LootCatalog.item_size(def_id, rotated)
		if size_cells.x <= 0:
			continue
		var origin := Vector2(padding + int(item.get("x", 0)) * cell_size, padding + int(item.get("y", 0)) * cell_size)
		var rect := Rect2(origin, Vector2(size_cells) * float(cell_size)).grow(-2.0)
		if _reveal_hidden.has(uid):
			ItemDraw.draw_reveal_placeholder(self, rect, uid == _reveal_loading_uid, _reveal_phase)
			continue
		ItemDraw.draw_item(self, font, rect, def_id, rotated, false, art)
	if _drop_rect.has_area():
		var col: Color = PixelUI.ENAMEL_RAIN if _drop_valid else PixelUI.ENAMEL_SEAL
		draw_rect(_drop_rect, PixelUI.with_alpha(col, 0.18))
		draw_rect(_drop_rect, col, false, 2)
