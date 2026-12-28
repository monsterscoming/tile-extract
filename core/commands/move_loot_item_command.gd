class_name MoveLootItemCommand
extends GxCommand
## 意图：把容器战利品格里 uid 物品挪到左上角 (x, y)，可带旋转状态（与背包 / 仓库同一套移动 / 交换规则）。
## 落点没压到别人 → 普通移动；压到一件或多件 → 交换位置（自己落到目标格，被压到的搬进原来的空间，放不下就拒绝）；
## 不合法（容器不存在 / 越界 / 交换后放不下）→ 什么都不发生。

var _container_id: int
var _uid: int
var _x: int
var _y: int
var _rotated: bool


func _init(container_id: int, uid: int, x: int, y: int, rotated: bool = false) -> void:
	_container_id = container_id
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or inventory == null:
		return
	var loot_grid: GridModel = loot_model.get_loot_grid(_container_id)
	if loot_grid == null:
		return
	var item: Dictionary = loot_grid.item_by_uid(_uid)
	if item.is_empty():
		return
	var plan: Dictionary = inventory.plan_drop(loot_grid, _uid, String(item.get("def_id", "")), _x, _y, _rotated)
	if plan.is_empty():
		return
	if String(plan.get("kind", "")) == "move":
		loot_grid.set_position(_uid, _x, _y, _rotated)
		return
	var to: Vector2i = plan.get("to", Vector2i(_x, _y))
	loot_grid.set_position(_uid, to.x, to.y, _rotated)
	var placements_raw: Variant = plan.get("placements", null)
	if placements_raw is Array:
		var placements: Array = placements_raw
		for p: Variant in placements:
			if not (p is Dictionary):
				continue
			var placement: Dictionary = p
			loot_grid.set_position(int(placement.get("uid", -1)), int(placement.get("x", _x)), int(placement.get("y", _y)), bool(placement.get("rotated", false)))
