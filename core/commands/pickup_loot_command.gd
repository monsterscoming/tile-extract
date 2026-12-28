class_name PickupLootCommand
extends GxCommand
## 意图：把容器战利品格里 uid 这件物品放进背包。
## 不带坐标（x < 0）→ 自动找空位（先不旋转再旋转）；找不到空位但空格面积够时，自动整理背包（重排现有物品）后放入；
## 带坐标（x, y, rotated）→ 按指定格子放下（从容器格子拖到背包的落点）：
##   落点空 → 普通放入；压到背包里一件或多件物品 → 交换（自己落到 (x, y)，被压到的搬回容器腾出的空间里）；
##   越界或交换后容器放不下 → 什么都不发生。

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
		if inventory.auto_place(backpack, {"uid": _uid, "def_id": def_id}):
			loot_grid.remove_by_uid(_uid)
			return
		# 空位被切碎放不下：重排现有物品 + 新物品；无解才拒绝（背包不动、物品留在容器）
		if not _apply_repack_plan(backpack, inventory, def_id):
			return
		loot_grid.remove_by_uid(_uid)
		return
	var plan: Dictionary = inventory.plan_drop_between(loot_grid, backpack, _uid, def_id, _x, _y, _rotated)
	if plan.is_empty():
		return
	for other: Dictionary in plan.get("placements", []):
		if String(other["def_id"]).begins_with("kit_"):
			return
	inventory.apply_drop_between(loot_grid, backpack, _uid, def_id, _rotated, plan)


## 让 InventorySystem 规划"整理后放入"，有解就应用重排并加入新物品；无解返回 false。
func _apply_repack_plan(backpack: BackpackModel, inventory: InventorySystem, def_id: String) -> bool:
	var plan: Dictionary = inventory.plan_repack(backpack, {"uid": _uid, "def_id": def_id})
	var new_raw: Variant = plan.get("new", null)
	if not (new_raw is Dictionary) or (new_raw as Dictionary).is_empty():
		return false
	var new_place: Dictionary = new_raw
	var placements_raw: Variant = plan.get("placements", [])
	if placements_raw is Array:
		var placements: Array = placements_raw
		for raw: Variant in placements:
			if not (raw is Dictionary):
				continue
			var p: Dictionary = raw
			backpack.set_position(int(p.get("uid", -1)), int(p.get("x", 0)), int(p.get("y", 0)), bool(p.get("rotated", false)))
	backpack.add_item({
		"uid": _uid,
		"def_id": def_id,
		"x": int(new_place.get("x", 0)),
		"y": int(new_place.get("y", 0)),
		"rotated": bool(new_place.get("rotated", false)),
	})
	return true
