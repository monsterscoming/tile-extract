class_name InventoryPanel
extends Control
## 局内背包面板（Tab 开关）：4 个装备槽 + 背包网格 + 安全箱网格 + 4 格快捷补给栏（QuickBar）。
## 操作提示 / 错误不再内联在面板里（会撑高卡片破坏排版），统一由 battle.gd 走屏幕中上方的 BattleToast 浮层。
## 纯视图：只读模型数据并绘制，不写任何状态；拖拽由 battle.gd 的 GridDragController 统一驱动，
## 数据在 battle.gd 每次刷新时经 refresh() 注入。

@onready var close_button: Button = %InvCloseButton
@onready var backpack_grid: GridGridView = %InvBackpackGrid
@onready var vault_grid: GridGridView = %InvVaultGrid
@onready var weapon_socket: GridGridView = %InvWeaponSocket
@onready var armor_socket: GridGridView = %InvArmorSocket
@onready var core_socket: GridGridView = %InvCoreSocket
@onready var pack_socket: GridGridView = %InvPackSocket
@onready var pack_title: Label = %InvPackTitle
@onready var pack_summary: Label = %InvPackSummary
@onready var vault_title: Label = %InvVaultTitle
@onready var vault_summary: Label = %InvVaultSummary
@onready var stats_label: Label = %InvStats
@onready var quick_bar: QuickBar = %InvQuickBar
var equip_views: Array[GridGridView] = []


func _ready() -> void:
	equip_views = [weapon_socket, armor_socket, core_socket, pack_socket]
	visible = false


## 网格视图尺寸随模型规格刷新（背包三档 / 保险箱四档）。
func sync_grid(view: GridGridView, grid: GridModel) -> void:
	if view.grid_width != grid.width or view.grid_height != grid.height:
		view.grid_width = grid.width
		view.grid_height = grid.height
	view.custom_minimum_size = Vector2.ZERO
	view.update_minimum_size()
	view.size = Vector2(grid.width, grid.height) * float(view.cell_size) + Vector2.ONE * view.padding * 2.0


func refresh(rig: RigModel, backpack: GridModel, vault: GridModel, pack_head: String, pack_line: String, vault_head: String, vault_line: String, stats: String, quick_items: Array, quick_keys: PackedStringArray) -> void:
	for i: int in range(equip_views.size()):
		equip_views[i].set_state(rig.sockets[i].get_items())
	sync_grid(backpack_grid, backpack)
	backpack_grid.set_state(backpack.get_items())
	sync_grid(vault_grid, vault)
	vault_grid.set_state(vault.get_items())
	pack_title.text = pack_head
	pack_summary.text = pack_line
	vault_title.text = vault_head
	vault_summary.text = vault_line
	stats_label.text = stats
	quick_bar.set_loadout(quick_items, quick_keys)
