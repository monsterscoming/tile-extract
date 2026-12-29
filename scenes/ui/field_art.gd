@tool
class_name FieldArt
extends Resource
## 原贴图槽仍接受任意 Texture2D。扩展纹样共用 32px 图集，也可按名单独替换。

const DETAIL_CELLS := {
	"spent": 3, "ripple": 7, "window": 9, "lamp": 10, "pipe": 11, "ivy": 12,
	"cold_pool": 13, "warm_pool": 14, "drain": 15,
	"water": 32, "swamp": 33, "lava": 34, "ice": 35, "steam": 36, "fire": 37,
	"lock": 40, "anger": 41, "idle": 42, "stagger": 43, "sold": 44,
	"hazard": 45, "sleep": 46, "talk": 47,
}

@export_group("云岭夜班")
@export var night_sheet: Texture2D:
	set(value):
		night_sheet = value
		_details.clear()
		emit_changed()
@export var detail_overrides: Dictionary = {}:
	set(value):
		detail_overrides = value
		emit_changed()
@export var scavenger: Texture2D:
	set(value):
		scavenger = value
		emit_changed()
@export var sub_portal: Texture2D:
	set(value):
		sub_portal = value
		emit_changed()
@export var portal: Texture2D:
	set(value):
		portal = value
		emit_changed()
@export var time_can: Texture2D:
	set(value):
		time_can = value
		emit_changed()
@export var quest_item: Texture2D:
	set(value):
		quest_item = value
		emit_changed()
@export var quest_target: Texture2D:
	set(value):
		quest_target = value
		emit_changed()

@export_group("棋盘")
@export var wall: Texture2D:
	set(value):
		wall = value
		emit_changed()
@export var blue: Texture2D:
	set(value):
		blue = value
		emit_changed()
@export var orange: Texture2D:
	set(value):
		orange = value
		emit_changed()
@export var purple: Texture2D:
	set(value):
		purple = value
		emit_changed()
@export var exit: Texture2D:
	set(value):
		exit = value
		emit_changed()

@export_group("单位与物资")
@export var runner: Texture2D:
	set(value):
		runner = value
		emit_changed()
@export var melee: Texture2D:
	set(value):
		melee = value
		emit_changed()
@export var warden: Texture2D:
	set(value):
		warden = value
		emit_changed()
@export var crossbow: Texture2D:
	set(value):
		crossbow = value
		emit_changed()
@export var chest: Texture2D:
	set(value):
		chest = value
		emit_changed()
@export var cell: Texture2D:
	set(value):
		cell = value
		emit_changed()

@export_group("物品")
@export var afterimage_chip: Texture2D:
	set(value):
		afterimage_chip = value
		emit_changed()
@export var ap_mag: Texture2D:
	set(value):
		ap_mag = value
		emit_changed()
@export var big_pack: Texture2D:
	set(value):
		big_pack = value
		emit_changed()
@export var black_floppy: Texture2D:
	set(value):
		black_floppy = value
		emit_changed()
@export var bolt: Texture2D:
	set(value):
		bolt = value
		emit_changed()
@export var cloth: Texture2D:
	set(value):
		cloth = value
		emit_changed()
@export var copper_wire: Texture2D:
	set(value):
		copper_wire = value
		emit_changed()
@export var cryo_vial: Texture2D:
	set(value):
		cryo_vial = value
		emit_changed()
@export var drill_bit: Texture2D:
	set(value):
		drill_bit = value
		emit_changed()
@export var fuse: Texture2D:
	set(value):
		fuse = value
		emit_changed()
@export var gear: Texture2D:
	set(value):
		gear = value
		emit_changed()
@export var ignite_vial: Texture2D:
	set(value):
		ignite_vial = value
		emit_changed()
@export var kings_crown: Texture2D:
	set(value):
		kings_crown = value
		emit_changed()
@export var medkit: Texture2D:
	set(value):
		medkit = value
		emit_changed()
@export var molotov: Texture2D:
	set(value):
		molotov = value
		emit_changed()
@export var old_battery: Texture2D:
	set(value):
		old_battery = value
		emit_changed()
@export var precision_disk: Texture2D:
	set(value):
		precision_disk = value
		emit_changed()
@export var ration: Texture2D:
	set(value):
		ration = value
		emit_changed()
@export var saw_disk: Texture2D:
	set(value):
		saw_disk = value
		emit_changed()
@export var scope_lens: Texture2D:
	set(value):
		scope_lens = value
		emit_changed()
@export var smoke_pod: Texture2D:
	set(value):
		smoke_pod = value
		emit_changed()
@export var spring: Texture2D:
	set(value):
		spring = value
		emit_changed()
@export var tactical_grip: Texture2D:
	set(value):
		tactical_grip = value
		emit_changed()
@export var tape: Texture2D:
	set(value):
		tape = value
		emit_changed()
@export var vault_ext: Texture2D:
	set(value):
		vault_ext = value
		emit_changed()

@export_group("地面与机关")
@export var floor_blue: Texture2D:
	set(value):
		floor_blue = value
		emit_changed()
@export var floor_orange: Texture2D:
	set(value):
		floor_orange = value
		emit_changed()
@export var floor_purple: Texture2D:
	set(value):
		floor_purple = value
		emit_changed()
@export var med: Texture2D:
	set(value):
		med = value
		emit_changed()
@export var power: Texture2D:
	set(value):
		power = value
		emit_changed()
@export var spike: Texture2D:
	set(value):
		spike = value
		emit_changed()
@export var teeth: Texture2D:
	set(value):
		teeth = value
		emit_changed()
@export var vent: Texture2D:
	set(value):
		vent = value
		emit_changed()
@export var arc: Texture2D:
	set(value):
		arc = value
		emit_changed()

@export_group("配发装备")
@export var kit_blue: Texture2D:
	set(value):
		kit_blue = value
		emit_changed()
@export var kit_orange: Texture2D:
	set(value):
		kit_orange = value
		emit_changed()
@export var kit_purple: Texture2D:
	set(value):
		kit_purple = value
		emit_changed()
@export var kit_plate: Texture2D:
	set(value):
		kit_plate = value
		emit_changed()
@export var kit_coil: Texture2D:
	set(value):
		kit_coil = value
		emit_changed()
@export var kit_dash: Texture2D:
	set(value):
		kit_dash = value
		emit_changed()
@export var kit_resonance: Texture2D:
	set(value):
		kit_resonance = value
		emit_changed()
@export var kit_flow: Texture2D:
	set(value):
		kit_flow = value
		emit_changed()
@export var kit_reverse: Texture2D:
	set(value):
		kit_reverse = value
		emit_changed()
@export var kit_pack_light: Texture2D:
	set(value):
		kit_pack_light = value
		emit_changed()
@export var kit_pack_std: Texture2D:
	set(value):
		kit_pack_std = value
		emit_changed()
@export var kit_pack_heavy: Texture2D:
	set(value):
		kit_pack_heavy = value
		emit_changed()

var _details: Dictionary = {}


## 小状态只取左上角 10×10；缓存切片，不在重绘时创建新纹理。
func detail(key: String) -> Texture2D:
	if detail_overrides.has(key):
		return detail_overrides[key] as Texture2D
	if night_sheet == null or not DETAIL_CELLS.has(key):
		return null
	if not _details.has(key):
		var i: int = DETAIL_CELLS[key]
		var part := AtlasTexture.new()
		part.atlas = night_sheet
		part.region = Rect2(Vector2(i % 8, i >> 3) * 32, Vector2.ONE * (10 if i >= 40 else 32))
		part.filter_clip = true
		_details[key] = part
	return _details[key] as Texture2D
