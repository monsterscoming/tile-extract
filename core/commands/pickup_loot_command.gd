class_name PickupLootCommand
extends GxCommand
## 意图：把容器战利品格里 uid 这件物品放进背包。
## 不带坐标（x < 0）→ 自动找空位（先不旋转再旋转）；
## 带坐标（x, y, rotated）→ 按指定格子放下（从容器格子拖到背包的落点）；放不下则什么都不发生。

var _container_id: int
var _uid: int
var _x: int
var _y: int
var _rotated: bool


func _init(container_id: int, uid: int, x: int = -1, y: int = -1, rotated: bool = false) -> void:
	_container_id = container_id
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or backpack == null or inventory == null:
		return
	var loot_grid: GridModel = loot_model.get_loot_grid(_container_id)
	if loot_grid == null:
		return
	var item: Dictionary = loot_grid.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	if _x < 0 or _y < 0:
		if not inventory.auto_place(backpack, {"uid": _uid, "def_id": def_id}):
			return
	else:
		if not inventory.fits(backpack, def_id, _x, _y, -1, _rotated):
			return
		backpack.add_item({"uid": _uid, "def_id": def_id, "x": _x, "y": _y, "rotated": _rotated})
	loot_grid.remove_by_uid(_uid)
