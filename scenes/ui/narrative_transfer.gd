extends ConfirmationDialog
## 弹窗只管理选择、差异预览和确认，数据验证及文件原子替换统一走 NarrativePack。
signal imported(id: String)
signal message(text: String, bad: bool)
const Pack := preload("res://core/utilities/narrative_pack.gd")
var _picker := FileDialog.new()
var _pending := {}
var _source := ""
var _locked: Array = []
var _maps: Array[RaidRoom] = []
var _export_button: Button
var _needs_warning := false


func _ready() -> void:
	title = "叙事工坊  /  游戏互通"
	cancel_button_text = "取消"
	_export_button = add_button("导出地图目录", true, "maps")
	custom_action.connect(_custom)
	confirmed.connect(_accept)
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.filters = PackedStringArray(["*.json ; JSON 文件"])
	_picker.file_selected.connect(_selected)
	_picker.use_native_dialog = true
	add_child(_picker)


func open(rooms: Array[RaidRoom], locked: Array, dirty: bool) -> void:
	_maps = rooms.duplicate()
	_locked = locked.duplicate()
	_needs_warning = dirty
	_pending = {}
	ok_button_text = "选择游戏包"
	_export_button.show()
	dialog_text = "在网站的「叙事工坊 → 任务 → 雾线撤离」制作流程并导出游戏包。\n选择 JSON 后先检查任务、前置、地图与覆盖点，确认前不会写入。\n\n要使用自制关卡，先导出地图目录，再在网站载入。"
	popup_centered(Vector2i(650, 250))


func _custom(action: StringName) -> void:
	if action != &"maps":
		return
	hide()
	_picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_picker.title = "导出地图目录（不含角色进度）"
	_picker.current_file = "yunling.maps.json"
	_picker.popup_centered_ratio(0.75)


func _accept() -> void:
	if _pending.is_empty():
		_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_picker.title = "选择叙事工坊导出的游戏包"
		_picker.current_file = ""
		_picker.popup_centered_ratio(0.75)
		return
	var error := Pack.commit(_source, _locked, _pending)
	if not error.is_empty():
		message.emit(error,true)
		return
	imported.emit(_pending.first)


func _selected(path: String) -> void:
	if _picker.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		_export_maps(path)
		return
	_source = path
	_pending = Pack.preview(path,_locked)
	if _pending.has("error"):
		message.emit(_pending.error,true)
		return
	if _pending.first.is_empty():
		message.emit("游戏包与现有工单一致，无需更新。",false)
		return
	_export_button.hide()
	ok_button_text = "确认导入"
	dialog_text = _pending.summary
	if _needs_warning:
		dialog_text += "\n\n注意：确认后将关闭当前未保存的游戏内草稿。"
	popup_centered(Vector2i(650, 350))


func _export_maps(path: String) -> void:
	if path.get_extension().to_lower() != "json":
		message.emit("请选择 .json 格式的目录文件",true)
		return
	var absolute := path.simplify_path().to_lower()
	if absolute.begins_with(ProjectSettings.globalize_path("user://").simplify_path().to_lower().trim_suffix("/") + "/"):
		message.emit("请将地图目录导出到游戏存档目录之外。",true)
		return
	var maps: Array[RaidRoom] = _maps.duplicate()
	for key: String in QuestLibrary.ROOMS:
		var map := QuestLibrary.room(key)
		if map != null:
			maps.append(map)
	var text := JSON.stringify(Pack.map_catalog(maps), "\t")
	var tmp := path + "." + str(Time.get_ticks_usec()) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		message.emit("无法创建地图目录文件。",true)
		return
	f.store_string(text)
	f.close()
	if FileAccess.get_file_as_string(tmp) != text or DirAccess.rename_absolute(tmp,path) != OK:
		message.emit("未能导出，请检查目标文件是否被占用。",true)
		return
	message.emit("地图目录已导出：" + path,false)
