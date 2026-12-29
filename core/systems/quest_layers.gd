class_name QuestLayers
extends RefCounted
## 无状态投影。主图资源永不写入；每张工作票先在独立候选中试铺，整张成功才采纳。
const BOXES := ["white", "green", "blue", "purple", "gold"]
const GOALS := ["collect", "talk", "search", "visit", "extract"]


static func cell(entry: Dictionary) -> Vector2i:
	return Vector2i(int(entry.x), int(entry.y))


static func compose(source: RaidRoom, base: OperationsModel) -> Dictionary:
	var out := {"room": source, "items": {}, "jobs": {}, "reserved": {}, "skipped": []}
	if source == null or base == null:
		return out
	var key := QuestLibrary.room_key(source)
	var queue: Array[String] = base.accepted.duplicate()
	if base.tracked in queue:
		queue.erase(base.tracked)
		queue.push_front(base.tracked)
	for id: String in queue:
		if id in base.claimed:
			continue
		var task := OperationsCatalog.task(id)
		var step := QuestLibrary.stage(task, int(base.progress.get(id, 0)))
		if step.is_empty() or step.map != key:
			continue
		var error := apply(out, step, id)
		if not error.is_empty():
			out.skipped.append("%s：%s" % [task.title, error])
	return out


static func validate_stage(source: RaidRoom, step: Dictionary) -> String:
	var scratch := {"room":source, "items":{}, "jobs":{}, "reserved":{}}
	return apply(scratch, step, "check")


## 输入必须已通过 QuestLibrary 的结构检查。这里负责世界坐标、占位和任务实际可达性。
static func apply(out: Dictionary, step: Dictionary, id: String) -> String:
	var source: RaidRoom = out.room
	var result := source.duplicate(true) as RaidRoom
	result.points = source.features().duplicate(true)
	result.cache_cell = RaidRoom.OFF
	result.melee = RaidRoom.OFF
	result.crossbow = RaidRoom.OFF
	result.sub_portals = source.sub_portals.duplicate(true)
	var items: Dictionary = out.items.duplicate()
	var occupied := {}
	var removed := {}
	var lines := result.rows()
	var bounds := Rect2i(0, 0, lines[0].length(), lines.size())
	for op: Dictionary in step.ops:
		var at := cell(op)
		if out.reserved.has(at):
			return "点位 %s 与其他工单冲突，请优先追踪此单" % at
		if not bounds.has_point(at) or at == result.spawn or at == result.exit_cell or not lines[at.y][at.x] in ["b", "o", "p"]:
			return "不能在 %s 放置或屏蔽" % at
		if occupied.has(at):
			return "同一格不能反复覆盖：%s" % at
		if op.kind == "hide":
			if not (result.points.erase(at) or result.sub_portals.erase(at)):
				return "该格没有可屏蔽的原物件：%s" % at
			removed[at] = true
			continue
		if result.points.has(at) or result.sub_portals.has(at) or items.has(at):
			return "请先屏蔽 %s 的原物件" % at
		occupied[at] = true
		match op.kind:
			"portal":
				if not QuestLibrary.is_room_key(op.value) or op.value == step.map:
					return "副本标识错误或指向自身"
				var sub := QuestLibrary.room(op.value)
				if sub == null or not sub.sub_portals.is_empty() or not sub.problem().is_empty():
					return "副本不可用或含有嵌套入口"
				result.sub_portals[at] = op.value
			"item":
				items[at] = op.value
			_:
				result.points[at] = op.kind
	var target := result.exit_cell if step.goal == "extract" else cell(step)
	if out.reserved.has(target) and step.goal != "extract":
		return "目标 %s 已被其他工单占用，请切换追踪" % target
	var kind: String = result.points.get(target, "")
	if (step.goal == "talk" and kind not in RaidRoom.NEUTRALS) or (step.goal == "search" and kind not in BOXES) or (step.goal == "visit" and not result.sub_portals.has(target)) or (step.goal == "collect" and not items.has(target)):
		return "目标格 %s 与阶段要求不符" % target
	result.quest_cells = items.duplicate()
	var problem := result.problem()
	if not problem.is_empty():
		return problem
	var check_jobs: Dictionary = out.jobs.duplicate()
	check_jobs[id] = {"cell":target, "goal":step.goal, "line":step.get("line", "")}
	var from_spawn := _distances(result, result.spawn)
	var from_exit := _distances(result, result.exit_cell)
	if not from_spawn.has(result.exit_cell):
		return "当前点位阻断撤离路线"
	for job: Dictionary in check_jobs.values():
		var adjacent: bool = job.goal in ["talk", "search"]
		var best := 1000000
		for dir: Vector2i in ([Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN] if adjacent else [Vector2i.ZERO]):
			var p: Vector2i = job.cell + dir
			if from_spawn.has(p) and from_exit.has(p):
				best = mini(best, int(from_spawn[p]) + int(from_exit[p]))
		if best + result.exit_turns + int(job.goal == "visit") > result.turn_limit:
			return "到达目标并撤离的路线不通或回合不足"
	out.room = result
	out.items = items
	out.jobs = check_jobs
	out.reserved.merge(occupied)
	out.reserved.merge(removed)
	if step.goal != "extract":
		out.reserved[target] = true
	return ""


## 保守校验：不假定携带冰罐，不把中立者与实体箱算作通路；动态敌人不视为永久障碍。
static func _distances(room: RaidRoom, start: Vector2i) -> Dictionary:
	var lines := room.rows()
	var bounds := Rect2i(0, 0, lines[0].length(), lines.size())
	var costs := {start:0}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		for dir: Vector2i in BattleModel.DIRS4:
			var at := here + dir
			if not bounds.has_point(at) or costs.has(at):
				continue
			var symbol := lines[at.y][at.x]
			var kind: String = room.points.get(at, "")
			if RaidRoom.is_wall_symbol(symbol) or symbol == "~" or kind in BOXES or kind in RaidRoom.NEUTRALS:
				continue
			costs[at] = int(costs[here]) + 1
			queue.append(at)
	return costs
