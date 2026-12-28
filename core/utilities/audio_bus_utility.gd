class_name AudioBusUtility
extends GxUtility
## 包装引擎的音频总线 API（平台 SDK 性质，归 Utility；只认总线名，不认业务含义）。
## 只管「把 0~1 的线性音量应用到 Master 总线」，不存状态——状态归 SettingsModel。

const BUS_NAME := &"Master"
const SILENT_DB := -60.0


func apply_master_volume(linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(BUS_NAME)
	if idx < 0:
		push_warning("AudioBusUtility: bus '%s' not found" % BUS_NAME)
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	var db: float = SILENT_DB if clamped <= 0.0001 else linear_to_db(clamped)
	AudioServer.set_bus_volume_db(idx, db)
