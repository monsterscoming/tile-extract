class_name GridModel
extends GxModel
## 通用网格库存模型：背包 / 仓库 / 容器战利品格 共用同一套占格与摆放规则。
## 物品字典：{uid, def_id, x, y, rotated}；尺寸由 LootCatalog.item_size(def_id, rotated) 给出。
## 只存状态与读写方法；能不能放、放哪由 InventorySystem 判断。

const DEFAULT_WIDTH := 6
const DEFAULT_HEIGHT := 4

var width: int = DEFAULT_WIDTH
var height: int = DEFAULT_HEIGHT
## 每次变化 +1：视图 bind 它，就能在任意改动后重画。
var revision := GxBindableProperty.new(0)

var _items: Array[Dictionary] = []


func get_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _items:
		out.append(item.duplicate())
	return out


func item_count() -> int:
	return _items.size()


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
