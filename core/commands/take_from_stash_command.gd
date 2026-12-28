class_name TakeFromStashCommand
extends GxCommand
## 意图：把仓库里 uid 物品取回背包（自动找空位）；背包放不下则留在仓库。

var _uid: int


func _init(uid: int) -> void:
	_uid = uid


func _on_execute() -> void:
	var stash := get_model(StashModel) as StashModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if stash == null or backpack == null or inventory == null:
		return
	var item: Dictionary = stash.item_by_uid(_uid)
	if item.is_empty():
		return
	var placed: bool = inventory.auto_place(backpack, {
		"uid": _uid,
		"def_id": String(item.get("def_id", "")),
	})
	if not placed:
		return
	stash.remove_by_uid(_uid)
