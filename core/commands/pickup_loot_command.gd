class_name PickupLootCommand
extends GxCommand
## 意图：把某个容器物品列表里第 index 件放进背包（自动找空位）；放不下则什么都不发生。

var _container_id: int
var _index: int


func _init(container_id: int, index: int) -> void:
	_container_id = container_id
	_index = index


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
	var placed: bool = inventory.auto_place(backpack, {
		"uid": int(item.get("uid", 0)),
		"def_id": String(item.get("def_id", "")),
	})
	if not placed:
		return
	loot_model.remove_loot_at(_container_id, _index)
