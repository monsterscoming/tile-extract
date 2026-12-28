class_name BackpackModel
extends GxModel
## 背包状态：6×4 网格里每个物品的占位（x,y 为左上角；尺寸与品质查 LootCatalog）。
## 只存状态与读写方法；能不能放、放到哪由 InventorySystem / Query 判断。

const WIDTH := 6
const HEIGHT := 4

## 每次变化 +1：视图 bind 它，就能在任意改动后重画。
var revision := GxBindableProperty.new(0)

var _items: Array[Dictionary] = []


func get_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _items:
		out.append(item.duplicate())
	return out


func item_by_uid(uid: int) -> Dictionary:
	for item: Dictionary in _items:
		if int(item.get("uid", -1)) == uid:
			return item.duplicate()
	return {}


func add_item(item: Dictionary) -> void:
	_items.append({
		"uid": int(item.get("uid", 0)),
		"def_id": String(item.get("def_id", "")),
		"x": int(item.get("x", 0)),
		"y": int(item.get("y", 0)),
		"rotated": bool(item.get("rotated", false)),
	})
	_bump()


## 移除并返回被移除的物品；没有该 uid 时返回空字典。
func remove_by_uid(uid: int) -> Dictionary:
	for i: int in range(_items.size()):
		if int(_items[i].get("uid", -1)) == uid:
			var removed: Dictionary = _items[i]
			_items.remove_at(i)
			_bump()
			return removed
	return {}


func set_position(uid: int, x: int, y: int, rotated: bool = false) -> void:
	for i: int in range(_items.size()):
		if int(_items[i].get("uid", -1)) == uid:
			_items[i]["x"] = x
			_items[i]["y"] = y
			_items[i]["rotated"] = rotated
			_bump()
			return


func clear() -> void:
	_items.clear()
	_bump()


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
