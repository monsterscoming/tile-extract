@tool
extends Control
## 大厅可预览地形；局内仅显示探明格，撤离信标沿用全局导航规则。
const Marks := preload("res://scenes/ui/field_marks.gd")
const GOLD := Color("ffcb63")
const INK := Color("081320")

@export var preview: RaidRoom:
	set(value):
		preview = value
		queue_redraw()
@export var art: FieldArt = preload("res://assets/art/field.tres"):
	set(value):
		if art != null and art.changed.is_connected(queue_redraw):
			art.changed.disconnect(queue_redraw)
		art = value
		if art != null:
			art.changed.connect(queue_redraw)
		queue_redraw()
var _model: BattleModel


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func configure(room: RaidRoom, model: BattleModel = null) -> void:
	_model = model
	preview = room


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if preview == null:
		return
	var rows := preview.rows()
	if rows.is_empty() or rows[0].is_empty():
		return
	var live := _model != null and not Engine.is_editor_hint()
	var items := Marks.items(_model, false) if live else {}
	var goals := Marks.targets(_model, false) if live else {}
	var bearing := Marks.bearing(_model) if live else Vector2i.ZERO
	var guide := not items.is_empty() or not goals.is_empty() or bearing != Vector2i.ZERO
	var margin := 176.0 if guide and size.x >= 520 else 0.0
	var area := size - Vector2(margin, 0)
	var dims := Vector2(rows[0].length(), rows.size())
	var step := minf((area.x - 20.0) / dims.x, (area.y - 20.0) / dims.y)
	if step <= 0.0:
		return
	var origin := (area - dims * step) * 0.5
	for y: int in range(rows.size()):
		for x: int in range(rows[y].length()):
			var c := Vector2i(x, y)
			if live and not _model.known(c):
				continue
			var glyph: String = rows[y][x]
			var terrain := _model.terrain_at(c) if live else TerrainCatalog.by_glyph(glyph)
			var wall := _model.is_wall(c) if live else RaidRoom.is_wall_symbol(glyph)
			var color := Color("152333") if wall else Color("334957").lerp(preview.accent, 0.12)
			if terrain != "":
				color = TerrainCatalog.color_of(terrain).darkened(0.42 if live else 0.26)
			elif not wall and not preview.region_biomes.is_empty():
				var biome := preview.biome_at(c)
				if biome != "":
					color = color.lerp(BiomeCatalog.color_of(biome), 0.26 if live else 0.52)
			var start := (origin + Vector2(c) * step).round()
			var end := (origin + (Vector2(c) + Vector2.ONE) * step).round()
			draw_rect(Rect2(start, end - start), color)
	if live:
		for pos: Vector2i in preview.regions:
			if _model.known(pos):
				var start := origin + Vector2(pos) * step - Vector2(65, 7)
				draw_string(get_theme_default_font(), start, preview.regions[pos], HORIZONTAL_ALIGNMENT_CENTER, 130, 14, Color("c0d0db"))
		for chest: Dictionary in _model.get_chests():
			if _model.known(chest.pos):
				_pin(origin, step, chest.pos, PixelUI.GOLD_HI, 0.34)
		for pos: Vector2i in _model.pads:
			if _model.known(pos):
				_pin(origin, step, pos, {"med": PixelUI.CYAN_HI, "power": PixelUI.CYAN, "spike": PixelUI.HP_CRIT_BASE}[_model.pads[pos]], 0.26)
		for pos: Vector2i in _model.devices:
			if _model.known(pos):
				_pin(origin, step, pos, PixelUI.INTENT_BASE, 0.32)
		for pos: Vector2i in _model.pickups:
			if _model.known(pos):
				_pin_square(origin, step, pos, PickupCatalog.pickup(String(_model.pickups[pos])).get("color", PixelUI.GOLD_HI), 0.24)
		for pos: Vector2i in _model.sub_portals:
			if _model.known(pos):
				_pin(origin, step, pos, Color("c790ff"), 0.36)
		for neutral: Dictionary in _model.get_neutrals():
			if _model.known(neutral.pos):
				_neutral(origin, step, neutral.pos, neutral.type)
	else:
		for cell: Vector2i in preview.points:
			if NeutralCatalog.is_neutral(String(preview.points[cell])):
				_neutral(origin, step, cell, preview.points[cell])
		for cell: Vector2i in preview.sub_portals:
			_pin(origin, step, cell, Color("c790ff"), 0.36)
	_pin(origin, step, preview.exit_cell, PixelUI.HP_NORMAL_BASE, 0.55)
	for pos: Vector2i in items:
		_envelope(origin + (Vector2(pos) + Vector2.ONE * 0.5) * step, clampf(step * 1.2, 14, 32))
	_pin(origin, step, _model.player_pos if live else preview.spawn, Color.WHITE, 0.48)
	for pos: Vector2i in goals:
		_diamond(origin + (Vector2(pos) + Vector2.ONE * 0.5) * step, clampf(step * 0.68, 8, 19))
	if margin > 0.0:
		_draw_guide(area.x, goals, items, bearing)
	elif bearing != Vector2i.ZERO:
		_arrow(Vector2(15, 15), bearing)


func _neutral(origin: Vector2, step: float, cell: Vector2i, kind: String) -> void:
	var entry := NeutralCatalog.neutral(kind)
	_pin(origin, step, cell, entry.get("color", Color("dfc78c")), 0.36)


func _pin(origin: Vector2, step: float, cell: Vector2i, color: Color, scale_factor: float) -> void:
	var center := origin + (Vector2(cell) + Vector2.ONE * 0.5) * step
	var radius := clampf(step * scale_factor, 2.8, 10.0)
	draw_circle(center, radius + 1.0, INK)
	draw_circle(center, radius, color)


func _pin_square(origin: Vector2, step: float, cell: Vector2i, color: Color, scale_factor: float) -> void:
	var center := origin + (Vector2(cell) + Vector2.ONE * 0.5) * step
	var half := clampf(step * scale_factor, 2.2, 7.0)
	var rect := Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	draw_rect(rect.grow(1), INK)
	draw_rect(rect, color)


func _envelope(at: Vector2, side: float) -> void:
	if art != null and art.quest_item != null:
		draw_texture_rect(art.quest_item, Rect2((at - Vector2.ONE * side * 0.5).round(), Vector2.ONE * side), false)
	else:
		var r := Rect2(at - Vector2(6, 4), Vector2(12, 8))
		draw_rect(r, Color("ffe4a4"))
		draw_polyline(PackedVector2Array([r.position, at, r.position + Vector2(12, 0)]), INK, 1.5)


func _diamond(at: Vector2, r: float) -> void:
	var p := PackedVector2Array()
	for dir: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		p.append(at + dir * r)
	draw_polyline(p, INK, 4.0)
	draw_polyline(p, GOLD, 2.0)


func _arrow(at: Vector2, dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	var d := Vector2(dir).normalized()
	var v := d.orthogonal() * 5.0
	draw_line(at - d * 8, at + d * 8, GOLD, 2.0)
	draw_polyline(PackedVector2Array([at + v + d * 2, at + d * 8, at - v + d * 2]), GOLD, 2.0)


## 图边独立列导航；虚拟箭头仅表示方位，不暗示直线可通行。
func _draw_guide(x: float, goals: Dictionary, items: Dictionary, bearing: Vector2i) -> void:
	var y := 32.0
	var font := get_theme_default_font()
	var entries := goals.duplicate()
	entries.merge(items)
	for pos: Vector2i in entries:
		if y > size.y - 48:
			break
		var at := Vector2(x + 18, y)
		if goals.has(pos):
			_diamond(at, 9.0)
		else:
			_envelope(at, 24)
		var label := String(Marks.ACTIONS[goals[pos]]) if goals.has(pos) else ""
		if items.has(pos):
			label += (" " if label != "" else "") + String(items[pos])
		var delta := pos - _model.player_pos
		_arrow(at + Vector2(132, 0), Vector2i(Vector2(delta).normalized().round()))
		draw_string(font, at + Vector2(18, 5), label, HORIZONTAL_ALIGNMENT_LEFT, 104, 14, GOLD)
		y += 32
	if bearing != Vector2i.ZERO:
		_arrow(Vector2(x + 18, y), bearing)
		draw_string(font, Vector2(x + 36, y + 5), "目标方位", HORIZONTAL_ALIGNMENT_LEFT, 124, 14, GOLD)
