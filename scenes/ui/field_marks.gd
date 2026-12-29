@tool
extends RefCounted
## 两张图共用的标记筛选。地图允许记忆格；实战不把已探索的远处当作当前视野。

const ACTIONS := {"talk": "交谈", "collect": "拾取", "search": "搜索", "visit": "前往", "extract": "撤离"}


static func items(model: BattleModel, on_board: bool) -> Dictionary:
	return _read(model, "quest_items", on_board)


static func targets(model: BattleModel, on_board: bool) -> Dictionary:
	return _read(model, "quest_targets", on_board)


static func _read(model: BattleModel, field: String, on_board: bool) -> Dictionary:
	if model == null or model.in_sub_room() or not field in model:
		return {}
	var source: Variant = model.get(field)
	if not source is Dictionary:
		return {}
	var result := {}
	for pos: Variant in source:
		if not pos is Vector2i or not visible_at(model, pos, on_board):
			continue
		var value: Variant = source[pos]
		if value is String and not value.is_empty() and (field == "quest_items" or ACTIONS.has(value)):
			result[pos] = value
	return result


static func visible_at(model: BattleModel, pos: Vector2i, on_board: bool) -> bool:
	if model == null or model.in_sub_room() or not model.in_bounds(pos) or not model.known(pos):
		return false
	if not on_board or model.sight_radius > 0 or model.reveal_radius <= 0:
		return true
	return pos.distance_squared_to(model.player_pos) <= model.reveal_radius * model.reveal_radius


## 雾外只提供粗方位，不返回距离、物品名、精确坐标或沿途未知地形。
static func bearing(model: BattleModel) -> Vector2i:
	if model == null or model.in_sub_room() or not "quest_targets" in model:
		return Vector2i.ZERO
	var targets_raw: Variant = model.get("quest_targets")
	if not targets_raw is Dictionary:
		return Vector2i.ZERO
	var nearest := INF
	var direction := Vector2i.ZERO
	for pos: Variant in targets_raw:
		if not pos is Vector2i or not model.in_bounds(pos) or model.known(pos) or not ACTIONS.has(targets_raw[pos]):
			continue
		var delta: Vector2i = pos - model.player_pos
		if delta.length_squared() < nearest:
			nearest = delta.length_squared()
			direction = Vector2i(Vector2(delta).normalized().round())
	return direction
