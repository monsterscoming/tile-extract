@tool
class_name WeatherCatalog
extends RefCounted
## 天气数据表（v1.3）：整局固定、开局可见的全局修正，只改数值（动态地形持续拍数 / 元素射程 / 视野半径），
## 不随机生成地形、不影响敌人 AI。纯静态数据，规则在 BattleSystem / BattleModel，任务统计在 OperationsSystem。
# >>> NOTION TUNING:WEATHER >>>
const WEATHERS := {
	"clear": {"name": "晴朗", "glyph": "晴", "desc": "无异常天气", "color": Color(0.86, 0.90, 0.94), "effects": {}},
	"rain": {"name": "酸雨", "glyph": "雨", "desc": "火熄得更快，蒸汽散得更慢", "color": Color(0.55, 0.68, 0.84), "effects": {"fire_turns": -1, "steam_turns": 1}},
	"fog": {"name": "浓雾", "glyph": "雾", "desc": "只看得清身边一圈，元素投得更近", "color": Color(0.72, 0.74, 0.78), "effects": {"sight": 4, "range": -2}},
	"heat": {"name": "高温", "glyph": "暑", "desc": "冰化得快，火撑得久", "color": Color(0.96, 0.62, 0.38), "effects": {"ice_turns": -1, "fire_turns": 1}},
	"cold": {"name": "严寒", "glyph": "寒", "desc": "冰更耐用，火熄得更快", "color": Color(0.62, 0.82, 0.96), "effects": {"ice_turns": 2, "fire_turns": -1}},
}
# <<< NOTION TUNING:WEATHER <<<
const IDS: Array[String] = ["clear", "rain", "fog", "heat", "cold"]
const DEFAULT_ID := "clear"


static func weather(id: String) -> Dictionary:
	var def: Variant = WEATHERS.get(id, null)
	if def is Dictionary:
		return def
	return {}


static func has_weather(id: String) -> bool:
	return WEATHERS.has(id)


## 非法 / 空串回落晴朗。
static func sanitize(id: String) -> String:
	return id if WEATHERS.has(id) else DEFAULT_ID


static func name_of(id: String) -> String:
	return String(weather(sanitize(id)).get("name", "晴朗"))


static func desc_of(id: String) -> String:
	return String(weather(sanitize(id)).get("desc", ""))


static func glyph_of(id: String) -> String:
	return String(weather(sanitize(id)).get("glyph", "晴"))


static func color_of(id: String) -> Color:
	var col: Variant = weather(sanitize(id)).get("color", null)
	if col is Color:
		return col
	return Color(0.86, 0.90, 0.94)


## 动态地形（ice / steam / fire）在本天气下的持续拍数修正。
static func duration_mod(weather_id: String, terrain_id: String) -> int:
	var effects: Dictionary = weather(weather_id).get("effects", {})
	match terrain_id:
		"ice":
			return int(effects.get("ice_turns", 0))
		"steam":
			return int(effects.get("steam_turns", 0))
		"fire":
			return int(effects.get("fire_turns", 0))
	return 0


## 元素道具射程修正（雾：-2）。
static func range_mod(weather_id: String) -> int:
	return int(weather(weather_id).get("effects", {}).get("range", 0))


## 天气强制可见半径（格）：0 = 不限制（沿用探索迷雾 / 全图可见）；雾天 = 4（只看得清玩家周围一圈，
## 圈外连已探明格也不可见；小图大图都生效）。
static func sight_radius(weather_id: String) -> int:
	var raw: Variant = weather(weather_id).get("effects", {}).get("sight", 0)
	return maxi(0, int(raw)) if raw is int or raw is float else 0
