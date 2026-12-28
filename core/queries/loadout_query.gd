class_name LoadoutQuery
extends GxQuery
## 整备预览和实战使用同一份选择结果，优先使用背包内按加入顺序排列的消耗品。


func _on_run() -> Variant:
	var pack := get_model(BackpackModel) as BackpackModel
	var out: Array[Dictionary] = []
	if pack == null:
		return out
	for item: Dictionary in pack.get_items():
		var id := String(item.get("def_id", ""))
		if LootCatalog.item_def(id).get("tag", "") == "消耗品":
			out.append({"uid": int(item.get("uid", -1)), "def_id": id})
		if out.size() >= SetupBattleCommand.MAX_LOADOUT:
			break
	return out
