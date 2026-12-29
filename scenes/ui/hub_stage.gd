class_name HubStage
extends Control
## 两个机位共用 640 × 360 原画坐标。街口的雨在人物前，檐下的雨经门洞遮罩在人物后。
## 不接触游戏状态。人物六帧横排，脚底以源图第 229 行的下边缘对齐，不旋转整张图。

const HUB := preload("res://assets/art/yunling/stage/hub.png")
const CHEN := preload("res://assets/art/yunling/stage/chen_mo_idle.png")
const STREET_RAIN := preload("res://assets/art/yunling/stage/rain_street.png")
const WINDOW_RAIN := preload("res://assets/art/yunling/stage/rain_window.png")
const PLATE := Vector2(640, 360)
const STEP := 0.065
const BREATH_END := [0.36, 0.68, 1.02, 1.42, 1.74, 1.86]

@export var exterior := false
@export var backdrop: Texture2D = HUB:
	set(value):
		backdrop = value
		queue_redraw()
@export var operator_sheet: Texture2D = CHEN:
	set(value):
		operator_sheet = value
		_layout_operator()
@export_range(1, 64) var operator_frames := 6
@export_range(0.0, 24.0) var operator_fps := 6.0 / 1.86
@export_range(0.0, 1.0) var operator_center_x := 0.484375
@export_range(0.0, 1.0) var operator_feet_y := 0.805556
@export_range(0.1, 1.0) var operator_height_ratio := 232.0 / 360.0

var _clock := 0.0
var _tick := -1
var _operator: Sprite2D
var _rain: Sprite2D
var _view := Rect2()
var _feet := Vector2.ZERO
var _light: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	# 兼容仍在编辑中的旧大厅资源绑定；显式的新资源优先，不写回场景。
	if backdrop != null and backdrop.resource_path == "res://assets/art/lobby/safehouse_bg.png":
		backdrop = HUB
	if operator_sheet != null and operator_sheet.resource_path == "res://assets/art/lobby/operator_idle.png":
		operator_sheet = CHEN
	_light = _make_light()
	_operator = Sprite2D.new()
	_operator.name = "OperatorSprite"
	_operator.centered = false
	_operator.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rain = Sprite2D.new()
	_rain.name = "HubStageFront" if exterior else "WindowRain"
	_rain.texture = STREET_RAIN if exterior else WINDOW_RAIN
	_rain.hframes = 4
	_rain.vframes = 4
	_rain.centered = false
	_rain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_operator if exterior else _rain)
	add_child(_rain if exterior else _operator)
	resized.connect(_layout_operator)
	_layout_operator()


func _layout_operator() -> void:
	if _operator == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var zoom := maxf(size.x / PLATE.x, size.y / PLATE.y)
	if exterior:
		# 最多裁去两侧各 24 像素、上下各 44 像素，极端比例保留深色画幅边。
		zoom = minf(zoom, minf(size.x / 592.0, size.y / 272.0))
	_view = Rect2(((size - PLATE * zoom) * 0.5).round(), PLATE * zoom)
	_rain.position = _view.position
	_rain.scale = Vector2.ONE * zoom
	_operator.texture = operator_sheet
	_operator.hframes = maxi(1, operator_frames)
	_feet = (_view.position + _view.size * Vector2(operator_center_x, operator_feet_y)).round()
	if operator_sheet != null:
		var unit := _view.size.y * operator_height_ratio / operator_sheet.get_height()
		var half_width := float(operator_sheet.get_width()) / (2.0 * _operator.hframes)
		var sole := operator_sheet.get_height() - (3 if operator_sheet == CHEN else 0)
		_operator.scale = Vector2.ONE * unit
		_operator.position = (_feet - Vector2(half_width, sole) * unit).round()
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	var tick := int(_clock / STEP)
	if _tick == tick:
		return
	_tick = tick
	_rain.frame = tick % 16
	if operator_sheet == CHEN and _operator.hframes == 6:
		var phase := fmod(_clock * operator_fps / 6.0, 1.0) * 1.86
		for i in range(6):
			if phase < BREATH_END[i]:
				_operator.frame = i
				break
	else:
		_operator.frame = int(_clock * operator_fps) % _operator.hframes
	queue_redraw()


func _make_light() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.61, 1.0])
	grad.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.39), Color(1, 1, 1, 0.09), Color.TRANSPARENT])
	var light := GradientTexture2D.new()
	light.gradient = grad
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.5)
	light.fill_to = Vector2(1.0, 0.5)
	light.width = 96
	light.height = 96
	return light


func _draw() -> void:
	if backdrop == null or _light == null or not _view.has_area():
		return
	if exterior:
		draw_rect(Rect2(Vector2.ZERO, size), Color("060e18"))
	draw_texture_rect(backdrop, _view, false)
	var zoom := _view.size.x / PLATE.x
	var lamp := Vector2(401, 171) if exterior else Vector2(194, 68)
	var pulse := 0.104 + 0.022 * sin(_clock * 2.3) + 0.009 * sin(_clock * 11.3)
	_glow(lamp, Vector2(54, 61), Color(1.0, 0.66, 0.28, pulse))
	var beacon := Vector2(274, 77) if exterior else Vector2(375, 77)
	_glow(beacon, Vector2(7, 6), Color(1, 0.17, 0.09, 0.38 * maxf(0.0, sin(_clock * 2.7))))
	if operator_sheet == null:
		return
	var reach := (23.0 if exterior else 43.0) * zoom
	var half := Vector2(reach, reach * 0.19)
	draw_texture_rect(_light, Rect2(_feet - half, half * 2.0), false, Color(0.01, 0.02, 0.04, 0.92))
	if exterior and operator_sheet == CHEN and _operator.hframes == 6:
		_draw_reflection()


func _glow(point: Vector2, radius: Vector2, tint: Color) -> void:
	var zoom := _view.size.x / PLATE.x
	var origin := _view.position + (point - radius) * zoom
	draw_texture_rect(_light, Rect2(origin.round(), radius * (2.0 * zoom)), false, tint)


func _draw_reflection() -> void:
	# 鞋底向下的断续镜像，错开每道水纹，不在源图里烘焙人物。
	var unit := _operator.scale.x
	var frame_x := 96 * _operator.frame
	for i in range(23):
		var offset := roundf(sin(float(i * 7) + _clock * 4.0) * (1.0 + i * 0.22))
		var pos := _feet + Vector2(offset - 48.0, 2 + i * 5) * unit
		var src := Rect2(frame_x, 225 - i * 5, 96, 4)
		draw_texture_rect_region(operator_sheet, Rect2(pos.round(), Vector2(96, -4) * unit), src,
			Color(0.47, 0.61, 0.81, 0.53 - i * 0.021))
