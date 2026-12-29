extends RefCounted
## 任务工单的局内显示快照，不持有模型，不自行判定达标或发奖。
var _library: Variant
var _tasks := {}
var _start := {}
var _seen := {}
var _pending := {}
var _objective_cache := {}


func _init() -> void:
	# 和任务工坊一样按全局类名解析，旧工程没有 QuestLibrary 时仍能打开战斗。
	for info: Dictionary in ProjectSettings.get_global_class_list():
		if info["class"] == &"QuestLibrary":
			_library = load(info.path)
			break


func begin_raid(ops: OperationsModel, battle: BattleModel) -> void:
	_tasks.clear()
	_objective_cache.clear()
	var catalog: Script = OperationsCatalog
	var tasks: Array = _library.all_tasks() if _library != null else catalog.get_script_constant_map().get("TASKS", [])
	for task: Dictionary in tasks:
		_tasks[task.id] = task
	_start = ops.progress.duplicate()
	_seen = _start.duplicate()
	_pending = _done(battle).duplicate()


func _done(battle: BattleModel) -> Dictionary:
	return battle.get("quest_done") if "quest_done" in battle else {}


func _objective(task: Dictionary, progress: int) -> String:
	if _library == null:
		return String(task.get("objective", ""))
	var key := "%s:%d" % [task.id, progress]
	if not _objective_cache.has(key):
		_objective_cache[key] = _library.objective(task, progress)
	return String(_objective_cache[key])


## 同一阶段可能进出副本多次，不能因重建 HUD 重复报喜。
func changes(ops: OperationsModel, battle: BattleModel) -> Array[String]:
	var lines: Array[String] = []
	if not battle.report.is_empty():
		return lines
	var done := _done(battle)
	for id: String in ops.accepted:
		if not _tasks.has(id):
			continue
		var task: Dictionary = _tasks[id]
		var now := int(ops.progress.get(id, 0))
		# 已当面交付的报酬由原 task 日志反馈，不再弹第二条。
		if id in ops.claimed:
			continue
		if now > int(_seen.get(id, 0)):
			lines.append("%s  %d/%d" % [task.title, now, task.target])
		elif done.get(id, false) and not _pending.get(id, false) and now < int(task.target):
			lines.append("%s · 待撤离" % task.title)
		_seen[id] = now
		if done.get(id, false):
			_pending[id] = true
	return lines


func tracked(ops: OperationsModel, battle: BattleModel) -> Dictionary:
	var id := ops.tracked
	if not _tasks.has(id) or id not in ops.accepted or id in ops.claimed:
		return {}
	var task: Dictionary = _tasks[id]
	var progress := int(ops.progress.get(id, 0))
	var total := maxi(1, int(task.target))
	var pending := progress < total and battle.report.is_empty() and bool(_done(battle).get(id, false))
	var icon := "task"
	var objective := ops.status(id) if progress >= total else _objective(task, progress)
	if progress >= total:
		icon = "check"
	elif pending:
		icon = "extract"
		objective = "本阶段已达标，安全撤离后记入进度。\n" + objective
	else:
		var stages: Array = task.get("stages", [])
		if progress >= 0 and progress < stages.size():
			var stage: Dictionary = stages[progress]
			icon = String(stage.get("goal", "task"))
			var note := _known_target(battle, stage, icon)
			if not note.is_empty():
				objective += "\n已探明 · " + note
	var count := "%d/%d" % [progress, total]
	var title := "%s    %s" % [task.title, count]
	return {"title":title, "objective":objective, "tip":title + "\n" + objective,
		"icon":icon, "count":count, "pending":pending, "fraction":float(progress) / total}


func _known_target(battle: BattleModel, stage: Dictionary, kind: String) -> String:
	if battle.in_sub_room() or not "quest_targets" in battle:
		return ""
	var cell := Vector2i(int(stage.get("x", -1)), int(stage.get("y", -1)))
	if kind == "extract":
		cell = battle.exit_cell
	var targets: Dictionary = battle.get("quest_targets")
	if not battle.in_bounds(cell) or not battle.known(cell) or targets.get(cell, "") != kind:
		return ""
	if kind == "collect" and "quest_items" in battle:
		var items: Dictionary = battle.get("quest_items")
		return String(items.get(cell, ""))
	return String({"talk":"相邻交谈", "search":"搜完容器", "visit":"进入副本", "extract":"驻留信标"}.get(kind, ""))


## 只以行动结束事件处理后的账面进度为准，不能把 quest_done 当作已经入账。
func settlement(ops: OperationsModel, battle: BattleModel, success: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	var done := _done(battle)
	for id: String in _tasks:
		var task: Dictionary = _tasks[id]
		var progress := int(ops.progress.get(id, 0))
		if progress > int(_start.get(id, 0)):
			var text := "%s  %d/%d" % [task.title, progress, task.target]
			if progress < int(task.target) and task.get("metric") == "stages":
				text += "\n下一阶段 · " + _objective(task, progress)
			elif progress >= int(task.target):
				text += "  ·  " + ops.status(id)
			lines.append(text)
		elif not success and (done.get(id, false) or _pending.get(id, false)):
			lines.append("%s · 未撤离，阶段未记入" % task.title)
		elif success and id in ops.accepted and ops.status(id) == "可领取":
			lines.append("可领取 · " + String(task.title))
	return lines
