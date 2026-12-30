extends SceneTree
## 默认使用随项目保留的真实网站样例；可显式指定刚由浏览器下载的游戏包。
const Pack := preload("res://core/utilities/narrative_pack.gd")
const SAMPLE := "res://tests/fixtures/yunling.orders.json"
var failures := 0
var path := ""
var tmp := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, desc: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", desc)


func _write(raw: Dictionary) -> String:
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	return tmp


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	path = args[0] if args.size() else SAMPLE
	var dir := QuestLibrary._folder()
	check(dir.begins_with("user://quest_tests/"), "必须在隔离目录中")
	if failures > 0:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	tmp = dir + "probe.tmp"
	var fresh := Pack.preview(path,[])
	check(not fresh.has("error"), str(fresh.get("error","网站真实工单应通过")))
	if failures == 0:
		check(fresh.counts == [3,0,0] and OperationsCatalog.task("post_night_mail").is_empty(), "预览无副作用")
		await _import_panel()
		_rules()
	print("NARRATIVE_PACK: all passed" if failures == 0 else "NARRATIVE_PACK: %d failures" % failures)
	quit(int(failures != 0))


func _import_panel() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	var hub := current_scene
	hub.get_node("%TasksTab").pressed.emit()
	hub.get_node("%QuestEditor").pressed.emit()
	var stack := root.get_node("UIManager")
	var editor: Variant = stack.call("get_top")
	editor._sheet.buttons.bundle.pressed.emit()
	var win: Variant = editor.get_node_or_null("NarrativeTransfer")
	check(win != null and win.visible, "打开互通弹层")
	if win == null:
		return
	win._picker.use_native_dialog = false
	win.hide()
	win.confirmed.emit()
	await process_frame
	check(win._picker.visible and win._picker.file_mode == FileDialog.FILE_MODE_OPEN_FILE, "文件选择器真实打开")
	win._picker.hide()
	win._picker.file_selected.emit(path)
	check(win.visible and win.dialog_text.contains("新增 3"), "显示导入变更摘要")
	win.hide()
	check(OperationsCatalog.task("post_night_mail").is_empty(), "取消不落盘")
	editor._sheet.buttons.bundle.pressed.emit()
	win.hide()
	win._selected(path)
	win.hide()
	win.confirmed.emit()
	await process_frame
	await process_frame
	check(stack.call("stack_size") == 0 and hub.get_node("%TasksPage").get("_selected") == "post_night_mail", "确认后定位新任务")
	QuestLibrary.reload()
	check(OperationsCatalog.task("post_night_mail").get("target") == 2, "文件重读保留阶段")
	var op: OperationsModel = hub.get("_operations")
	hub.get_node("%TasksPage").action_requested.emit("accept", "post_night_mail")
	check(op.status("post_night_mail") == "进行中", "接取来自网页的工单")
	var projection := QuestLayers.compose(hub.get("_room"), op)
	check(projection.jobs.has("post_night_mail") and projection.room.features().get(Vector2i(2,5))=="scavenger", "网站NPC进入当前底图")
	change_scene_to_file("res://scenes/start.tscn")
	await process_frame
	await process_frame


func _rules() -> void:
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var locked := ["post_night_mail"]
	var baseline := FileAccess.get_file_as_string(QuestLibrary._folder() + Pack.FILE)
	check(Pack.preview(path,locked).get("counts") == [0,0,3], "重复无变化导入仅跳过")
	for problem: String in ["cycle","missing","duplicate","wall","protected","wrong_type","locked","forged","bad_json"]:
		var data := original.duplicate(true)
		var first: Dictionary = data.tasks[0]
		match problem:
			"cycle", "missing":
				first.requires = "post_night_reply" if problem == "cycle" else "lost_id"
				first.requires_all = [first.requires]
			"duplicate": data.tasks.append(first)
			"wall": data.tasks[2].stages[0].ops[0].x = 0
			"protected": first.id = "signal"
			"wrong_type": first.stages[0].ops[0].x = "1"
			"locked": first.reward += 1
			"forged": first.requires_all = [3]
			"bad_json": data = {"narrative":{}}
		check(Pack.preview(_write(data),locked if problem == "locked" else []).has("error"), "拒绝：" + problem)
	check(FileAccess.get_file_as_string(QuestLibrary._folder() + Pack.FILE) == baseline, "所有拒绝保留原库")
	var merge := original.duplicate(true)
	merge.tasks[1].requires = ""
	merge.tasks[1].requires_all = []
	merge.tasks[2].requires_all = ["post_night_switch", "post_night_mail"]
	var plan := Pack.preview(_write(merge),locked)
	check(plan.get("counts") == [0,2,1], "差异预览")
	_write(original)
	check(not Pack.commit(tmp,locked,plan).is_empty(), "确认前文件发生改变应拒绝")
	check(Pack.commit(_write(merge),locked,plan).is_empty(), "整批替换未接取项目")
	var model := OperationsModel.new()
	model.claimed.append("post_night_switch")
	check(model.status("post_night_reply") == "未解锁", "汇合不可只交第一张")
	model.claimed.append("post_night_mail")
	check(model.status("post_night_reply") == "可接取", "全部前置交付后可接")
	var rooms: Array[RaidRoom] = [QuestLibrary.room(NightOrders.RELAY),QuestLibrary.room(NightOrders.EXCHANGE)]
	var catalog := Pack.map_catalog(rooms)
	check(catalog.rooms.size()==2 and catalog.rooms[0].main and catalog.rooms[1].sub and not catalog.rooms[1].main, "主图、副本目录角色正确")
