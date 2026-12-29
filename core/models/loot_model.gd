class_name LootModel
extends GxModel
## 搜刮状态：每个容器各自记录 等级 / 总回合 / 进度 / 是否搜完 / 自己的战利品格（GridModel，6×4）。
## 容器战利品格与背包、仓库走同一套 InventorySystem 摆放逻辑（占格、旋转）。
## active_container_id 是"当前打开的容器"。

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
		_containers.append({
			"id": id,
			"tier": tier,
			"total": total_turns,
			"done": 0,
			"searched": false,
			"grid": GridModel.new(),
		})
	else:
		container["tier"] = tier
		container["total"] = total_turns
	_bump()


func set_active_container(id: int) -> void:
	if _find(id).is_empty():
		return
	active_container_id.set_value(id)
	_bump()


## 容器的公开信息副本（不含内部格子实例）。
func get_container(id: int) -> Dictionary:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return {}
	return {
		"id": int(container.get("id", 0)),
		"tier": String(container.get("tier", "")),
		"total": int(container.get("total", 0)),
		"done": int(container.get("done", 0)),
		"searched": bool(container.get("searched", false)),
	}


func get_containers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for container: Dictionary in _containers:
		out.append(get_container(int(container.get("id", -1))))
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


## 标记容器已搜完（之后再次打开只显示它的格子，不再消耗回合）。
func complete_container(id: int) -> void:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return
	container["searched"] = true
	_bump()


## 容器自己的战利品格实例（Command / System 用它按同一套 InventorySystem 规则摆物品；视图请用 get_loot 拿副本）。
func get_loot_grid(id: int) -> GridModel:
	var container: Dictionary = _find(id)
	if container.is_empty():
		return null
	var grid_raw: Variant = container.get("grid", null)
	if grid_raw is GridModel:
		var grid: GridModel = grid_raw
		return grid
	return null


## 这个容器格子的物品副本列表。
func get_loot(id: int) -> Array[Dictionary]:
	var grid: GridModel = get_loot_grid(id)
	if grid == null:
		return []
	return grid.get_items()


## 清空进度与战利品格（容器注册保留，进度归零、重新变成"未搜索"）。
func reset_run() -> void:
	for container: Dictionary in _containers:
		container["done"] = 0
		container["searched"] = false
		var grid: GridModel = get_loot_grid(int(container.get("id", -1)))
		if grid != null:
			grid.clear()
	turns_used = 0
	active_container_id.set_value(-1)
	_bump()


## 移除一个容器（战斗重置时清理上一局的死亡宝箱用；主场景常驻容器不受影响）。
func remove_container(id: int) -> void:
	for i: int in range(_containers.size()):
		if int(_containers[i].get("id", -1)) == id:
			_containers.remove_at(i)
			if int(active_container_id.get_value()) == id:
				active_container_id.set_value(-1)
			_bump()
			return


## 移除所有 id >= min_id 的容器（死亡宝箱容器 id 从 BattleModel.CHEST_CONTAINER_BASE 起，
## 一局结束时一次性清掉，不动主场景注册的 0..N 常驻容器）。
func remove_containers_from(min_id: int) -> void:
	var changed: bool = false
	var i: int = _containers.size() - 1
	while i >= 0:
		var cid: int = int(_containers[i].get("id", -1))
		if cid >= min_id:
			if int(active_container_id.get_value()) == cid:
				active_container_id.set_value(-1)
			_containers.remove_at(i)
			changed = true
		i -= 1
	if changed:
		_bump()


## 捕获所有容器状态（主图进副本前存快照；退出时原样恢复）。_next_uid 不进快照——道具 uid 保持单调递增，
## 避免副本里新捡的物品（已进背包）与恢复后的新 uid 撞车。
func capture_raid_snapshot() -> Dictionary:
	var containers: Array[Dictionary] = []
	for container: Dictionary in _containers:
		var grid: GridModel = get_loot_grid(int(container.get("id", -1)))
		containers.append({
			"id": int(container.get("id", 0)),
			"tier": String(container.get("tier", "")),
			"total": int(container.get("total", 0)),
			"done": int(container.get("done", 0)),
			"searched": bool(container.get("searched", false)),
			"items": grid.get_items() if grid != null else [],
		})
	return {"containers": containers, "turns_used": turns_used, "active": int(active_container_id.get_value())}


## 用快照替换当前全部容器（进度 / 是否搜完 / 格子里的物品）；active_container_id 复位到快照值。
func restore_raid_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	_containers.clear()
	var raw_list: Variant = snap.get("containers", [])
	if raw_list is Array:
		for raw: Variant in raw_list:
			if not (raw is Dictionary):
				continue
			var entry: Dictionary = raw
			var grid := GridModel.new()
			var raw_items: Variant = entry.get("items", [])
			if raw_items is Array:
				for item: Variant in raw_items:
					if item is Dictionary:
						grid.add_item(item)
			_containers.append({
				"id": int(entry.get("id", -1)),
				"tier": String(entry.get("tier", "")),
				"total": int(entry.get("total", 0)),
				"done": int(entry.get("done", 0)),
				"searched": bool(entry.get("searched", false)),
				"grid": grid,
			})
	turns_used = int(snap.get("turns_used", 0))
	active_container_id.set_value(int(snap.get("active", -1)))
	_bump()


func _find(id: int) -> Dictionary:
	for container: Dictionary in _containers:
		if int(container.get("id", -1)) == id:
			return container
	return {}


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
