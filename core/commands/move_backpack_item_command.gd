class_name MoveBackpackItemCommand
extends GxCommand
## 意图：把背包里 uid 物品挪到左上角 (x, y)，可带旋转状态；不合法（越界/重叠）则什么都不发生。

var _uid: int
var _x: int
var _y: int
var _rotated: bool


func _init(uid: int, x: int, y: int, rotated: bool = false) -> void:
	_uid = uid
	_x = x
	_y = y
	_rotated = rotated


func _on_execute() -> void:
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or inventory == null:
		return
	var item: Dictionary = backpack.item_by_uid(_uid)
	if item.is_empty():
		return
	if not inventory.fits(backpack, String(item.get("def_id", "")), _x, _y, _uid, _rotated):
		return
	backpack.set_position(_uid, _x, _y, _rotated)
