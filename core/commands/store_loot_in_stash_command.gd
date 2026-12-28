class_name StoreLootInStashCommand
extends GxCommand
## 意图：把容器（已搜完）战利品格里 uid 物品直接拖进仓库（跨两个容器网格）。
## 落点空 → 普通放入；压到仓库里一件或多件物品 → 交换（自己落到仓库 (x, y)，被压到的搬回容器腾出的空间里）；
## 不合法（容器不存在 / 越界 / 交换后容器放不下）→ 什么都不发生（两边都不动）。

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
	var stash := get_model(StashModel) as StashModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or stash == null or inventory == null:
		return
	var container: Dictionary = loot_model.get_container(_container_id)
	if container.is_empty() or not bool(container.get("searched", false)):
		return
	var loot_grid: GridModel = loot_model.get_loot_grid(_container_id)
	if loot_grid == null:
		return
	var item: Dictionary = loot_grid.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	var plan: Dictionary = inventory.plan_drop_between(loot_grid, stash, _uid, def_id, _x, _y, _rotated)
	if plan.is_empty():
		return
	inventory.apply_drop_between(loot_grid, stash, _uid, def_id, _rotated, plan)
