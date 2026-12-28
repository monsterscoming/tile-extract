@tool
class_name FieldArt
extends Resource
## 全场共享的贴图槽。拖入 Texture2D 即可替换。清空战斗图标时回退至文字或几何图形。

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
@export var kings_crown: Texture2D:
	set(value):
		kings_crown = value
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
