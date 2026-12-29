extends SceneTree
## godot --path . --script res://tools/art/stage_check.gd [-- --shots]
## 用 --headless 可无窗口跑断言；图形模式的 --shots 只写 stage/.plates/ 下的核对图。

const STAGE := "res://assets/art/yunling/stage/"
var _failed := false


func _initialize() -> void:
	_check_stage.call_deferred()


func _require(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _settle() -> void:
	for i in range(8):
		await process_frame


func _view(node: Node, outside: bool) -> void:
	var who := node.get_node("OperatorSprite") as Sprite2D
	var rain := node.get_node("HubStageFront" if outside else "WindowRain") as Sprite2D
	var file := "title" if outside else "hub"
	_require(node.get("backdrop").resource_path == STAGE + file + ".png", file + " background")
	_require(who.texture.resource_path == STAGE + "chen_mo_idle.png" and who.hframes == 6, "character")
	_require(rain.hframes == 4 and rain.vframes == 4, "rain grid")
	_require((rain.get_index() > who.get_index()) == outside, "rain occlusion")
	_require(who.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and rain.texture_filter == who.texture_filter, "filter")
	var initial := rain.frame
	var start := who.position
	node.call("_process", 0.42)
	_require(initial != rain.frame and who.position == start, "motion and foot lock")
	if DisplayServer.get_name() != "headless" and "--shots" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		var path := ProjectSettings.globalize_path(STAGE + ".plates/" + file + "_check.png")
		_require(picture.save_png(path) == OK, "save screenshot")
	print(file, " / ", node.get("size"), " / operator ", who.position, " scale ", who.scale)


func _check_stage() -> void:
	change_scene_to_file("res://scenes/start.tscn")
	await _settle()
	var entry := current_scene.get_node("%StartButton") as Button
	_require(entry.has_focus(), "start focus")
	await _view(current_scene.get_node("Root/Background"), true)
	entry.pressed.emit()
	await _settle()
	var stage := current_scene.get_node("%HubPage/HubStage")
	await _view(stage, false)
	(current_scene.get_node("%StashTab") as Button).pressed.emit()
	await _settle()
	_require(not stage.is_visible_in_tree(), "hide hub")
	(current_scene.get_node("%HomeTab") as Button).pressed.emit()
	await _settle()
	_require(stage.is_visible_in_tree(), "resume hub")
	print("STAGE_CHECK_FAILED" if _failed else "STAGE_CHECK_OK")
	if _failed or DisplayServer.get_name() == "headless":
		quit(1 if _failed else 0)
	else:
		# 图形模式走项目正常关停，让已启动的环境音有时间结束。
		root.get_node("GameFlow").call("shutdown")
