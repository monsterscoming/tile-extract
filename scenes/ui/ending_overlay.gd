class_name EndingOverlay
extends Control
## 开放式结局过场（纯视图）：电影镜头卡式字幕逐镜淡入淡出。
## 铁律：不明示主角遗憾与亲人身份、不给大团圆解答、不弹胜利结算；结尾按钮「日子接着过」收起后回到大厅。

signal finished

const HOLD_MIN := 4.6
const HOLD_MAX := 9.5
const FADE_TIME := 0.35

@onready var shade: ColorRect = %EndShade
@onready var title_label: Label = %EndTitle
@onready var count_label: Label = %EndCount
@onready var body_label: Label = %EndBody
@onready var hint_label: Label = %EndHint
@onready var next_btn: Button = %EndNextBtn
@onready var continue_btn: Button = %EndContinueBtn

var _shots: Array[String] = []
var _idx := 0
var _hold_left := 0.0
var _done := true
var _tween: Tween = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_label.add_theme_color_override("font_color", Color(0.85, 0.72, 0.42))
	title_label.add_theme_font_size_override("font_size", 15)
	count_label.add_theme_color_override("font_color", Color(0.62, 0.58, 0.48))
	count_label.add_theme_font_size_override("font_size", 14)
	body_label.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82))
	body_label.add_theme_font_size_override("font_size", 23)
	body_label.add_theme_constant_override("line_spacing", 12)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_color_override("font_color", Color(0.56, 0.53, 0.46))
	hint_label.add_theme_font_size_override("font_size", 13)
	next_btn.theme_type_variation = &"Action"
	continue_btn.theme_type_variation = &"Action"
	continue_btn.add_theme_font_size_override("font_size", 20)
	next_btn.focus_mode = Control.FOCUS_NONE
	continue_btn.focus_mode = Control.FOCUS_NONE
	next_btn.pressed.connect(advance)
	continue_btn.pressed.connect(_complete)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if body_label == null:
		return
	shade.offset_left = 0.0
	shade.offset_top = 0.0
	shade.offset_right = 0.0
	shade.offset_bottom = 0.0
	title_label.position = Vector2(110, 72)
	title_label.size = Vector2(700, 26)
	count_label.position = Vector2(size.x - 330, 72)
	count_label.size = Vector2(220, 26)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body_label.position = Vector2(110, size.y * 0.27)
	body_label.size = Vector2(size.x - 220, size.y * 0.42)
	hint_label.position = Vector2(110, size.y - 102)
	hint_label.size = Vector2(size.x - 440, 30)
	next_btn.position = Vector2(size.x - 278, size.y - 114)
	next_btn.size = Vector2(168, 50)
	continue_btn.position = Vector2(size.x * 0.5 - 130, size.y - 126)
	continue_btn.size = Vector2(260, 56)


## 由 PhoneModel 已完成记录生成镜头文本（含只与「帮过多少人」有关的蒙太奇与亲人意象暗示，不明说遗憾）。
static func build_shots(phone: PhoneModel) -> Array[String]:
	var shots: Array[String] = []
	shots.append("夜里十一点多，家属院的灯一盏接一盏熄下去。\n窗外偶尔传来一声煤炉捅火的轻响，远处铁轨上的货车拉了一声闷笛。\n桌上那部黑色电话安安静静地待着，话筒刚放稳，好像刚才那一通电话从来没有来过。")

	# 你帮过的人今晚如何（只列真正在剧本里回应过的联系人；结局好坏都在日常里继续）
	var montage: PackedStringArray = PackedStringArray()
	montage.append(_life_line_for(phone, "mole",
		"老许在巷口摆摊，把新买的小人书揣在最里层口袋，逢人就掏出来说：「这是我孙子爱看的。」",
		"老许还在南巷收旧货，水泵修好了，只是雨大的时候他总爱在电话亭站一会儿。"))
	montage.append(_life_line_for(phone, "sister_ash",
		"林兰换了药箱，卫生院后巷多装了盏灯，外地来打工的夜里也敢敲门看病。",
		"林兰还在卫生院值夜班，白大褂洗得很干净，只是晚上格外沉默。"))
	montage.append(_life_line_for(phone, "sparks",
		"小芳的修理铺添了台新倒带机，橱窗里贴着手写纸条：「贵重带子先寄存，急用帮忙修。」",
		"小芳的铺子还亮着灯箱，电视里放着热闹的晚会，一台台彩电映着窗玻璃。"))
	montage.append(_life_line_for(phone, "harbor",
		"陈伯下班路过码头小卖部，总拎着一网兜橘子给相熟的人分，嗓门还是那么亮。",
		"陈伯跟工友们在码头边上喝散装酒，喝着喝着就不说话了，看江上的船。"))
	montage.append(_life_line_for(phone, "broker",
		"老白换了新皮包，可谈生意前总习惯先把别人的急事记在小本子上，一笔一划。",
		"老白的皮包又鼓了一圈，BP 机整天响个不停，只是坐车的时候总靠窗闭着眼。"))
	montage.append(_life_line_for(phone, "dispatch",
		"邮电局绿灯罩的台灯下，方姐接转着一通通长途。最底下那格抽屉里锁着一个牛皮纸信封。",
		"邮电支局的夜班灯通宵亮着，方姐把一沓沓话单抚平，按日期码得整整齐齐。"))

	var block_a: PackedStringArray = PackedStringArray()
	var block_b: PackedStringArray = PackedStringArray()
	var count_line := 0
	for line: String in montage:
		if line.is_empty():
			continue
		count_line += 1
		if block_a.size() < 3:
			block_a.append(line)
		elif block_b.size() < 3:
			block_b.append(line)
	if count_line == 0:
		block_a.append("这些天你接起过的每一通电话，都只是在别人的日子里添了一点动静：多送的一卷胶带、多垫的几十块钱、一句没说出口的宽心话。")
		block_b.append("没有谁因此过上了大戏里的好日子。大家第二天还是要上班、挤公交、交房租、给老家的父母写信。")
	if not block_a.is_empty():
		shots.append("\n".join(block_a))
	if not block_b.is_empty():
		shots.append("\n".join(block_b))

	# 亲人暗示镜头：只有「半个称呼」和贴身小物件，从不出现名字、死因或当年经过
	shots.append("回到屋里，台灯还开着。\n书桌最底下那一格，压着一封写了半截的信，纸边已经泛黄发软。\n收信人那一栏只写了半个称呼，后面空着一大片——有些名字你每天都在心里过一遍，可从没在电话里念出来过。\n桌角那只掉了漆的小铁皮青蛙，被你的手指摩挲得发亮。")

	shots.append("你拉开窗帘一条缝，看着对面筒子楼亮着的几扇窗。\n你没把那个旧号码拨回去，也没有去问那个声音到底是谁。\n不是不想。是有些遗憾，压根就没有能补回去的那一天。")

	shots.append("后半夜你睡了一觉，梦见还是那条很长的走廊，尽头有人喊你的名字，你没有听清。\n醒来时天蒙蒙亮，楼下传来自行车铃铛响，卖豆腐脑的梆子敲了两下，空气里有一股煤烟和豆浆混在一起的味道。")

	shots.append("桌上那部电话又响了。\n也许是马站长找你去站里，也许是哪家不认识的街坊遇上了难处。\n你套上那件洗得发白的蓝工装，把拉链拉到顶，走过去把听筒拿起来。\n\n「喂，听得见，你说。」\n\n一九九三，秋。日子接着过。")
	return shots


static func _life_line_for(phone: PhoneModel, contact_id: String, helped: String, rough: String) -> String:
	if phone == null:
		return ""
	# call_id 与 contact_id 不同：按已完成剧目的联系人反查结局好坏
	for call_id: Variant in phone.completed.keys():
		var def := PhoneCatalog.call_def(String(call_id))
		if String(def.get("contact", "")) == contact_id:
			var oc := String(phone.completed[call_id])
			return helped if oc == "success" else rough
	return ""


func play(shots: Array) -> void:
	_shots.clear()
	for s: Variant in shots:
		_shots.append(String(s))
	_idx = 0
	_done = false
	if _shots.is_empty():
		_done = true
		return
	visible = true
	modulate.a = 1.0
	get_viewport().gui_release_focus()
	_show_current()


func shot_count() -> int:
	return _shots.size()


func current_index() -> int:
	return _idx


func is_done() -> bool:
	return _done


func advance() -> void:
	if not visible or _done:
		return
	if _idx < _shots.size() - 1:
		_idx += 1
		_show_current()
	else:
		_complete()


func handle_key(code: int) -> bool:
	if not visible:
		return false
	match code:
		KEY_ESCAPE:
			# Esc 直接跳到最后一镜（仍留给玩家亲手按下「日子接着过」，不替玩家关掉结局）
			_idx = maxi(0, _shots.size() - 1)
			_show_current()
			return true
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			advance()
			return true
	return true


func _process(delta: float) -> void:
	if not visible or _done:
		return
	if _idx >= _shots.size() - 1:
		return
	_hold_left -= delta
	if _hold_left <= 0.0:
		advance()


func _show_current() -> void:
	if _idx < 0 or _idx >= _shots.size():
		return
	var text := _shots[_idx]
	body_label.text = text
	count_label.text = "镜头 %02d / %02d" % [_idx + 1, _shots.size()]
	var is_last := _idx == _shots.size() - 1
	next_btn.visible = not is_last
	continue_btn.visible = is_last
	hint_label.text = "按「日子接着过」或 Enter 回到今天" if is_last else "Space / Enter 下一句 · 也可以坐着让它自己往下走"
	_hold_left = clampf(float(text.length()) * 0.12, HOLD_MIN, HOLD_MAX)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	body_label.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(body_label, "modulate:a", 1.0, FADE_TIME)
	_layout()


func _complete() -> void:
	if _done:
		return
	_done = true
	visible = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_shots.clear()
	finished.emit()
