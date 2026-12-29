class_name SettingsModel
extends GxModel

const DEFAULTS := {"volume":100, "music":72, "effects":85, "ambient":40, "mute":false,
	"fullscreen":true, "resolution":0, "vsync":true, "fps":0, "zoom":1,
	"shake":65, "flash":true, "hints":true, "danger":true, "arcs":true, "banners":true}
## 快捷补给按槽位顺序共 4 个，键位动作名与 SetupBattleCommand.MAX_LOADOUT 对齐。
const SUPPLY_ACTIONS := ["补给一", "补给二", "补给三", "补给四"]
const KEYS := {"上":KEY_W, "下":KEY_S, "左":KEY_A, "右":KEY_D, "交互":KEY_F, "背包":KEY_TAB, "地图":KEY_M, "补给一":KEY_1, "补给二":KEY_2, "补给三":KEY_3, "补给四":KEY_4, "弹反":KEY_SPACE}
const SIZES := [Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(960,540)]
const LIMITS := [0, 30, 60, 120, 144]
var revision := GxBindableProperty.new(0)
var master_volume := 1.0
var prefs := DEFAULTS.duplicate()
var bindings := KEYS.duplicate()
var save_error := OK


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	prefs.volume = roundi(master_volume * 100)
	revision.set_value(int(revision.get_value()) + 1)


func set_options(values: Dictionary, controls: Dictionary) -> void:
	for key: String in DEFAULTS:
		var value: Variant = values.get(key, DEFAULTS[key])
		if typeof(value) != typeof(DEFAULTS[key]):
			value = DEFAULTS[key]
		if value is int:
			value = clampi(value, 0, {"zoom":2, "resolution":SIZES.size()-1, "fps":LIMITS.size()-1}.get(key, 100))
		prefs[key] = value
	bindings = KEYS.duplicate()
	var proposed := {}
	for action: String in KEYS:
		var key: Variant = controls.get(action, KEYS[action])
		if not key is int or not allowed(key) or proposed.values().has(key):
			proposed.clear()
			break
		proposed[action] = key
	if not proposed.is_empty():
		bindings = proposed
	set_master_volume(float(prefs.volume) / 100.0)


static func allowed(code: int) -> bool:
	return (code >= KEY_A and code <= KEY_Z) or (code >= KEY_0 and code <= KEY_9) or code == KEY_SPACE or code == KEY_TAB


func translated(code: int) -> int:
	for action: String in bindings:
		if bindings[action] == code:
			return KEYS[action]
	return KEY_NONE if KEYS.values().has(code) else code


func key_name(action: String) -> String:
	return OS.get_keycode_string(bindings[action])
