class_name StoreItemCommand
extends GxCommand
## 意图：把背包里 uid 物品存进仓库。

var _uid: int


func _init(uid: int) -> void:
	_uid = uid


func _on_execute() -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var stash := get_model(StashModel) as StashModel
	if backpack == null or stash == null:
		return
	var removed: Dictionary = backpack.remove_by_uid(_uid)
	if removed.is_empty():
		return
	stash.add_item({"uid": _uid, "def_id": String(removed.get("def_id", ""))})
