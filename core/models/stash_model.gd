class_name StashModel
extends GxModel
## 仓库状态：带出物 / 待带出物的存放处（列表，不占格）。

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
	})
	_bump()


func remove_by_uid(uid: int) -> Dictionary:
	for i: int in range(_items.size()):
		if int(_items[i].get("uid", -1)) == uid:
			var removed: Dictionary = _items[i]
			_items.remove_at(i)
			_bump()
			return removed
	return {}


func clear() -> void:
	_items.clear()
	_bump()


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
