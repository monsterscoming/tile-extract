@tool
class_name TerrainCatalog
extends RefCounted
## 特殊地形与元素状态数据表（v1.0 地形；v1.3 三态 + 火）。纯静态数据，规则在 Model / System / Command。
## 地形占一个格子（不是色块格：不参与四消、不产能量、不能放点位）：
##   关卡初始字符只有三种：water 水 `~` / swamp 沼泽 `%` / lava 岩浆 `L`；
##   冰 `ice`、蒸汽 `steam`、着火 `fire` 没有关卡字符，只能由元素道具（冷凝罐 / 燃素罐）现场生成。
## 通行：水 / 蒸汽 / 火 / 岩浆不可步行；冰与沼泽可步行；只有岩浆登记为墙（挡射线与四消连线），
##   其它地形只挡步行（BattleSystem.is_free_cell / is_free_for_enemy 看 blocks_walk）。
# >>> NOTION TUNING:TERRAINS >>>
const TERRAINS := {
	"water": {"name": "水域", "glyph": "~", "desc": "不可通行；冻成冰面才能过去（冷凝罐）", "color": Color(0.36, 0.72, 0.92), "blocks": false, "walk": false},
	"swamp": {"name": "沼泽", "glyph": "%", "desc": "踩上即挂「滞重」2 回合（与污染色块同一状态）", "color": Color(0.56, 0.72, 0.34), "blocks": false, "walk": true},
	"lava": {"name": "岩浆", "glyph": "L", "desc": "不可通行：挡路、挡射线与四消连线，色块也不会滑进去", "color": Color(1.0, 0.48, 0.20), "blocks": true, "walk": false},
	"ice": {"name": "冰面", "glyph": "", "desc": "可通行；数拍后融回水域（冷凝罐冻水生成）", "color": Color(0.70, 0.90, 1.0), "blocks": false, "walk": true, "turns": 4, "expire": "water"},
	"steam": {"name": "蒸汽", "glyph": "", "desc": "不可通行；数拍后凝回水，冷凝罐可立刻凝回（燃素罐烧水生成）", "color": Color(0.86, 0.88, 0.92), "blocks": false, "walk": false, "turns": 3, "expire": "water"},
	"fire": {"name": "着火", "glyph": "", "desc": "不可通行；数拍后熄灭成空格，每拍对格上敌人 15 伤（燃素罐点空地生成）", "color": Color(1.0, 0.55, 0.20), "blocks": false, "walk": false, "turns": 2, "expire": ""},
}
# <<< NOTION TUNING:TERRAINS <<<

## 关卡里可直接写的特殊地形字符全集（与有 glyph 的地形一致）。
const GLYPHS := "~%L"
## 元素道具基础射程（曼哈顿格数；天气「雾」会再减，见 WeatherCatalog.range_mod / BattleSystem.element_range）。
const ELEMENT_RANGE := 6

## 动态地形的基础持续拍数（天气修正见 WeatherCatalog.duration_mod；归零后的去向见 TERRAINS[*].expire）。
const ICE_TURNS := 4
const STEAM_TURNS := 3
const FIRE_TURNS := 2
## 着火格每拍（玩家有效行动结算后）对站在格上的敌人造成的伤害。
const FIRE_DAMAGE := 15

## 元素道具 → 各目标地形（"" = 普通格）的结果。返回值：
##   "none"  无效（不可选中 / 不扣物品）；"floor" 变回普通空格；其余为地形 id。
const TRANSFORMS := {
	"cryo_vial": {"water": "ice", "steam": "water", "fire": "floor"},
	"ignite_vial": {"water": "steam", "ice": "water", "": "fire"},
}


static func terrain(id: String) -> Dictionary:
	var def: Variant = TERRAINS.get(id, null)
	if def is Dictionary:
		return def
	return {}


static func has_terrain(id: String) -> bool:
	return TERRAINS.has(id)


## 地形字符 → 地形 id（不是关卡特殊地形字符返回 ""）。
static func by_glyph(glyph: String) -> String:
	if glyph.length() != 1:
		return ""
	for id: String in TERRAINS:
		if String(TERRAINS[id].get("glyph", "")) == glyph:
			return id
	return ""


static func is_terrain_glyph(glyph: String) -> bool:
	return by_glyph(glyph) != ""


static func name_of(id: String) -> String:
	return String(terrain(id).get("name", id))


static func desc_of(id: String) -> String:
	return String(terrain(id).get("desc", ""))


static func color_of(id: String) -> Color:
	var col: Variant = terrain(id).get("color", null)
	if col is Color:
		return col
	return Color(0.6, 0.6, 0.6)


static func glyph_of(id: String) -> String:
	return String(terrain(id).get("glyph", ""))


## 是否登记为「墙」（岩浆）：挡路、挡射线与四消连线、挡引力滑落。
static func blocks(id: String) -> bool:
	return bool(terrain(id).get("blocks", false))


## 是否挡步行（水 / 蒸汽 / 火 / 岩浆）：玩家与敌人都不能踏进；冰与沼泽可走。
static func blocks_walk(id: String) -> bool:
	if id == "" or not TERRAINS.has(id):
		return false
	if blocks(id):
		return true
	return not bool(terrain(id).get("walk", true))


## 基础持续拍数（永久地形返回 0）。
static func turns_of(id: String) -> int:
	return int(terrain(id).get("turns", 0))


## 计时归零后的去向（"" = 普通空格）。
static func expire_of(id: String) -> String:
	return String(terrain(id).get("expire", ""))


## 元素道具对某格地形（"" = 普通格）的结果：见 TRANSFORMS 注释。
static func transform(tool_id: String, terrain_id: String) -> String:
	var table: Variant = TRANSFORMS.get(tool_id, null)
	if not (table is Dictionary):
		return "none"
	var result: Variant = (table as Dictionary).get(terrain_id, "none")
	return String(result) if result is String else "none"


## 该道具是否「选格类」元素道具（冷凝罐 / 燃素罐）。
static func is_element_tool(tool_id: String) -> bool:
	return TRANSFORMS.has(tool_id)
