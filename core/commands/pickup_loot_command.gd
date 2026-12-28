class_name PickupLootCommand
extends GxCommand
## 意图：把待拾取列表第 index 件物品放进背包（自动找空位）；放不下则什么都不发生。

var _index: int


func _init(index: int) -> void:
	_index = index


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if loot_model == null or backpack == null or inventory == null:
		return
	var pending: Array[Dictionary] = loot_model.get_pending()
	if _index < 0 or _index >= pending.size():
		return
	var item: Dictionary = pending[_index]
	var placed: bool = inventory.auto_place(backpack, {
		"uid": int(item.get("uid", 0)),
		"def_id": String(item.get("def_id", "")),
	})
	if not placed:
		return
	loot_model.remove_pending_at(_index)
