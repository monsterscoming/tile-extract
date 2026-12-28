class_name PutInContainerCommand
extends GxCommand
## 意图：把背包里 uid 物品放进当前容器（已搜完）的战利品格，按指定格子 (x, y, rotated) 放置（拖拽落点）。
## 容器必须已搜完；落点越界或交换后被压到的物品在背包放不下 → 什么都不发生（两边都不动）。
## 落点压到容器里一件或多件物品 → 交换：自己落到容器 (x, y)，被压到的搬进背包（优先塞进自己腾出的那块矩形）。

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
	var backpack := get_model(BackpackModel) as BackpackModel
	var loot_model := get_model(LootModel) as LootModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or loot_model == null or inventory == null:
		return
	var container: Dictionary = loot_model.get_container(_container_id)
	if container.is_empty() or not bool(container.get("searched", false)):
		return
	var loot_grid: GridModel = loot_model.get_loot_grid(_container_id)
	if loot_grid == null:
		return
	var item: Dictionary = backpack.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	if def_id.begins_with("kit_"):
		return
	var plan: Dictionary = inventory.plan_drop_between(backpack, loot_grid, _uid, def_id, _x, _y, _rotated)
	if plan.is_empty():
		return
	inventory.apply_drop_between(backpack, loot_grid, _uid, def_id, _rotated, plan)
