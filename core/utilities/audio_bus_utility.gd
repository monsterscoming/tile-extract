class_name AudioBusUtility
extends GxUtility
## 包装引擎的音频总线 API（平台 SDK 性质，归 Utility；只认总线名，不认业务含义）。
## 只管「把 0~1 的线性音量应用到 Master 总线」，不存状态——状态归 SettingsModel。

const BUS_NAME := &"Master"
const SILENT_DB := -60.0

const AUDIO_BUSES := {
	"music": &"Music",
	"effects": &"FieldFX",
	"ambient": &"Dynamo",
}


func apply_master_volume(linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(BUS_NAME)
	if idx < 0:
		push_warning("AudioBusUtility: bus '%s' not found" % BUS_NAME)
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, _to_db(clamped))


## 将设置页保存的整组音频偏好一次性应用到所有总线。
## 这样“应用并保存”不依赖 GameFlow 是否已经完成 revision 绑定，
## 设置页的即时预览和正式保存也走同一条路径。
func apply_preferences(prefs: Dictionary) -> void:
	var master := clampf(float(prefs.get("volume", 100)) / 100.0, 0.0, 1.0)
	var muted := bool(prefs.get("mute", false))
	apply_master_volume(master)
	var master_idx := AudioServer.get_bus_index(BUS_NAME)
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted or master <= 0.0001)

	for key: String in AUDIO_BUSES:
		var linear := clampf(float(prefs.get(key, 100)) / 100.0, 0.0, 1.0)
		_apply_bus(AUDIO_BUSES[key], linear, muted)


func _apply_bus(bus_name: StringName, linear: float, muted: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, _to_db(linear))
	AudioServer.set_bus_mute(idx, muted or linear <= 0.0001)


func _to_db(linear: float) -> float:
	return SILENT_DB if linear <= 0.0001 else linear_to_db(linear)
