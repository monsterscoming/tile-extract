@tool
extends Control
## 大厅显示地形预览；局内仅显示已探明地形、发现的箱子和撤离信标。
@export var preview: RaidRoom:
	set(value):
		preview = value
		queue_redraw()
var _model: BattleModel


func configure(room: RaidRoom, model: BattleModel = null) -> void:
	_model = model
	preview = room


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("10110d"))
	if preview == null:
		return
	var rows := preview.rows()
	if rows.is_empty() or rows[0].is_empty():
		return
	var dims := Vector2(rows[0].length(), rows.size())
	var step := minf((size.x - 14.0) / dims.x, (size.y - 14.0) / dims.y)
	if step <= 0.0:
		return
	var origin := (size - dims * step) * 0.5
	var live := _model != null and not Engine.is_editor_hint()
	for y: int in range(rows.size()):
		for x: int in range(rows[y].length()):
			var c := Vector2i(x, y)
			if live and not _model.known(c):
				continue
			var color := Color("262720") if rows[y][x] == "#" else (preview.accent.darkened(0.53) if live else Color("837145"))
			draw_rect(Rect2(origin + Vector2(c) * step, Vector2.ONE * (step + 0.2)), color)
	if live:
		for chest: Dictionary in _model.get_chests():
			if _model.known(chest["pos"]):
				_pin(origin, step, chest["pos"], Color("ffc060"), 0.34)
		for pos: Vector2i in _model.pads:
			if _model.known(pos):
				_pin(origin, step, pos, {"med":Color.AQUAMARINE,"power":Color.SKY_BLUE,"spike":Color.SALMON}[_model.pads[pos]], 0.26)
		for pos: Vector2i in _model.devices:
			if _model.known(pos):
				_pin(origin, step, pos, Color("f86b43"), 0.32)
		for pos: Vector2i in preview.regions:
			if _model.known(pos):
				var start := origin + Vector2(pos) * step - Vector2(65, 7)
				draw_string(get_theme_default_font(), start, preview.regions[pos], HORIZONTAL_ALIGNMENT_CENTER, 130, 14)
	_pin(origin, step, preview.exit_cell, Color("61ffc9"), 0.55)
	_pin(origin, step, _model.player_pos if live else preview.spawn, Color.WHITE, 0.48)


func _pin(origin: Vector2, step: float, cell: Vector2i, color: Color, scale_factor: float) -> void:
	var center := origin + (Vector2(cell) + Vector2.ONE * 0.5) * step
	var radius := clampf(step * scale_factor, 2.8, 10.0)
	draw_circle(center, radius + 1.0, Color("071219"))
	draw_circle(center, radius, color)
