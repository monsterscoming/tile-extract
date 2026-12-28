class_name LootModel
extends GxModel
## 搜刮状态：每个容器各自记录 等级 / 总回合 / 进度 / 是否搜完 / 自己的物品列表。
## active_container_id 是"当前打开的容器"——界面只显示它的列表。
## 只存状态与读写方法；开容器、推进回合、抽战利品的规则在 Command / System。

var revision := GxBindableProperty.new(0)
var active_container_id := GxBindableProperty.new(-1)

var turns_used := 0
var rng := RandomNumberGenerator.new()
var _next_uid := 1
var _containers: Array[Dictionary] = []


func new_uid() -> int:
	var uid: int = _next_uid
	_next_uid += 1
	return uid


## 注册一个容器（同 id 已存在时只更新等级与总回合，不重置进度）。
func register_container(id: int, tier: String, total_turns: int) -> void:
	var container: Dictionary = _find(id)
	if container.is_empty():
		_containers.append({"id": id, "tier": tier, "total": total_turns, "done": 0, "searched": false, "loot": []})
	else:
		container["tier"] = tier
		container["total"] = total_turns
	_bump()


func set_active_container(id: int) -> void:
	if _find(id).is_empty():
		return
	active_container_id.set_value(id)
	_bump()


func get_container(id: int) -> Dictionary:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return {}
	return container.duplicate(true)


func get_containers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for container: Dictionary in _containers:
		out.append(container.duplicate(true))
	return out


func get_active_container() -> Dictionary:
	return get_container(int(active_container_id.get_value()))


## 这个容器是否还在搜（未搜完且还有进度）。
func is_searching(id: int) -> bool:
	var container: Dictionary = _find(id)
	if container.is_empty() or bool(container.get("searched", false)):
		return false
	return int(container.get("total", 0)) > 0 and int(container.get("done", 0)) < int(container.get("total", 0))


## 推进 1 格：done +1、已用回合 +1，返回新的 done。
func advance_search(id: int) -> int:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return 0
	container["done"] = int(container.get("done", 0)) + 1
	turns_used += 1
	_bump()
	return int(container["done"])


## 标记容器已搜完（之后再次打开只显示它的列表，不再消耗回合）。
func complete_container(id: int) -> void:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return
	container["searched"] = true
	_bump()


## 这个容器自己的物品列表（已搜出、还没放进背包的）。
func get_loot(id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var container: Dictionary = _find(id)
	if container.is_empty():
		return out
	var loot_raw: Variant = container.get("loot", null)
	if loot_raw is Array:
		var loot: Array = loot_raw
		for item: Dictionary in loot:
			out.append(item.duplicate())
	return out


func add_loot(id: int, item: Dictionary) -> void:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return
	var loot_raw: Variant = container.get("loot", null)
	if not (loot_raw is Array):
		return
	var loot: Array = loot_raw
	loot.append({"uid": int(item.get("uid", 0)), "def_id": String(item.get("def_id", ""))})
	_bump()


func remove_loot_at(id: int, index: int) -> void:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return
	var loot_raw: Variant = container.get("loot", null)
	if not (loot_raw is Array):
		return
	var loot: Array = loot_raw
	if index < 0 or index >= loot.size():
		return
	loot.remove_at(index)
	_bump()


## 清空进度与物品（容器注册保留，进度归零、重新变成"未搜索"）。
func reset_run() -> void:
	for container: Dictionary in _containers:
		container["done"] = 0
		container["searched"] = false
		container["loot"] = []
	turns_used = 0
	active_container_id.set_value(-1)
	_bump()


func _find(id: int) -> Dictionary:
	for container: Dictionary in _containers:
		if int(container.get("id", -1)) == id:
			return container
	return {}


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
