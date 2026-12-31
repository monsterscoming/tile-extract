class_name PawnshopView
extends Control
## 1280 × 720 柜台机位；只呈现数据、发出操作意图。

signal destination_chosen(destination: String)
signal customer_served(token: String, sell: bool)
signal customer_closed(cancelled: bool)

const BACKDROP := preload("res://assets/art/yunling/pawnshop/interior.png")
const HOTSPOT := preload("res://scenes/ui/shop_hotspot.gd")
const GRID := preload("res://scenes/ui/grid_view.gd")
const SKIN := preload("res://assets/art/field.tres")
const DIALOGUE := preload("res://scenes/ui/dialogue_layer.tscn")
const SHELF_RECT := Rect2(417, 511, 498, 157)
const SHELF_CELL := 31
const SHELF_PAD := 1.0
const SHELF_TALK_HEIGHT := 120.0

var hotspots: Dictionary = {}
var phone_status := ""
var customer_dialogue: DialogueLayer
var _phone_label: Label
var _ledger_label: Label
var _balance_label: Label
var _grid: GridGridView
var container_views: Array[GridGridView] = []
var _container_scrolls: Array[ScrollContainer] = []
var _deal_label: Label
var _name_label: Label
var _trade_ready := false
var _offer: Dictionary = {}
var _stock: Array[Dictionary] = []
# 会话快照只服务表现：结算通知到达时，旧客人先说完告别，再换下一位。
var _speaking_offer: Dictionary = {}
var _customer_open := false
var _customer_settled := false
var _customer_busy := false
var _arrival := 1.0
var _arrival_tween: Tween
var _rain_time := 0.0
var _refresh_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_label("云岭当铺", Rect2(32, 18, 240, 38), 28, PixelUI.TEXT)
	_label("一九九三  /  沈会计留下的柜台", Rect2(34, 57, 300, 24), 14)
	_balance_label = _label("", Rect2(944, 22, 180, 28), 18, PixelUI.ENAMEL_PAPER)
	_hotspot("map", "出门行动", "M", Rect2(40, 110, 308, 214))
	_hotspot("phone", "拿起电话", "C", Rect2(145, 338, 187, 132))
	_hotspot("ledger", "翻开账本", "J", Rect2(875, 386, 222, 98))
	_hotspot("photo", "旧合影", "", Rect2(946, 156, 143, 122))
	_hotspot("workshop", "修缮工坊", "U", Rect2(1110, 118, 145, 228))
	_hotspot("stash", "打开货柜", "B", Rect2(30, 505, 314, 168))
	_hotspot("customer", "招呼客人", "V", Rect2(516, 184, 248, 200))
	_phone_label = _label("", Rect2(80, 476, 310, 24), 13, PixelUI.ENAMEL_PAPER)
	_phone_label.name = "PhoneStatus"
	_phone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phone_label.hide()
	_ledger_label = _label("", Rect2(900, 489, 328, 24), 13)
	_ledger_label.name = "TrackedTask"
	_ledger_label.hide()
	var tray := _make_grid("counter", CounterModel.TRAY_SIZE, 26)
	tray.name = "TradeGrid"
	tray.position = Vector2(457, 392)
	add_child(tray)
	# 名字与需求并排落在交易格下方的搪瓷铭牌上，不压台面木纹、不被交易格遮挡。
	_name_label = _label("", Rect2(466, 464, 142, 24), 14, PixelUI.ENAMEL_PAPER)
	_deal_label = _label("", Rect2(612, 464, 204, 24), 14, PixelUI.ENAMEL_AMBER)
	_deal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_grid = _make_container("shelf", "", SHELF_RECT)
	_grid.name = "ShelfGrid"
	_grid.cell_size = SHELF_CELL
	_grid.padding = SHELF_PAD
	_grid.grid_width = ShelfModel.SIZE.x
	_grid.grid_height = ShelfModel.SIZE.y
	customer_dialogue = DIALOGUE.instantiate() as DialogueLayer
	customer_dialogue.name = "CustomerDialogue"
	customer_dialogue.z_index = 20
	add_child(customer_dialogue)
	# 只隐藏本实例的教学；局内对话保持原状。
	customer_dialogue.hint_label.hide()
	customer_dialogue.option_chosen.connect(_customer_choice)


func _make_grid(source: String, cells: Vector2i, pixels: int) -> GridGridView:
	var grid := GRID.new() as GridGridView
	grid.source = source
	grid.grid_width = cells.x
	grid.grid_height = cells.y
	grid.cell_size = pixels
	grid.padding = 3
	grid.art = SKIN
	grid.preview_items = false
	grid.accept_drop = true
	grid.accept_sources = PackedStringArray(CounterModel.SOURCES)
	container_views.append(grid)
	return grid


func _make_container(source: String, caption: String, rect: Rect2) -> GridGridView:
	if not caption.is_empty():
		_label(caption, Rect2(rect.position - Vector2(0, 24), Vector2(rect.size.x, 22)), 14)
	var scroll := ScrollContainer.new()
	scroll.name = source.to_pascal_case() + "Scroll"
	scroll.position = rect.position
	scroll.size = rect.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	_container_scrolls.append(scroll)
	var grid := _make_grid(source, Vector2i(6, 4), 32)
	scroll.add_child(grid)
	return grid


func set_counter_state(counter: CounterModel, ready: bool) -> void:
	if not counter.active:
		return
	_trade_ready = ready
	_stock.clear()
	for view: GridGridView in container_views:
		var grid := counter.grid(view.source)
		view.grid_width = grid.width
		view.grid_height = grid.height
		view.update_minimum_size()
		view.size = view.get_combined_minimum_size()
		view.set_state(grid.get_items())
		if view.source != "counter":
			_stock.append_array(grid.get_items())
	if _customer_open and not _customer_busy and not _customer_settled:
		_present_customer_offer()


func _hotspot(id: String, caption: String, key: String, rect: Rect2) -> void:
	var button := HOTSPOT.new() as ShopHotspot
	button.name = id.to_pascal_case() + "Hotspot"
	button.caption = caption
	button.key_hint = key
	button.position = rect.position
	button.size = rect.size
	button.pressed.connect(func() -> void: destination_chosen.emit(id))
	hotspots[id] = button
	add_child(button)


func _label(value: String, rect: Rect2, font_size: int, color := PixelUI.TEXT_SUB) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", PixelUI.ENAMEL_DEEP)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(label)
	return label


func set_ledger(credits: int, task: String, has_rewards: bool) -> void:
	_balance_label.text = "柜上余款  ◇ %d" % credits
	_ledger_label.text = task
	_ledger_label.visible = not task.is_empty() and not _customer_open
	(hotspots.ledger as ShopHotspot).attention = has_rewards
	(hotspots.ledger as ShopHotspot).queue_redraw()


func set_phone(status: String, ringing: bool, pending: bool) -> void:
	phone_status = status
	_phone_label.text = status
	_phone_label.visible = not status.is_empty() and not _customer_open
	var spot := hotspots.phone as ShopHotspot
	spot.caption = "接起电话" if ringing else "拿起电话"
	spot.attention = ringing or pending
	spot.queue_redraw()


func set_inventory(items: Array[Dictionary]) -> void:
	# 保留真实坐标；完整大厅状态由 set_counter_state 一次镜像货架与台面。
	_stock = items.duplicate(true)
	_grid.set_state(items)


func set_customer(offer: Dictionary) -> void:
	var changed: bool = offer.get("token", "") != _offer.get("token", "")
	_offer = offer
	_deal_label.text = ""
	_name_label.text = ""
	var displayed_offer := _speaking_offer if _customer_open else offer
	if not displayed_offer.is_empty():
		var action := "带来" if displayed_offer.get("kind", "buy") == "sell" else "求购"
		_name_label.text = String(displayed_offer.get("name", ""))
		_deal_label.text = "%s %s ×1   ·   %d" % [
			action, LootCatalog.item_def(displayed_offer.item).name, displayed_offer.price]
	var spot := hotspots.customer as ShopHotspot
	# 人物本身就是来客提示，不再在窗口上叠一行通知。
	spot.attention = false
	spot.caption = "招呼客人" if not offer.is_empty() else ""
	spot.disabled = offer.is_empty()
	spot.mouse_default_cursor_shape = Control.CURSOR_ARROW if spot.disabled else Control.CURSOR_POINTING_HAND
	spot.queue_redraw()
	if changed and not _customer_open:
		_arrive_customer()
	queue_redraw()


func open_customer() -> void:
	if _offer.is_empty() or _customer_open:
		return
	_customer_open = true
	# 营业中容器仍可操作，其他物件由 main 的会话门禁拦截。
	customer_dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for scroll: ScrollContainer in _container_scrolls:
		scroll.size.y = SHELF_TALK_HEIGHT
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_customer_settled = false
	_customer_busy = false
	_speaking_offer = _offer.duplicate()
	for spot: ShopHotspot in hotspots.values():
		spot.focus_mode = Control.FOCUS_NONE
	_phone_label.hide()
	_ledger_label.hide()
	get_viewport().gui_release_focus()
	_present_customer_offer()
	queue_redraw()


func close_customer() -> void:
	var was_open := _customer_open
	var unsettled := _customer_open and not _customer_settled
	var changed: bool = _speaking_offer.get("token", "") != _offer.get("token", "")
	_customer_open = false
	_customer_busy = false
	_customer_settled = false
	_speaking_offer.clear()
	if customer_dialogue != null:
		customer_dialogue.dismiss()
		# 退场黑边只做表现，不再拦截下一次物件点击。
		customer_dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spot: ShopHotspot in hotspots.values():
		spot.focus_mode = Control.FOCUS_ALL
	_phone_label.visible = not _phone_label.text.is_empty()
	_ledger_label.visible = not _ledger_label.text.is_empty()
	for scroll: ScrollContainer in _container_scrolls:
		scroll.size.y = SHELF_RECT.size.y
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if was_open:
		customer_closed.emit(unsettled)
	if was_open and changed:
		_arrive_customer()
	queue_redraw()


func customer_is_open() -> bool:
	return _customer_open


func customer_waiting_for_farewell() -> bool:
	return _customer_open and (_customer_busy or _customer_settled)


func customer_portrait() -> String:
	var visitor := _speaking_offer if _customer_open else _offer
	return String(visitor.get("portrait", ""))


func handle_customer_key(code: int) -> void:
	if _customer_open and not customer_dialogue.is_locked():
		customer_dialogue.handle_key(code)


## main.gd 将命令结果交还视图；库存与信用仍只由原命令改变。
func finish_customer(applied: bool, reason: String, sell: bool) -> void:
	if not _customer_open:
		return
	_customer_busy = false
	if applied:
		_customer_settled = true
		var reply := String(_speaking_offer.get("sold_line" if sell else "leave_line", "回见。"))
		customer_dialogue.present(String(_speaking_offer.token) + ":farewell",
			String(_speaking_offer.name), "", reply,
			[{"id": "bye", "text": "慢走。", "tone": "normal"}])
	else:
		customer_dialogue.present(String(_speaking_offer.token) + ":unavailable", "陈默", "",
			reason, [{"id": "back", "text": "再看看。", "tone": "normal"}])
	_place_customer_options()


func _stock_count(id: String) -> int:
	var count := 0
	for item: Dictionary in _stock:
		if String(item.def_id) == id:
			count += 1
	return count


func _present_customer_offer() -> void:
	if _speaking_offer.is_empty():
		return
	var buying: bool = _speaking_offer.get("kind", "buy") == "sell"
	var options: Array[Dictionary] = []
	if _trade_ready:
		options.append({"id": "sell", "tone": "new",
			"text": ("确认收货  −%d" if buying else "确认交货  +%d") % _speaking_offer.price})
	options.append({"id": "pass", "tone": "normal",
		"text": "这回先不收了。" if buying else "这回没合适的，抱歉。"})
	options.append({"id": "wait", "text": "先等等。", "tone": "normal"})
	customer_dialogue.present("%s:offer:%s" % [_speaking_offer.token, str(_trade_ready)],
		String(_speaking_offer.name), "", String(_speaking_offer.line), options)
	_place_customer_options()


func _place_customer_options() -> void:
	# 选项放在右侧账本上方，不能盖住台面和下方任一容器。
	var options := customer_dialogue.options_box
	options.set_anchors_preset(Control.PRESET_TOP_LEFT)
	options.grow_horizontal = Control.GROW_DIRECTION_END
	options.grow_vertical = Control.GROW_DIRECTION_END
	options.position = Vector2(936, 360)
	options.size = Vector2(304, 0)


func _customer_choice(option_id: String) -> void:
	if not _customer_open or _customer_busy or customer_dialogue.is_locked():
		return
	if customer_dialogue.is_typing():
		customer_dialogue.handle_key(KEY_SPACE)
		return
	if option_id not in customer_dialogue.option_ids():
		return
	match option_id:
		"bye", "wait":
			close_customer()
		"back":
			_present_customer_offer()
		"sell", "pass":
			if _customer_settled:
				return
			_customer_busy = true
			customer_served.emit(String(_speaking_offer.token), option_id == "sell")


func _arrive_customer() -> void:
	if _arrival_tween != null and _arrival_tween.is_valid():
		_arrival_tween.kill()
	_arrival = 0.0
	_arrival_tween = create_tween()
	_arrival_tween.tween_property(self, "_arrival", 1.0, 0.35).set_trans(Tween.TRANS_QUAD)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_rain_time += delta
	_refresh_time += delta
	if _refresh_time > 0.075:
		_refresh_time = 0.0
		queue_redraw()


func _draw() -> void:
	draw_texture_rect(BACKDROP, Rect2(Vector2.ZERO, size), false)
	# 雨只落在营业窗口内，人物画在雨前、柜台后。
	for i: int in range(32):
		var x := 444.0 + fmod(float(i * 89), 388.0)
		var y := 164.0 + fmod(float(i * 31) + _rain_time * 92.0, 218.0)
		draw_line(Vector2(x, y), Vector2(x - 2, minf(390, y + 9)),
			PixelUI.with_alpha(PixelUI.ENAMEL_RAIN, 0.14), 1)
	_draw_customer()
	if not customer_portrait().is_empty():
		# 来客名字与需求铭牌：黑铁蓝灰底 + 1px 折边 + 左上灯纸高光，与大厅窗框同源。
		var plate := Rect2(457, 460, 366, 30)
		draw_rect(plate, PixelUI.with_alpha(PixelUI.ENAMEL_DEEP, 0.88))
		draw_rect(plate, PixelUI.ENAMEL_EDGE, false, 1)
		draw_rect(Rect2(plate.position, Vector2(plate.size.x - 1.0, 1.0)), PixelUI.ENAMEL_PAPER)
	draw_rect(Rect2(0, 0, size.x, 85), PixelUI.with_alpha(PixelUI.DIM, 0.36))


## 临时像素半身像：用不同发型、帽子、衣色辨认来客，后续可替换正式画像。
func _draw_customer() -> void:
	var portrait := customer_portrait()
	if portrait.is_empty():
		return
	var coat := Color("59614d")
	var skin := Color("bc936e")
	if portrait == "granny":
		coat = Color("665972")
		skin = Color("c4a183")
	elif portrait == "miner":
		coat = Color("455b66")
		skin = Color("ad8260")
	var edge := Color("272c2b")
	var shade := coat.darkened(0.28)
	var origin := Vector2(536 + roundf((1.0 - _arrival) * 36.0), 174)
	draw_set_transform(origin, 0.0, Vector2(4, 4))
	# 下沿止于窗台上方，不能把画像画到柜台前。
	draw_colored_polygon(PackedVector2Array([
		Vector2(1, 55), Vector2(4, 39), Vector2(15, 32), Vector2(21, 30),
		Vector2(31, 30), Vector2(38, 33), Vector2(47, 39), Vector2(51, 55),
	]), edge)
	draw_colored_polygon(PackedVector2Array([
		Vector2(3, 55), Vector2(6, 40), Vector2(18, 33), Vector2(34, 33),
		Vector2(45, 40), Vector2(49, 55),
	]), coat)
	draw_rect(Rect2(7, 42, 6, 13), shade)
	draw_rect(Rect2(40, 42, 6, 13), shade)
	draw_rect(Rect2(23, 28, 7, 8), skin.darkened(0.15))
	draw_colored_polygon(PackedVector2Array([
		Vector2(17, 34), Vector2(22, 32), Vector2(26, 37), Vector2(31, 32),
		Vector2(36, 35), Vector2(30, 41), Vector2(22, 41),
	]), Color("b6aa8b") if portrait != "miner" else shade)
	draw_rect(Rect2(25, 40, 2, 15), shade)
	for y: int in [43, 49, 54]:
		draw_rect(Rect2(28, y, 1, 1), Color("b8a27c"))
	# 头部轮廓、耳朵与面部明暗。
	draw_rect(Rect2(18, 7, 16, 20), edge)
	draw_rect(Rect2(17, 17, 18, 6), skin.darkened(0.12))
	draw_colored_polygon(PackedVector2Array([
		Vector2(19, 10), Vector2(32, 10), Vector2(33, 24), Vector2(29, 30),
		Vector2(23, 30), Vector2(19, 25),
	]), skin)
	draw_rect(Rect2(19, 14, 3, 10), skin.darkened(0.12))
	draw_rect(Rect2(23, 12, 7, 3), skin.lightened(0.12))
	draw_rect(Rect2(21, 18, 3, 1), edge)
	draw_rect(Rect2(28, 18, 3, 1), edge)
	draw_rect(Rect2(26, 20, 1, 3), skin.darkened(0.25))
	draw_rect(Rect2(24, 26, 5, 1), skin.darkened(0.4))
	if portrait == "granny":
		draw_rect(Rect2(22, 3, 9, 5), Color("aaa89c"))
		draw_rect(Rect2(18, 7, 16, 5), Color("92958f"))
		draw_rect(Rect2(18, 11, 3, 7), Color("b5b4a6"))
		draw_rect(Rect2(31, 11, 3, 7), Color("b5b4a6"))
		draw_rect(Rect2(22, 23, 2, 1), skin.darkened(0.25))
		draw_rect(Rect2(29, 23, 2, 1), skin.darkened(0.25))
	elif portrait == "miner":
		draw_rect(Rect2(17, 5, 18, 8), Color("9e8150"))
		draw_rect(Rect2(15, 12, 22, 3), Color("665a3b"))
		draw_rect(Rect2(23, 7, 7, 5), edge)
		draw_rect(Rect2(25, 8, 3, 3), Color("dac88e"))
		draw_rect(Rect2(32, 22, 2, 3), skin.darkened(0.3))
	else:
		draw_rect(Rect2(17, 6, 17, 7), Color("464438"))
		draw_rect(Rect2(16, 12, 21, 2), Color("33392e"))
		draw_rect(Rect2(32, 14, 2, 4), edge)
	# 袖口与扶在窗台边的双手。
	draw_rect(Rect2(8, 51, 9, 4), skin.darkened(0.1))
	draw_rect(Rect2(36, 51, 9, 4), skin)
	draw_set_transform(Vector2.ZERO)
