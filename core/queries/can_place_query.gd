class_name CanPlaceQuery
extends GxQuery
## 只读问题：def_id 以左上角 (x, y) 能否放进背包（ignore_uid 用于移动自身）。

var _def_id: String
var _x: int
var _y: int
var _ignore_uid: int


func _init(def_id: String, x: int, y: int, ignore_uid: int = -1) -> void:
	_def_id = def_id
	_x = x
	_y = y
	_ignore_uid = ignore_uid


func _on_run() -> Variant:
	var backpack := get_model(BackpackModel) as BackpackModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if backpack == null or inventory == null:
		return false
	return inventory.fits(backpack, _def_id, _x, _y, _ignore_uid)
