extends GxUtility
## 只有这里接触磁盘。不解析 Variant、资源、脚本路径或用户提供的文件名。
## 先读候选，Command 整体验证后才允许写；绝不能用坏主档去轮换好备份。

const VERSION := 2
const FILE := "user://profile.json"
const MAX_BYTES := 262144
const MAX_INT := 2147483647

var path := ""
var _writable := false
var _rotate := false
var _observed := ""
var _backup_seen := ""
var _last_saved := ""


func _init(test_id: String = "") -> void:
	if not test_id.is_empty():
		if test_id.is_valid_identifier() and test_id.length() <= 80:
			path = "user://profile_tests/%s/profile.json" % test_id
	elif runtime_allowed():
		path = FILE


static func runtime_allowed() -> bool:
	var loop := Engine.get_main_loop()
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless" or loop == null:
		return false
	# --script/-s 可能已经被引擎消费。图形抓图同样使用带脚本的 SceneTree。
	if loop.get_script() != null or not Engine.get_write_movie_path().is_empty():
		return false
	if OS.has_environment("TILEEXTRACT_NO_PROFILE") or OS.has_environment("CI"):
		return false
	return normal_launch(OS.get_cmdline_args()) and normal_launch(OS.get_cmdline_user_args())


static func normal_launch(args: PackedStringArray) -> bool:
	for raw: String in args:
		var arg := raw.to_lower().replace("\\", "/").get_slice("=", 0)
		if arg in ["--script", "-s", "--headless", "--import", "--editor", "-e", "--check-only",
				"--quit", "--quit-after", "--write-movie", "--no-profile", "--ci", "--automation"]:
			return false
		if arg.ends_with(".gd") or arg.contains("/tests/") or arg.contains("/tools/"):
			return false
		if arg.begins_with("--test") or arg.begins_with("--smoke") or arg.begins_with("--shot"):
			return false
		if arg.contains("capture") or arg.contains("screenshot"):
			return false
	return true


## {} 表示损坏；missing 与 blocked 必须区分，避免打开失败被当作新玩家。
func read_candidate(backup: bool) -> Dictionary:
	if path.is_empty() or _writable:
		return {"blocked": "存档尚未启用或已打开"}
	var file := path + (".bak" if backup else "")
	var raw := _read(file)
	var stamp: String = raw.get("stamp", "")
	if backup:
		_backup_seen = stamp
	else:
		_observed = stamp
	if raw.has("missing") or raw.has("blocked"):
		return raw
	return _decode(raw.get("text", ""))


static func _decode(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var envelope: Dictionary = json.data
	var version: Variant = envelope.get("version")
	if not _is_integer(version):
		return {}
	var ver := int(version)
	if ver != VERSION and ver != 1:
		return {"blocked": "存档版本不兼容"}
	var data: Variant = envelope.get("data")
	if not data is Dictionary or not _normalize(data, 0):
		return {}
	var checksum := _checksum(data, ver)
	if not envelope.get("sha256") is String or envelope.get("sha256") != checksum:
		return {}
	return {"data": _migrate(data, ver), "checksum": checksum}


## 只在完整候选通过业务校验或两个文件均不存在时调用。只读恢复不修盘。
func allow_writes(primary_checksum: String) -> void:
	_rotate = not primary_checksum.is_empty()
	_last_saved = primary_checksum
	_writable = not path.is_empty()


func save(data: Dictionary) -> String:
	if not _writable:
		return "存档只读，未覆盖原文件"
	var checksum := _checksum(data, VERSION)
	if checksum == _last_saved:
		if _read(path).get("stamp", "") != _observed:
			return "主存档已改变或不可读，请重新启动游戏"
		return ""
	var text := JSON.stringify({"version": VERSION, "data": data, "sha256": checksum}, "\t")
	var bytes := text.to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return "存档超出大小限制"
	if not DirAccess.dir_exists_absolute(path.get_base_dir()) and DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return "无法创建存档目录"
	var temp := path + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "无法写入临时存档：%s" % error_string(FileAccess.get_open_error())
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	var staged: String = _read(temp).get("text", "")
	if not ok or staged != text or _decode(staged).get("checksum", "") != checksum:
		return "存档写入校验失败，请检查磁盘空间"
	# 乐观冲突检测：拒绝用旧会话覆盖另一进程已经写好的档案。
	if _read(path).get("stamp", "") != _observed:
		return "主存档已改变或不可读，请重新启动游戏"
	var backup := path + ".bak"
	if not _rotate and _read(backup).get("stamp", "") != _backup_seen:
		return "备份已改变或不可读，请重新启动游戏"
	if _rotate:
		if DirAccess.rename_absolute(path, backup) != OK:
			return "无法保留上一份存档"
		_backup_seen = _observed
		_observed = "missing"
		_rotate = false
		_last_saved = ""
	# 即使此时进程中断，已验证的旧档仍在 .bak；下次读档不使用临时文件。
	if DirAccess.rename_absolute(temp, path) != OK:
		return "无法替换主存档，请检查文件权限"
	_observed = text.sha256_text()
	_rotate = true
	_last_saved = checksum
	return ""


static func _read(file_path: String) -> Dictionary:
	if DirAccess.dir_exists_absolute(file_path):
		return {"blocked": "存档路径不是文件"}
	if not FileAccess.file_exists(file_path):
		return {"missing": true, "stamp": "missing"}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return {"blocked": "无法打开存档"}
	var size := file.get_length()
	if size > MAX_BYTES:
		file.close()
		return {"stamp": "oversize:%d" % size}
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size:
		return {"blocked": "未能完整读取存档"}
	var text := bytes.get_string_from_utf8()
	return {"text": text, "stamp": text.sha256_text()}


static func _checksum(data: Dictionary, version: int) -> String:
	return (str(version) + "\n" + JSON.stringify(data)).sha256_text()


static func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	# 先验证原版摘要，再逐版迁移、补默认值并做业务校验。
	if from_version == 1:
		if not data.has("shelf"):
			data["shelf"] = []
		from_version = 2
	return data if from_version == VERSION else {}


static func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= 0 and value <= MAX_INT and float(value) == floorf(float(value))


## Godot JSON 把数字解为浮点数。拒绝分数、溢出、null 和过深嵌套，恢复成整数后校验摘要。
static func _normalize(container: Variant, depth: int) -> bool:
	if depth > 8 or container.size() > 2048:
		return false
	var keys: Array = container.keys() if container is Dictionary else range(container.size())
	for key: Variant in keys:
		if key is String and (key.is_empty() or key.length() > 160):
			return false
		var value: Variant = container[key]
		if value is Array or value is Dictionary:
			if not _normalize(value, depth + 1):
				return false
		elif value is String:
			if value.length() > 512:
				return false
		elif _is_integer(value):
			container[key] = int(value)
		elif not value is bool:
			return false
	return true
