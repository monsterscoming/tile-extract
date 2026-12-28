class_name TakeFromStashCommand
extends GxCommand
## 意图：把仓库里 uid 物品取回背包。
## 不带坐标（x < 0）时自动找空位；带坐标时按 (x, y, rotated) 放到指定位置（拖拽落点）。
## 放不下则留在仓库。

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
	else:
		if not inventory.fits(backpack, def_id, _x, _y, -1, _rotated):
			return
		backpack.add_item({"uid": _uid, "def_id": def_id, "x": _x, "y": _y, "rotated": _rotated})
	stash.remove_by_uid(_uid)
