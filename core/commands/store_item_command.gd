class_name StoreItemCommand
extends GxCommand
## 意图：把背包里 uid 物品存进仓库（仓库是 6×4 网格，与背包同一套 auto_place 规则；仓库放不下则什么都不发生）。

var _uid: int


func _init(uid: int) -> void:
	_uid = uid


func _on_execute() -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var stash := get_model(StashModel) as StashModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or stash == null or inventory == null:
		return
	var item: Dictionary = backpack.item_by_uid(_uid)
	if item.is_empty():
		return
	var placed: bool = inventory.auto_place(stash, {"uid": _uid, "def_id": String(item.get("def_id", ""))})
	if not placed:
		return
	backpack.remove_by_uid(_uid)
