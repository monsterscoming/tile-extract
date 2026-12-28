class_name PickupLootCommand
extends GxCommand
## 意图：把某个容器物品列表里第 index 件放进背包。
## 不带坐标（x < 0）→ 自动找空位（先不旋转再旋转）；
## 带坐标（x, y, rotated）→ 按指定格子放下（从容器格子拖到背包的落点）；放不下则什么都不发生。

var _container_id: int
var _index: int
var _x: int
var _y: int
var _rotated: bool


func _init(container_id: int, index: int, x: int = -1, y: int = -1, rotated: bool = false) -> void:
	_container_id = container_id
	_index = index
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or backpack == null or inventory == null:
		return
	var loot: Array[Dictionary] = loot_model.get_loot(_container_id)
	if _index < 0 or _index >= loot.size():
		return
	var item: Dictionary = loot[_index]
	var uid: int = int(item.get("uid", 0))
	var def_id: String = String(item.get("def_id", ""))
	if _x < 0 or _y < 0:
		if not inventory.auto_place(backpack, {"uid": uid, "def_id": def_id}):
			return
	else:
		if not inventory.fits(backpack, def_id, _x, _y, -1, _rotated):
			return
		backpack.add_item({"uid": uid, "def_id": def_id, "x": _x, "y": _y, "rotated": _rotated})
	loot_model.remove_loot_at(_container_id, _index)
