class_name QuestLibrary
extends RefCounted
## 工作票只读数据入口。只允许项目公布的关卡和 RoomLibrary 生成的本地文件名。
const ROOT := "user://work_orders/"
const VERSION := 1
const LIMIT := 262144
const ROOMS := [NightOrders.RELAY, NightOrders.BASIN, NightOrders.TIDAL, NightOrders.EXCHANGE, "res://core/data/sunk_hold.tres"]
static var _custom := {}
static var _loaded := false


static func _folder() -> String:
	var tree := Engine.get_main_loop()
	if DisplayServer.get_name() == "headless" or (tree != null and tree.get_script() != null) or Engine.is_editor_hint():
		# 不在脚本类静态初始化时取时间：--script 和场景载入可能拥有不同的类初始化时机。
		var sandbox := "user://quest_tests/" + str(OS.get_process_id()) + "/"
		if tree != null:
			if not tree.has_meta(&"tile_order_sandbox"):
				tree.set_meta(&"tile_order_sandbox", str(Time.get_ticks_usec()))
			sandbox += str(tree.get_meta(&"tile_order_sandbox")) + "/"
		return sandbox
	return ROOT


static func is_room_key(key: String) -> bool:
	if key in ROOMS:
		return true
	var name := key.get_file().get_basename()
	return name.length() == 64 and name.is_valid_hex_number(false) and key == RoomLibrary.ROOT + name + ".cfg"


static func room_key(value: RaidRoom) -> String:
	if value == null:
		return ""
	if value.resource_path in ROOMS:
		return value.resource_path
	return value.get_meta(&"map_key", "")


static func room(key: String) -> RaidRoom:
	if not is_room_key(key):
		return null
	return RoomLibrary.load_path(key)


static func stage(task: Dictionary, progress: int) -> Dictionary:
	var stages: Array = task.get("stages", [])
	return stages[progress] if progress >= 0 and progress < stages.size() else {}


static func objective(task: Dictionary, progress: int) -> String:
	var current := stage(task, progress)
	if current.is_empty():
		return "已完成全部阶段" if task.get("metric") == "stages" else str(task.get("objective", ""))
	var map := room(current.map)
	return "%s · %s" % [map.title if map != null else "地图不可用", current.objective]


static func all_tasks() -> Array:
	_ensure_loaded()
	var result: Array = []
	for task: Dictionary in OperationsCatalog.TASKS:
		if task.kind == "主线":
			result.append(task)
	result.append_array(NightOrders.TASKS)
	result.append_array(_custom.values())
	for task: Dictionary in OperationsCatalog.TASKS:
		if task.kind != "主线":
			result.append(task)
	return result


static func extra(id: String) -> Dictionary:
	for entry: Dictionary in NightOrders.TASKS:
		if entry.id == id:
			return entry
	_ensure_loaded()
	return _custom.get(id, {})


static func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 48 or id in ["con", "prn", "aux", "nul"]:
		return false
	for ch: String in id:
		if not "abcdefghijklmnopqrstuvwxyz_0123456789".contains(ch):
			return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == int(value)


static func _coords(d: Dictionary) -> bool:
	return _integer(d.get("x"), -1, 127) and _integer(d.get("y"), -1, 95)


static func _text(d: Dictionary, key: String, limit: int) -> bool:
	return d.get(key) is String and not d[key].strip_edges().is_empty() and d[key].length() <= limit


static func _structure(task: Dictionary) -> String:
	if not task.get("id") is String or not _valid_id(task.id):
		return "编号限 1 至 48 位小写英文、数字与下划线"
	if not task.get("kind") is String or not task.get("metric") is String or not task.get("requires") is String:
		return "任务类型及前置编号必须为文本"
	if task.kind not in ["支线", "委托"] or task.metric != "stages":
		return "任务类型或前置编号无效"
	if not _text(task, "title", 32) or not _text(task, "department", 16) or not _text(task, "brief", 240) or not _text(task, "objective", 80):
		return "请填写标题、部门、简述、总目标（长度上限为 32、16、240、80 字）"
	if not _integer(task.get("reward"), 0, 99999):
		return "信用报酬限 0 至 99999"
	if not task.get("stages") is Array or not _integer(task.get("target"), 1, 32) or task.stages.size() != int(task.target):
		return "流程需要 1 至 32 个阶段，且总数正确"
	for raw: Variant in task.stages:
		if not raw is Dictionary or not _text(raw, "objective", 80) or not raw.get("goal") is String or raw.goal not in QuestLayers.GOALS or not _coords(raw):
			return "阶段需填写目标（最多 80 字）并指定有效坐标与类型"
		if not raw.get("map") is String or not is_room_key(raw.map) or raw.map in [NightOrders.EXCHANGE, "res://core/data/sunk_hold.tres"]:
			return "阶段必须选择可出击的主图"
		if not raw.get("ops") is Array or raw.ops.size() > 256 or not raw.get("line", "") is String:
			return "阶段改动不得超过 256 项，台词必须是文本"
		for op: Variant in raw.ops:
			if not op is Dictionary or not _coords(op) or not op.get("value") is String or not op.get("kind") is String:
				return "点位需要有效坐标和参数"
			if op.kind not in RaidRoom.EXTRAS and op.kind not in ["hide", "portal", "item"]:
				return "未知画笔"
			if op.kind == "item" and not _text(op, "value", 28):
				return "请输入 1 至 28 字的任务物名"
			if op.kind == "portal" and not is_room_key(op.value):
				return "副本标识无效"
	return ""


static func _reserved(id: String) -> bool:
	for entry: Dictionary in OperationsCatalog.TASKS + NightOrders.TASKS:
		if entry.id == id:
			return true
	return false


static func validate(task: Dictionary) -> String:
	var error := _structure(task)
	if not error.is_empty():
		return error
	var seen := {task.id:true}
	var previous: String = task.requires
	while not previous.is_empty():
		if seen.has(previous):
			return "前置任务不能循环依赖"
		seen[previous] = true
		var prior := OperationsCatalog.task(previous)
		if prior.is_empty():
			return "前置任务不存在：" + previous
		previous = prior.requires
	for i: int in range(task.stages.size()):
		var step: Dictionary = task.stages[i]
		var map := room(step.map)
		if map == null or not map.problem().is_empty():
			return "第 %d 阶段：主图不可用" % (i + 1)
		error = QuestLayers.validate_stage(map, step)
		if not error.is_empty():
			return "第 %d 阶段：%s" % [i + 1, error]
	return ""


static func _ensure_loaded() -> void:
	if not _loaded:
		reload()


static func reload() -> void:
	_custom.clear()
	_loaded = true
	var folder := _folder()
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name: String in DirAccess.get_files_at(folder):
		if not name.ends_with(".json") or name == NarrativePack.FILE:
			continue
		var task := _read(folder + name)
		if task.is_empty() or name != "order_" + task.id + ".json" or _reserved(task.id):
			push_warning("无法识别的工作票，已跳过：" + name)
			continue
		_custom[task.id] = task
	var bundle := NarrativePack.load_store(folder)
	if bundle.has("error"):
		push_warning("叙事任务库读取失败：" + str(bundle.error))
		return
	for id: String in bundle.orders:
		if _custom.has(id):
			push_warning("本地工单编号与叙事库冲突：" + id)
			continue
		_custom[id] = bundle.orders[id]


static func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > LIMIT:
		return {}
	var parser := JSON.new()
	if parser.parse(f.get_as_text()) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or not _integer(data.get("version"), VERSION, VERSION) or not data.get("task") is Dictionary:
		return {}
	var task: Dictionary = data.task
	if task.has("requires_all") or not _structure(task).is_empty():
		return {}
	# 只检查结构；已接工单的自制地图暂时移走时不破坏整份玩家档案。
	task.target = int(task.target)
	task.reward = int(task.reward)
	for step: Dictionary in task.stages:
		step.x = int(step.x)
		step.y = int(step.y)
		for op: Dictionary in step.ops:
			op.x = int(op.x)
			op.y = int(op.y)
	return task


static func save_task(task: Dictionary) -> String:
	var problem := validate(task)
	if not problem.is_empty():
		return problem
	if _reserved(task.id):
		return "原版工单只能复制，不能覆盖"
	_ensure_loaded()
	if _custom.get(task.id, {}).has("requires_all") or task.has("requires_all"):
		return "请在叙事工坊修改并重新导出游戏包"
	var folder := _folder()
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return "无法建立工单目录"
	var path: String = folder + "order_" + str(task.id) + ".json"
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return "无法写入工作票"
	file.store_string(JSON.stringify({"version":VERSION, "task":task}, "\t", true, true))
	file.flush()
	var status := file.get_error()
	file.close()
	var loaded := _read(tmp)
	if status != OK or loaded.is_empty() or loaded.id != task.id:
		return "文件回读失败或超过 256 KiB，原工单未改动"
	if DirAccess.rename_absolute(tmp, path) != OK:
		return "工单替换失败，请检查文件权限"
	_custom[task.id] = loaded
	return ""
