class_name RoomLibrary
extends RefCounted
## 只载入本游戏的配置数据，不执行外来脚本。自制图保存在用户数据目录。
const ROOT := "user://sectors/"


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


static func read(path: String) -> RaidRoom:
	var file := ConfigFile.new()
	if file.load(path) != OK or file.get_value("meta", "version", 0) != 1:
		return null
	var r := RaidRoom.new()
	r.melee = RaidRoom.OFF
	r.crossbow = RaidRoom.OFF
	r.cache_cell = RaidRoom.OFF
	for key: String in ["title", "brief", "terrain", "spawn", "exit_cell", "turn_limit", "exit_turns", "points", "regions", "accent"]:
		var value: Variant = file.get_value("room", key, null)
		if typeof(value) != typeof(r.get(key)):
			return null
		r.set(key, value)
	return r if not r.title.strip_edges().is_empty() and r.problem().is_empty() else null


static func store(r: RaidRoom, folder := ROOT) -> Error:
	if r == null or r.title.strip_edges().is_empty() or not r.problem().is_empty():
		return ERR_INVALID_DATA
	var status := DirAccess.make_dir_recursive_absolute(folder)
	if status != OK:
		return status
	var file := ConfigFile.new()
	file.set_value("meta", "version", 1)
	for key: String in ["title", "brief", "terrain", "spawn", "exit_cell", "turn_limit", "exit_turns", "regions", "accent"]:
		file.set_value("room", key, r.get(key))
	file.set_value("room", "points", r.features())
	var dest := folder + r.title.sha256_text() + ".cfg"
	status = file.save(dest + ".tmp")
	if status != OK:
		return status
	return DirAccess.rename_absolute(dest + ".tmp", dest)
