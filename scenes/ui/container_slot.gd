@tool
class_name ContainerSlot
extends PanelContainer
## 容器占位场景（scenes/ui/container_slot.tscn）。
## 在编辑器里只改导出属性就能复用：
##   container_id  这个占位对应模型里的哪个容器（0、1、2… 唯一即可）
##   tier          容器档位（white / green / blue / purple / gold）——决定搜索回合数与掉落表
##   display_name  显示名（留空用档位表里的名字）
##   icon          图标（换张图即可）
## 点击时只发 opened(container_id)，不碰任何状态。

signal opened(container_id: int)

@export_range(0, 8999) var container_id: int = 0
@export_enum("white", "green", "blue", "purple", "gold") var tier: String = "white":
	set(value):
		tier = value
		if is_node_ready():
			refresh_static()
@export var display_name: String = "":
	set(value):
		display_name = value
		if is_node_ready():
			refresh_static()
@export var icon: Texture2D:
	set(value):
		icon = value
		if is_node_ready():
			refresh_static()

@onready var _icon: TextureRect = %Icon
@onready var _name_label: Label = %NameLabel
@onready var _status_label: Label = %StatusLabel

var _status: String = "未搜索"


func _ready() -> void:
	if Engine.is_editor_hint():
		refresh_static()
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	refresh_static()
	_apply_status()


## 静态外观（名字 / 图标 / 颜色）：改完导出属性后调用或重进场景都会刷新。
func refresh_static() -> void:
	var container: Dictionary = LootCatalog.container_def(tier)
	if display_name == "":
		_name_label.text = String(container.get("name", tier))
	else:
		_name_label.text = display_name
	_name_label.add_theme_color_override("font_color", LootCatalog.tier_color(tier))
	if _icon != null:
		_icon.texture = icon
		_icon.visible = icon != null
	tooltip_text = "%s\n档位：%s · %d 回合搜满\n点一下打开它的物品列表" % [
		_name_label.text,
		LootCatalog.tier_name(tier),
		int(container.get("turns", 0)),
	]


## 动态状态（未搜索 / 搜索中 x/y / 已搜完 x/y），由 main.gd 刷新时调用。
func set_status(text: String) -> void:
	_status = text
	_apply_status()


func _apply_status() -> void:
	if _status_label != null:
		_status_label.text = _status


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			opened.emit(container_id)


func _on_mouse_entered() -> void:
	modulate = Color(1.18, 1.18, 1.18)


func _on_mouse_exited() -> void:
	modulate = Color.WHITE
