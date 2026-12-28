class_name OptionsCommand
extends GxCommand
## 无参数从本机偏好文件读取。只有用户点应用才写入。
const FILE := "user://field_options_v1.cfg"
var values: Dictionary
var controls: Dictionary
var file: String


func _init(options: Dictionary = {}, keys: Dictionary = {}, path: String = FILE) -> void:
	values = options.duplicate()
	controls = keys.duplicate()
	file = path


func _on_execute() -> void:
	var model := get_model(SettingsModel) as SettingsModel
	var config := ConfigFile.new()
	var loading := values.is_empty()
	if loading and config.load(file) == OK:
		for field: String in SettingsModel.DEFAULTS:
			values[field] = config.get_value("display_audio", field, SettingsModel.DEFAULTS[field])
		for field: String in SettingsModel.KEYS:
			controls[field] = config.get_value("keys", field, SettingsModel.KEYS[field])
	model.set_options(values, controls)
	var audio := get_utility(AudioBusUtility) as AudioBusUtility
	if audio != null:
		audio.apply_master_volume(model.master_volume)
	if not loading:
		config.set_value("meta", "version", 1)
		for key: String in model.prefs:
			config.set_value("display_audio", key, model.prefs[key])
		for key: String in model.bindings:
			config.set_value("keys", key, int(model.bindings[key]))
		model.save_error = config.save(file)
