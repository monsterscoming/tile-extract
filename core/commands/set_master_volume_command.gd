class_name SetMasterVolumeCommand
extends GxCommand
## 意图：把主音量设为 linear（0.0~1.0）。写状态（SettingsModel）+ 应用到引擎总线（AudioBusUtility）。

var _linear: float


func _init(linear: float) -> void:
	_linear = linear


func _on_execute() -> void:
	var model := get_model(SettingsModel) as SettingsModel
	var audio := get_utility(AudioBusUtility) as AudioBusUtility
	if model == null:
		return
	model.set_master_volume(_linear)
	if audio != null:
		audio.apply_master_volume(model.master_volume)
