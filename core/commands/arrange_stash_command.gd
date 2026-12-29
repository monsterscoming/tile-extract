class_name ArrangeStashCommand
extends GxCommand
## 意图：按品质、类型与价格重新排列安全仓库，不移动物品到其它容器。

const TIER_ORDER := {"red": 6, "gold": 5, "purple": 4, "blue": 3, "green": 2, "white": 1, "corpse": 0}
const TAG_ORDER := {"任务": 0, "主武器": 1, "护具": 2, "核心": 3, "背包": 4, "武器": 5, "组件": 6, "消耗品": 7, "材料": 8, "废料": 9}

var applied := false


func _on_execute() -> void:
	var stash := get_model(StashModel) as StashModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if stash == null or inventory == null or stash.item_count() < 2:
		return
	var items := stash.get_items()
	items.sort_custom(_sort_items)
	var packed := inventory.repack_in_order(items, stash.width, stash.height)
	if not bool(packed.get("ok", false)):
		return
	var by_uid: Dictionary = {}
	for placement: Dictionary in packed.get("placements", []):
		by_uid[int(placement.get("uid", -1))] = placement
	for item: Dictionary in stash.get_items():
		var uid := int(item.get("uid", -1))
		var placement: Dictionary = by_uid.get(uid, {})
		if placement.is_empty():
			return
		if int(item.get("x", -1)) != int(placement.get("x", -1)) \
				or int(item.get("y", -1)) != int(placement.get("y", -1)) \
				or bool(item.get("rotated", false)) != bool(placement.get("rotated", false)):
			stash.set_position(uid, int(placement.get("x", 0)), int(placement.get("y", 0)), bool(placement.get("rotated", false)))
			applied = true


func _sort_items(a: Dictionary, b: Dictionary) -> bool:
	var a_def := LootCatalog.item_def(String(a.get("def_id", "")))
	var b_def := LootCatalog.item_def(String(b.get("def_id", "")))
	var a_tier := int(TIER_ORDER.get(String(a_def.get("tier", "")), -1))
	var b_tier := int(TIER_ORDER.get(String(b_def.get("tier", "")), -1))
	if a_tier != b_tier:
		return a_tier > b_tier
	var a_tag := int(TAG_ORDER.get(String(a_def.get("tag", "")), 99))
	var b_tag := int(TAG_ORDER.get(String(b_def.get("tag", "")), 99))
	if a_tag != b_tag:
		return a_tag < b_tag
	var a_value := int(a_def.get("value", 0))
	var b_value := int(b_def.get("value", 0))
	if a_value != b_value:
		return a_value > b_value
	var a_id := String(a.get("def_id", ""))
	var b_id := String(b.get("def_id", ""))
	if a_id != b_id:
		return a_id < b_id
	return int(a.get("uid", 0)) < int(b.get("uid", 0))
