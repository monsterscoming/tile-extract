class_name StoreItemCommand
extends GxCommand
## 意图：把背包里 uid 物品存进仓库（仓库是 6×4 网格，与背包同一套规则）。
## 不带坐标（x < 0）→ 自动找空位放入（「全部存入仓库」按钮与旧调用走这条），仓库放不下则什么都不发生；
## 带坐标（x, y, rotated）→ 按指定格子放下（拖拽落点）：落点空 → 普通放入；
##   压到仓库里一件或多件物品 → 交换（自己落到 (x, y)，被压到的搬回背包腾出的空间里）；
##   越界或交换后仓库放不下 → 什么都不发生。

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
	var backpack := get_model(BackpackModel) as BackpackModel
	var stash := get_model(StashModel) as StashModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or stash == null or inventory == null:
		return
	var item: Dictionary = backpack.item_by_uid(_uid)
	if item.is_empty():
		return
	var def_id: String = String(item.get("def_id", ""))
	if _x < 0 or _y < 0:
		if not inventory.auto_place(stash, {"uid": _uid, "def_id": def_id}):
			return
		backpack.remove_by_uid(_uid)
		return
	var plan: Dictionary = inventory.plan_drop_between(backpack, stash, _uid, def_id, _x, _y, _rotated)
	if plan.is_empty():
		return
	inventory.apply_drop_between(backpack, stash, _uid, def_id, _rotated, plan)
