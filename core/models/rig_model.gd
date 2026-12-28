class_name RigModel
extends GxModel
## 三个独立的 1×1 物品网格，始终持有物品自身的 UID。
const PORTS := ["weapon", "armor", "core"]
var sockets: Array[GridModel] = []
var issued := false
var revision := GxBindableProperty.new(0)


func _init() -> void:
	for i: int in range(3):
		var socket := GridModel.new()
		socket.width = 1
		socket.height = 1
		sockets.append(socket)


func current() -> Vector3i:
	var slots := Vector3i(-1, -1, -1)
	for i: int in range(3):
		var items := sockets[i].get_items()
		if not items.is_empty():
			var gear := FieldKit.lookup(items[0]["def_id"])
			if gear.x == i:
				slots[i] = gear.y
	return slots


func notify_changed() -> void:
	revision.set_value(int(revision.get_value()) + 1)


func accepts(from: String, to: String, id: String, plan: Dictionary) -> bool:
	if plan.is_empty() or from == to:
		return false
	var src := PORTS.find(from)
	var dst := PORTS.find(to)
	if dst >= 0 and FieldKit.lookup(id).x != dst:
		return false
	if src >= 0:
		for other: Dictionary in plan.get("placements", []):
			if FieldKit.lookup(other["def_id"]).x != src:
				return false
	return true
