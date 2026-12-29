extends SceneTree
## 生成真实游戏画面供排版验收。图形模式 --script 不读写玩家档案。
const DEST := "res://builds/night/"
var overview := Image.create(1280, 1080, false, Image.FORMAT_RGB8)
var index := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n := 6) -> void:
	for i: int in range(n):
		await process_frame


func _capture(id: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	if image.save_png(DEST + id + ".png") != OK:
		push_error("截图无法保存：" + id)
	print(id, "  ", image.get_size())
	image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	overview.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i((index % 2) * 640, floori(index / 2.0) * 360))
	index += 1


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/start.tscn")
	await _frames(15)
	await _capture("01_title")
	current_scene.get_node("%StartButton").pressed.emit()
	await _frames(18)
	var home := current_scene
	await _capture("02_hub")
	home.get_node("%TasksTab").pressed.emit()
	var board: Variant = home.get_node("%TasksPage")
	board.focus_task("night_mail")
	await _capture("03_orders")
	home.get_node("%QuestEditor").pressed.emit()
	await _frames()
	var stack := root.get_node("UIManager")
	var panel: Variant = stack.call("get_top")
	if panel == null or not panel.has_method("_open"):
		push_error("任务工坊打开失败")
		quit(1)
		return
	panel._sheet.select("source", "night_switch")
	panel._source_changed()
	panel._open("night_switch", true)
	await _capture("04_workshop")
	stack.call("pop_panel")
	await _frames()
	home.get_node("%StashTab").pressed.emit()
	await _frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DEST + "07_inventory.png")
	home.get_node("%TasksTab").pressed.emit()
	board.action_requested.emit("accept", "night_mail")
	home.get_node("%HomeTab").pressed.emit()
	await _frames()
	home.get_node("%BattleButton").pressed.emit()
	await _frames()
	var confirm: Variant = stack.call("get_top")
	if confirm == null:
		push_error("行动简报未打开")
		quit(1)
		return
	confirm.get_node("%Accept").pressed.emit()
	await _frames(40)
	await _capture("05_night")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_M
	root.push_input(key, true)
	await _capture("06_map")
	overview.save_png(DEST + "preview.png")
	quit()
