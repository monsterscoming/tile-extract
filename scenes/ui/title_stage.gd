extends Control
## 标题远景以整幅画面为主，雨线只做轻微环境变化。

const BACKDROP := preload("res://assets/art/yunling/pawnshop/title.png")
var _time := 0.0
var _tick := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_time += delta
	_tick += delta
	if _tick > 0.08:
		_tick = 0
		queue_redraw()


func _draw() -> void:
	var zoom := maxf(size.x / 1280.0, size.y / 720.0)
	var image_size := Vector2(1280, 720) * zoom
	var origin := (size - image_size) * 0.5
	draw_texture_rect(BACKDROP, Rect2(origin, image_size), false)
	for i: int in range(20):
		var x := fmod(float(i * 139), size.x)
		var y := fmod(float(i * 63) + _time * 75, size.y)
		draw_line(Vector2(x, y), Vector2(x - 2, y + 12), Color(0.6, 0.78, 0.82, 0.1), 1)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.03, 0.045, 0.08))
	for i: int in range(10):
		var t := float(i) / 9.0
		draw_rect(Rect2(0, size.y * (0.68 + t * 0.32), size.x, size.y * 0.04),
			Color(0.01, 0.025, 0.04, 0.08 + t * 0.22))
