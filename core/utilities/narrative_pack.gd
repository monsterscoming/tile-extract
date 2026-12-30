class_name NarrativePack
extends RefCounted
## 只处理工坊专用的声明式工作票。主线电话、叙事笔记、玩家档案不属于交换格式。
const FORMAT := "tile-extract.orders"
const FILE := "narrative.bundle.json"
const MAX_BYTES := 2097152
const STORE_BYTES := 8388608
const MAX_TASKS := 200


static func map_catalog(maps: Array[RaidRoom]) -> Dictionary:
	var data := {"format":"tile-extract.maps", "version":1, "rooms":[], "reserved":[]}
	for t: Dictionary in OperationsCatalog.TASKS + NightOrders.TASKS:
		data.reserved.append(t.id)
	var seen := {}
	for room: RaidRoom in maps:
		var key := QuestLibrary.room_key(room)
		if seen.has(key) or not QuestLibrary.is_room_key(key):
			continue
		seen[key] = true
		var child := key in [NightOrders.EXCHANGE, "res://core/data/sunk_hold.tres"]
		var points := []
		var features := room.features()
		for pos: Vector2i in features:
			points.append({"x":pos.x, "y":pos.y, "kind":features[pos]})
		for pos: Vector2i in room.sub_portals:
			points.append({"x":pos.x, "y":pos.y, "kind":"portal", "value":room.sub_portals[pos]})
		data.rooms.append({"key":key, "title":room.title, "rows":Array(room.rows()), "points":points,
			"main":not child, "sub":child or (key.begins_with(RoomLibrary.ROOT) and room.sub_portals.is_empty()),
			"spawn":{"x":room.spawn.x,"y":room.spawn.y}, "exit":{"x":room.exit_cell.x,"y":room.exit_cell.y}})
	return data


static func dependencies(task: Dictionary) -> Array:
	var first: String = task.get("requires", "")
	return task.get("requires_all", [] if first.is_empty() else [first])


static func _error(text: String) -> Dictionary:
	return {"error":text}


static func _read(path: String, limit: int) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > limit:
		return _error("文件不可读或超过 %d MiB" % (limit / 1048576))
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return _error("第 %d 行：JSON 格式错误" % parser.get_error_line())
	if not parser.data is Dictionary or not parser.data.get("format") is String or parser.data.format != FORMAT:
		return _error("请选择叙事工坊的「导出游戏包」，不是普通叙事备份或地图目录")
	if not QuestLibrary._integer(parser.data.get("version"), 1, 1):
		return _error("不支持的游戏包版本，请用当前叙事工坊重新导出")
	var tasks: Variant = parser.data.get("tasks")
	if not tasks is Array or tasks.is_empty() or tasks.size() > (MAX_TASKS if limit == MAX_BYTES else 1000):
		return _error("任务包为空或超出数量限制")
	var lookup := {}
	for entry: Variant in tasks:
		if not entry is Dictionary:
			return _error("任务必须是对象")
		var problem := QuestLibrary._structure(entry)
		if not problem.is_empty():
			return _error("第 %d 张：%s" % [lookup.size()+1, problem])
		var id: String = entry.id
		if lookup.has(id) or QuestLibrary._reserved(id):
			return _error("编号重复或与内置任务冲突：" + id)
		var deps: Variant = entry.get("requires_all")
		if not deps is Array or deps.size() > 8:
			return _error(id + "：请提供前置列表，最多 8 个")
		var unique := {}
		for p: Variant in deps:
			if not p is String or not QuestLibrary._valid_id(p) or unique.has(p):
				return _error(id + "：前置编号无效或重复")
			unique[p] = true
		if entry.requires != ("" if deps.is_empty() else deps[0]):
			return _error(id + "：前置字段不一致")
		var normalized := {"id":id, "kind":entry.kind, "title":entry.title, "brief":entry.brief,
			"objective":entry.objective, "department":entry.department, "reward":int(entry.reward),
			"requires":entry.requires, "requires_all":deps, "metric":"stages", "target":int(entry.target), "stages":[]}
		for s: Dictionary in entry.stages:
			var ops := []
			for op: Dictionary in s.ops:
				ops.append({"x":int(op.x),"y":int(op.y),"kind":op.kind,"value":op.value})
			var line: String = s.get("line", "")
			if line.length() > 60:
				return _error(id + "：开场白最多 60 字")
			normalized.stages.append({"map":s.map, "goal":s.goal, "x":int(s.x), "y":int(s.y),
				"objective":s.objective, "line":line, "ops":ops})
		lookup[id] = normalized
	var sorted := _topological(lookup)
	if sorted.has("error"):
		return sorted
	return {"orders":lookup,"ids":sorted.ids}


static func _topological(orders: Dictionary) -> Dictionary:
	var degree := {}
	var children := {}
	var pending: Array[String] = []
	for id: String in orders:
		var deps := dependencies(orders[id])
		degree[id] = deps.size()
		if deps.is_empty():
			pending.append(id)
		for parent: String in deps:
			if not orders.has(parent):
				return _error("%s 缺少前置 %s，请导出完整任务线" % [id,parent])
			if not children.has(parent):
				children[parent] = []
			children[parent].append(id)
	var cursor := 0
	while cursor < pending.size():
		for child: String in children.get(pending[cursor], []):
			degree[child] -= 1
			if degree[child] == 0:
				pending.append(child)
		cursor += 1
	if pending.size() != orders.size():
		for id: String in degree:
			if degree[id] > 0:
				return _error("前置任务成环：" + id)
	return {"ids":pending}


static func load_store(folder: String) -> Dictionary:
	var path := folder + FILE
	if not FileAccess.file_exists(path):
		return {"orders":{}}
	return _read(path, STORE_BYTES)


## 不在预览时写文件。确认时重新读包、比对预览、重查主图与锁定状态。
static func preview(path: String, locked: Array) -> Dictionary:
	var input := _read(path, MAX_BYTES)
	if input.has("error"):
		return input
	var old := load_store(QuestLibrary._folder())
	if old.has("error"):
		return _error("已有叙事工单库无法读取，已停止写入：" + str(old.error))
	var merged: Dictionary = old.orders.duplicate(true)
	var counts := [0, 0, 0]
	var titles := PackedStringArray()
	var first := ""
	for id: String in input.ids:
		var task: Dictionary = input.orders[id]
		if not merged.has(id) and not OperationsCatalog.task(id).is_empty():
			return _error("与游戏内自制任务同名：" + id)
		if merged.has(id) and merged[id] == task:
			counts[2] += 1
			continue
		if id in locked:
			return _error("已接取或已完成，不能修改：%s。请在网站更换游戏编号。" % id)
		for i: int in range(task.stages.size()):
			var step: Dictionary = task.stages[i]
			var map := QuestLibrary.room(step.map)
			if map == null or not map.problem().is_empty():
				return _error("%s · 第 %d 阶段：地图不可用，请检查自制关卡" % [task.title,i+1])
			var issue := QuestLayers.validate_stage(map,step)
			if not issue.is_empty():
				return _error("%s · 第 %d 阶段：%s" % [task.title,i+1,issue])
		if first.is_empty():
			first = id
		if titles.size() < 5:
			titles.append("%s  %s  /  %d 阶段" % ["更新" if merged.has(id) else "新增", task.title, task.target])
		counts[int(merged.has(id))] += 1
		merged[id] = task
	if merged.size() > 1000:
		return _error("工坊库累计上限为 1000 张")
	var order := _topological(merged)
	if order.has("error"):
		return order
	var rows := []
	for id: String in order.ids:
		rows.append(merged[id])
	var payload := JSON.stringify({"format":FORMAT, "version":1, "tasks":rows})
	if payload.to_utf8_buffer().size() > STORE_BYTES:
		return _error("工坊库累计上限 8 MiB")
	var report := "新增 %d  ·  更新 %d  ·  相同跳过 %d\n" % counts
	report += "\n".join(titles) + "\n未出现在包中的旧任务保留。"
	return {"summary":report, "payload":payload, "first":first, "counts":counts}


static func commit(path: String, locked: Array, expected: Dictionary) -> String:
	var now := preview(path,locked)
	if now.has("error"):
		return now.error
	if now != expected:
		return "预览后内容发生变化，请重新选择任务包"
	if now.first.is_empty():
		return ""
	var dir := QuestLibrary._folder()
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return "不能创建工作票目录"
	var dest := dir + FILE
	var temp := dest + ".tmp"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file == null:
		return "无法创建导入暂存文件"
	file.store_string(now.payload)
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK or FileAccess.get_file_as_string(temp) != now.payload or _read(temp,STORE_BYTES).has("error"):
		return "写入校验失败，旧工单库未改动"
	if DirAccess.rename_absolute(temp,dest) != OK:
		return "替换失败，请检查工作票目录权限"
	QuestLibrary.reload()
	return ""
