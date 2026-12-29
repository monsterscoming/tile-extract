@tool
class_name BiomeCatalog
extends RefCounted
## 生物群落表（规则书 v0.8）：4 类群落，[PLACEHOLDER] 未试玩。
## 地图是手绘的，群落不生成地形：群落实例由 RaidRoom.region_biomes 把「已有区域中心」绑到一个群落 id，
## 落进哪块区域由 RaidRoom.biome_at(pos) 按最近区域中心判定（与 area_at 同一套 Voronoi 分区）。
## 字段：
##   name / hint：HUD 区域名后缀、进入群落横幅第二行（给玩家一句话判断依据，P4 一眼读懂）
##   color：小地图（Atlas/FieldChart）底色
##   container_bias：编辑器摆点位时的档位倾向（只作建议，不偷偷改图）
##   enemy_kinds / neutral_kinds：群落编成标签（校验与文档用）
## 不引入昼夜/再生/刷新：时间仍只有回合上限（规则书 v0.3 裁决）。

# >>> NOTION TUNING:BIOMES >>>
const BIOMES := {
	"mine": {"name": "矿区", "desc": "物资密集、近战兵多：用更贵的防守换高值容器", "hint": "值得停：近战兵多、地刺常见，留好撤离回合", "color": Color(0.40, 0.86, 0.91), "container_bias": {"blue": 2, "purple": 1}, "enemy_kinds": ["melee", "warden"], "neutral_kinds": ["scavenger"]},
	"furnace": {"name": "熔炉", "desc": "高危高值：守望者与机关把守的精密箱", "hint": "高危高值：守望者把守，先算好回合再进", "color": Color(1.0, 0.58, 0.30), "container_bias": {"purple": 1, "gold": 1}, "enemy_kinds": ["warden", "melee", "crossbow"], "neutral_kinds": ["scavenger"]},
	"wetland": {"name": "湿地", "desc": "污染色块密集：消掉不产能量还挂滞重", "hint": "留意滞重：污染色块多，绕开或先攒能量", "color": Color(0.42, 0.72, 0.55), "container_bias": {"green": 2, "white": 1}, "enemy_kinds": ["crossbow", "melee"], "neutral_kinds": ["scavenger"]},
	"outpost": {"name": "据点", "desc": "弩手与周期机关密集：远程封锁走廊", "hint": "远程封锁：弩手多，别在直线上停太久", "color": Color(0.72, 0.62, 1.0), "container_bias": {"white": 1, "green": 1, "blue": 1}, "enemy_kinds": ["crossbow", "warden"], "neutral_kinds": ["scavenger"]},
}
# <<< NOTION TUNING:BIOMES <<<


static func biome(id: String) -> Dictionary:
	var def: Variant = BIOMES.get(id, null)
	if def is Dictionary:
		return def
	return {}


static func has_biome(id: String) -> bool:
	return BIOMES.has(id)


static func name_of(id: String) -> String:
	return String(biome(id).get("name", id))


static func color_of(id: String) -> Color:
	var col: Variant = biome(id).get("color", null)
	if col is Color:
		return col
	return Color(0.7, 0.7, 0.7)
