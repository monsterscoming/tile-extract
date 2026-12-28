class_name LootModel
extends GxModel
## 搜刮状态：当前容器、搜索进度（done/total）、已用回合、待拾取物品、随机源。

var revision := GxBindableProperty.new(0)
## 当前容器等级；空字符串表示还没开始搜索。
var container_tier := GxBindableProperty.new("")

var turns_used := 0
var search_total := 0
var search_done := 0

var rng := RandomNumberGenerator.new()
var _pending: Array[Dictionary] = []
var _next_uid := 1


func new_uid() -> int:
	var uid: int = _next_uid
	_next_uid += 1
	return uid


func begin_search(tier: String, total_turns: int) -> void:
	container_tier.set_value(tier)
	search_total = total_turns
	search_done = 0
	_bump()


func is_searching() -> bool:
	return String(container_tier.get_value()) != "" and search_total > 0


func is_search_complete() -> bool:
	return search_total > 0 and search_done >= search_total


## 推进 1 回合：进度 +1、已用回合 +1，返回新的进度值。
func advance_search() -> int:
	search_done += 1
	turns_used += 1
	_bump()
	return search_done


func get_pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _pending:
		out.append(item.duplicate())
	return out


func add_pending(item: Dictionary) -> void:
	_pending.append({
		"uid": int(item.get("uid", 0)),
		"def_id": String(item.get("def_id", "")),
	})
	_bump()


func remove_pending_at(index: int) -> void:
	if index < 0 or index >= _pending.size():
		return
	_pending.remove_at(index)
	_bump()


func reset_run() -> void:
	container_tier.set_value("")
	turns_used = 0
	search_total = 0
	search_done = 0
	_pending.clear()
	_bump()


func _bump() -> void:
	revision.set_value(int(revision.get_value()) + 1)
