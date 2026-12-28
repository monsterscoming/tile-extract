extends SceneTree
## 临时截图工具：跑 start/main 各页与战斗 HUD，把 1280×720 视口存成 PNG 供人工目检。
## 用法：godot --path . --script res://tools/capture_ui.gd

const OUT_DIR := "res://docs/design/ui/_shots/"


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int = 6) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
	print("SHOT ", name)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	change_scene_to_file("res://scenes/start.tscn")
	await _frames(12)
	await _shot("01_start")
	var start := current_scene
	start.get_node("%StartButton").pressed.emit()
	await _frames(14)
	var main := current_scene
	for i: int in range(4):
		main.call("_show_page", i)
		await _frames(8)
		await _shot("02_lobby_page%d" % i)
	# 大厅：切回首页再开暂停菜单与设置弹窗
	main.call("_show_page", 0)
	await _frames(4)
	main.call("_pause")
	await _frames(8)
	await _shot("03_pause")
	var ui := root.get_node("UIManager")
	var pause_top := ui.call("get_top") as Control
	(pause_top.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(10)
	await _shot("03b_settings")
	ui.call("pop_panel")  # 关设置
	await _frames(4)
	ui.call("pop_panel")  # 关闭暂停菜单
	await _frames(6)
	# 进入战斗：行动准备 → 确认出击 → HUD
	(main.get_node("%BattleButton") as Button).pressed.emit()
	await _frames(8)
	var top := ui.call("get_top") as Control
	if top != null:
		(top.get_node("%Accept") as Button).pressed.emit()
	await _frames(40)
	await _shot("04_battle")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_M
	root.push_input(key, true)
	await _frames(10)
	await _shot("05_battle_map")
	quit(0)
