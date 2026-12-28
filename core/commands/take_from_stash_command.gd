class_name TakeFromStashCommand
extends GxCommand
## 意图：把仓库里 uid 物品取回背包。
## 不带坐标（x < 0）时自动找空位；带坐标时按 (x, y, rotated) 放到指定位置（拖拽落点）：
##   落点空 → 普通放入；压到背包里一件或多件物品 → 交换（自己落到 (x, y)，被压到的搬回仓库腾出的空间里）；
##   放不下（含交换后仓库放不下）则留在仓库。

var _uid: int
var _x: int
var _y: int
var _rotated: bool


func _init(uid: int, x: int = -1, y: int = -1, rotated: bool = false) -> void:
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var stash := get_model(StashModel) as StashModel
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if stash == null or backpack == null or inventory == null:
		return
	var item: Dictionary = stash.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	if _x < 0 or _y < 0:
		if not inventory.auto_place(backpack, {"uid": _uid, "def_id": def_id}):
			return
		stash.remove_by_uid(_uid)
		return
	var plan: Dictionary = inventory.plan_drop_between(stash, backpack, _uid, def_id, _x, _y, _rotated)
	if plan.is_empty():
		return
	inventory.apply_drop_between(stash, backpack, _uid, def_id, _rotated, plan)
