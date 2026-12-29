class_name RigModel
extends GxModel
## 四个独立的 1×1 物品网格（主武器 / 护具 / 核心 / 背包），始终持有物品自身的 UID。
const PORTS := ["weapon", "armor", "core", "pack"]
const PACK_PORT := 3
var sockets: Array[GridModel] = []
var issued := false
var revision := GxBindableProperty.new(0)


func _init() -> void:
	for _i: int in range(PORTS.size()):
		var socket := GridModel.new()
		socket.width = 1
		socket.height = 1
		sockets.append(socket)


## 前三槽（主武器 / 护具 / 核心）→ BattleModel.kit；背包槽不参与。
func current() -> Vector3i:
	var slots := Vector3i(-1, -1, -1)
	for i: int in range(3):
		var items := sockets[i].get_items()
		if not items.is_empty():
			var gear := FieldKit.lookup(items[0]["def_id"])
			if gear.x == i:
				slots[i] = gear.y
	return slots


## 背包槽当前档位；空槽返回 -1。
func current_pack() -> int:
	if sockets.size() <= PACK_PORT:
		return -1
	var items := sockets[PACK_PORT].get_items()
	if items.is_empty():
		return -1
	var gear := FieldKit.lookup(String(items[0].get("def_id", "")))
	if gear.x == PACK_PORT:
		return gear.y
	return -1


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
