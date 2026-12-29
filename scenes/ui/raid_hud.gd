extends Control
## 只绘制已确认的读数。生命和剩余能量仍由棋盘角色牌显示，此处闪电是出手消耗。
const SHEET := "res://assets/art/yunling/hud/shift.png"
const MARKS := [
	"clock", "player", "danger", "extract", "lock", "task", "check", "map",
	"bag", "menu", "search", "talk", "visit", "collect", "aim", "parry",
	"clear", "rain", "fog", "heat", "cold", "drag", "dodge", "energy",
	"blue", "orange", "purple", "empty", "return", "wait", "step", "pin",
]
const IRON := Color("0b121a")
const ENAMEL := Color("192733f5")
const SEAM := Color("415567")
const PAPER := Color("f1e5ce")
const STEEL := Color("b5c2c6")
const AMBER := Color("ffcf75")
const RED := Color("ff8566")
const MARGIN := 18.0

var _sheet: Texture2D
var _tips: Array[Dictionary] = []
var _font: Font
var _bold: Font
var _area := ""
var _conditions := ""
var _weather := ""
var _equipment: Array[Dictionary] = []
var _clock := ""
var _time_tip := ""
var _remaining := -1.0
var _urgent := false
var _phase := ""
var _task: Dictionary = {}
var _utilities: Array[Dictionary] = []
var prompts: Array[Dictionary] = []
var window_total := 0.0
var _window := -1.0
var _show_keys := false


func _ready() -> void:
	_font = get_theme_default_font()
	_bold = get_theme_font("font", "PanelTitle")
	_sheet = preload(SHEET)
	resized.connect(queue_redraw)


func refresh(model: BattleModel, settings: SettingsModel, area: String, conditions: String,
		weapon_tip: String, turn_tip: String, task: Dictionary, used: int, capacity: int) -> void:
	_area = area
	_conditions = conditions
	_weather = WeatherCatalog.sanitize(model.weather)
	_equipment.clear()
	var weapon := BattleCatalog.weapon(model.equipped_color)
	if not weapon.is_empty():
		var cost := int(weapon.cost)
		_equipment.append({"icon":model.equipped_color, "count":str(model.weapon_damage()), "tip":weapon_tip})
		_equipment.append({"icon":"energy", "count":str(cost), "tip":"攻击耗能 %d  /  当前 %d" % [cost, model.energy], "warn":model.energy < cost})
	else:
		_equipment.append({"icon":"empty", "count":"", "tip":weapon_tip})
	if model.dodge_bonus_ready:
		_equipment.append({"icon":"dodge", "count":"+50%", "tip":"闪避后的攻击加成"})
	for id: String in model.statuses:
		var turns := int(model.statuses[id])
		if turns > 0:
			var def := BattleCatalog.status(id)
			var tip := "%s · %d 回合\n%s" % [def.get("name", id), turns, def.get("desc", "")]
			_equipment.append({"icon":id if id in MARKS else "danger", "count":str(turns), "tip":tip, "warn":true})
	var left := maxi(0, model.turn_limit - model.turn)
	_clock = str(left if model.in_raid() else model.turn)
	_remaining = float(left) / model.turn_limit if model.in_raid() else -1.0
	_urgent = model.in_raid() and left <= maxi(8, model.exit_required + 5)
	_phase = {"player":"player", "enemy":"danger", "extracted":"extract", "win":"check", "lose":"danger"}.get(model.phase, "wait")
	_time_tip = turn_tip
	_task = task
	_utilities = [
		{"icon":"map", "key":settings.key_name("地图"), "tip":"地图 · 任务 / 天气 / 操作说明"},
		{"icon":"bag", "key":settings.key_name("背包"), "tip":"背包  %d / %d 格" % [used, capacity], "count":"%d/%d" % [used, capacity], "warn":used >= capacity},
		{"icon":"menu", "key":"Esc", "tip":"暂停菜单"},
	]
	queue_redraw()


func set_prompts(rows: Array[Dictionary], show_keys: bool, window_seconds: float = -1.0) -> void:
	prompts = rows
	_show_keys = show_keys
	set_window_remaining(window_seconds)


func set_window_remaining(seconds: float) -> void:
	_window = -1.0 if seconds < 0 else clampf(seconds / maxf(window_total, 0.001), 0.0, 1.0)
	queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	for entry: Dictionary in _tips:
		if entry.rect.has_point(at_position):
			return entry.text
	return ""


func _has_point(point: Vector2) -> bool:
	return not _get_tooltip(point).is_empty()


func _tip(rect: Rect2, text: String) -> void:
	_tips.append({"rect":rect, "text":text})


func _width(text: String, px: int = 15) -> float:
	return ceilf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)


func _text(rect: Rect2, text: String, px: int, color: Color, heavy: bool = false) -> void:
	var face := _bold if heavy else _font
	var baseline := rect.get_center().y + (face.get_ascent(px) - face.get_descent(px)) * 0.5
	draw_string(face, Vector2(rect.position.x, roundf(baseline)), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, color)


func _icon(id: String, pos: Vector2) -> void:
	var index := MARKS.find(id)
	if index < 0 or _sheet == null:
		return
	var src := Rect2(Vector2(index % 8, floori(float(index) / 8.0)) * 16, Vector2(16, 16))
	draw_texture_rect_region(_sheet, Rect2(pos.round(), Vector2(32, 32)), src)


## 两级切角、上缘反光、右侧铆钉。不用发光描边区分普通信息。
func _plate(r: Rect2, accent: Color = SEAM) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	draw_rect(Rect2(x + 3, y, w - 6, h + 2), IRON)
	draw_rect(Rect2(x, y + 3, w, h - 6), IRON)
	draw_rect(Rect2(x + 2, y + 2, w - 4, h - 4), ENAMEL)
	draw_rect(Rect2(x + 4, y + 1, w - 8, 1), Color("657984"))
	draw_rect(Rect2(x + 2, y + 4, 3, h - 8), accent)
	draw_rect(Rect2(r.end.x - 7, y + 5, 2, 2), SEAM)


func _meter(r: Rect2, fraction: float, color: Color) -> void:
	draw_rect(r, IRON)
	var amount := roundf(r.size.x * clampf(fraction, 0.0, 1.0))
	if amount > 0:
		draw_rect(Rect2(r.position, Vector2(amount, r.size.y)), color)
	for step: int in range(1, 10):
		draw_rect(Rect2(r.position.x + roundf(r.size.x * step / 10.0), r.position.y, 1, r.size.y), IRON)


func _key(pos: Vector2, key: String) -> float:
	var w := maxf(21, _width(key, 12) + 10)
	var r := Rect2(pos, Vector2(w, 21))
	draw_rect(r, IRON)
	draw_rect(r.grow(-1), Color("263845"))
	draw_rect(Rect2(pos.x + 1, pos.y + 19, w - 2, 1), Color("738995"))
	_text(r, key, 12, STEEL)
	return w


func _draw() -> void:
	_tips.clear()
	if _clock.is_empty():
		return
	_draw_station()
	_draw_clock()
	if _show_keys:
		_draw_utilities()
	_draw_context()


func _draw_station() -> void:
	var title := _area if _area.length() <= 10 else _area.left(9) + "…"
	var label_w := _width(title, 16) + 8
	var start := MARGIN + 47 + label_w
	var w := start + 5
	for mark: Dictionary in _equipment:
		w += 36 + _width(mark.count)
	var r := Rect2(MARGIN, MARGIN, w - MARGIN + 12, 46)
	_plate(r)
	_icon(_weather, Vector2(MARGIN + 9, MARGIN + 7))
	_text(Rect2(MARGIN + 41, MARGIN, label_w, 46), title, 16, PAPER)
	_tip(Rect2(MARGIN, MARGIN, start - MARGIN, 46), _conditions)
	draw_rect(Rect2(start, MARGIN + 10, 1, 26), SEAM)
	var x := start + 5
	for mark: Dictionary in _equipment:
		var n := _width(mark.count)
		_icon(mark.icon, Vector2(x, MARGIN + 7))
		_text(Rect2(x + 32, MARGIN, n + 2, 46), mark.count, 15, RED if mark.get("warn", false) else PAPER)
		_tip(Rect2(x, MARGIN, 36 + n, 46), mark.tip)
		x += 36 + n


func _draw_clock() -> void:
	var n := maxf(52.0, ceilf(_bold.get_string_size(_clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x) + 8)
	var x := size.x - MARGIN - n - 88
	var ink := RED if _urgent else AMBER
	var r := Rect2(x, MARGIN, n + 88, 54)
	_plate(r, ink)
	_icon("clock", Vector2(x + 9, MARGIN + 7))
	_text(Rect2(x + 41, MARGIN, n, 46), _clock, 26, ink, true)
	_icon(_phase, Vector2(r.end.x - 40, MARGIN + 7))
	if _remaining >= 0.0:
		_meter(Rect2(x + 11, MARGIN + 44, r.size.x - 22, 4), _remaining, ink)
	_tip(r, _time_tip)
	if _task.is_empty():
		return
	var num: String = _task.count
	var w := _width(num, 16) + (98 if _task.pending else 68)
	var t := Rect2(x - w - 6, MARGIN, w, 54)
	_plate(t, AMBER if _task.pending else SEAM)
	_icon(_task.icon, t.position + Vector2(9, 7))
	# 夹在黑铁边里的旧工单。待撤离用门和印章双标，不预填已入账刻度。
	var slip := Rect2(t.position + Vector2(43, 10), Vector2(w - 54, 26))
	draw_rect(slip, Color("d6be92"))
	draw_rect(Rect2(slip.position, Vector2(slip.size.x, 2)), PAPER)
	draw_rect(Rect2(slip.end.x - 4, slip.position.y, 4, 4), ENAMEL)
	draw_rect(Rect2(slip.end.x - 6, slip.position.y + 4, 6, 2), Color("a28a63"))
	if _task.pending:
		_icon("check", Vector2(slip.end.x - 32, slip.position.y - 3))
		slip.size.x -= 30
	_text(slip, num, 16, IRON)
	_meter(Rect2(t.position.x + 11, MARGIN + 44, w - 22, 4), _task.fraction, AMBER)
	_tip(t, _task.tip)


func _draw_utilities() -> void:
	var x := size.x - MARGIN
	var y := size.y - MARGIN - 42
	for i: int in range(_utilities.size() - 1, -1, -1):
		var item := _utilities[i]
		var digits: String = item.get("count", "")
		var n := 0.0 if digits.is_empty() else _width(digits, 14) + 7
		var w := 54 + n + maxf(21, _width(item.key, 12) + 10)
		x -= w
		var r := Rect2(x, y, w, 42)
		_plate(r)
		_icon(item.icon, Vector2(x + 7, y + 5))
		if n > 0:
			_text(Rect2(x + 37, y, n, 42), digits, 14, RED if item.warn else PAPER)
		_key(Vector2(x + 42 + n, y + 10), item.key)
		_tip(r, item.tip)
		x -= 4


func _draw_context() -> void:
	var bottom := size.y - MARGIN - (50 if _show_keys else 0)
	for row: Dictionary in prompts:
		var key: String = row.get("key", "")
		var caption: String = row.get("text", "")
		var text := caption if caption.length() <= 18 else caption.left(17) + "…"
		var key_w := 0.0 if key.is_empty() else maxf(21, _width(key, 12) + 10) + 10
		var w := 60 + _width(text, 16) + key_w
		var x := size.x - MARGIN - w
		var ink := RED if row.get("warn", false) else AMBER
		# 多种交锋应对共用一个窗口，只给最下方主动作画倒计时。
		var ratio: float = row.get("fraction", _window if row == prompts.front() else -1.0)
		var h := 50 if ratio >= 0 else 42
		var r := Rect2(x, bottom - h, w, h)
		_plate(r, ink)
		_icon(row.icon, r.position + Vector2(8, 5))
		_text(Rect2(x + 42, r.position.y, w - key_w - 54, 42), text, 16, ink)
		if key_w > 0:
			_key(Vector2(r.end.x - key_w, r.position.y + 10), key)
		if ratio >= 0:
			_meter(Rect2(x + 10, bottom - 9, w - 20, 4), ratio, ink)
		_tip(r, row.get("tip", caption))
		bottom -= h + 5
