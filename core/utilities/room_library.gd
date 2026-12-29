class_name RoomLibrary
extends RefCounted
## 只载入本游戏的配置数据，不执行外来脚本。自制图保存在用户数据目录。
const ROOT := "user://sectors/"


## 按路径读取一个关卡资源：自制图走 RoomLibrary.read（.cfg），内置 / 导出图走 ResourceLoader（.tres）。
## 读不到或不是 RaidRoom 返回 null（副本入口校验与进入副本命令共用）。
static func load_path(path: String) -> RaidRoom:
	var trimmed: String = path.strip_edges()
	if trimmed.is_empty():
		return null
	if trimmed.ends_with(".cfg"):
		return read(trimmed)
	if not ResourceLoader.exists(trimmed):
		return null
	var res: Resource = ResourceLoader.load(trimmed)
	if res is RaidRoom:
		return res as RaidRoom
	return null


static func load_local() -> Array[RaidRoom]:
	var result: Array[RaidRoom] = []
	if not DirAccess.dir_exists_absolute(ROOT):
		return result
	for entry: String in DirAccess.get_files_at(ROOT):
		if not entry.ends_with(".cfg"):
			continue
		var r := read(ROOT + entry)
		if r != null:
			result.append(r)
	return result


static var _reading: Dictionary = {}


static func read(path: String) -> RaidRoom:
	# A→A、A→B→A 和过深的本地副本链必须在进入下一轮 problem() 前拒绝。
	var key := path.simplify_path().to_lower()
	if _reading.has(key) or _reading.size() >= 2:
		return null
	_reading[key] = true
	var result := _read_checked(path)
	_reading.erase(key)
	return result


static func _read_checked(path: String) -> RaidRoom:
	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("meta", "version", 0) != 1:
		return null
	var r := RaidRoom.new()
	r.melee = RaidRoom.OFF
	r.crossbow = RaidRoom.OFF
	r.cache_cell = RaidRoom.OFF
	r.set_meta(&"map_key", path)
	for key: String in ["title", "brief", "terrain", "spawn", "exit_cell", "turn_limit", "exit_turns", "points", "regions", "accent"]:
		var value: Variant = file.get_value("room", key, null)
		if typeof(value) != typeof(r.get(key)):
			return null
		r.set(key, value)
	# 群落绑定是 v0.8 新增字段：旧存档没有这一项，缺省为空即可（不判失败）。
	var biomes: Variant = file.get_value("room", "region_biomes", {})
	if biomes is Dictionary:
		r.region_biomes = biomes
	# 回合道具数量是 v0.9 新增字段：旧存档没有这一项，保留默认值（3）。用 -1 做缺省哨兵（int 类型）。
	var pickups_raw: Variant = file.get_value("room", "turn_pickups", -1)
	if pickups_raw is int and int(pickups_raw) >= 0:
		r.turn_pickups = int(pickups_raw)
	# 副本入口是 v1.0 新增字段：旧存档没有这一项，缺省为空。
	var portals: Variant = file.get_value("room", "sub_portals", {})
	if portals is Dictionary:
		r.sub_portals = portals
	# 撤离条件是 v1.1 新增字段：旧存档没有这一项，缺省为空（无条件开放）。
	var conditions: Variant = file.get_value("room", "exit_conditions", [])
	if conditions is Array:
		var cond_list: Array = []
		for raw: Variant in conditions:
			if raw is Dictionary:
				cond_list.append((raw as Dictionary).duplicate(true))
		r.exit_conditions = cond_list
	# 天气是 v1.3 新增字段：旧存档没有这一项，缺省晴朗（clear）。
	var weather_raw: Variant = file.get_value("room", "weather", WeatherCatalog.DEFAULT_ID)
	if weather_raw is String and WeatherCatalog.has_weather(String(weather_raw)):
		r.weather = String(weather_raw)
	return r if not r.title.strip_edges().is_empty() and r.problem().is_empty() else null


static func store(r: RaidRoom, folder := ROOT) -> Error:
	if r == null or r.title.strip_edges().is_empty() or not r.problem().is_empty():
		return ERR_INVALID_DATA
	var status := DirAccess.make_dir_recursive_absolute(folder)
	if status != OK:
		return status
	var file := ConfigFile.new()
	file.set_value("meta", "version", 1)
	for key: String in ["title", "brief", "terrain", "spawn", "exit_cell", "turn_limit", "exit_turns", "exit_conditions", "turn_pickups", "weather", "regions", "region_biomes", "sub_portals", "accent"]:
		file.set_value("room", key, r.get(key))
	file.set_value("room", "points", r.features())
	var dest := folder + r.title.sha256_text() + ".cfg"
	status = file.save(dest + ".tmp")
	if status != OK:
		return status
	return DirAccess.rename_absolute(dest + ".tmp", dest)
