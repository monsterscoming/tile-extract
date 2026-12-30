extends SceneTree
## 工坊互通的只读素材包。输出到 builds 中，不覆盖网站用户的任何叙事项目。
const OUT := "res://builds/narrative/"


func _initialize() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT)) != OK:
		quit(1)
		return
	var maps: Array[RaidRoom] = []
	for key: String in QuestLibrary.ROOMS:
		var room := QuestLibrary.room(key)
		if room == null or not room.problem().is_empty():
			push_error("内置地图不可用：" + key)
			quit(1)
			return
		maps.append(room)
	if "--local-maps" in OS.get_cmdline_user_args():
		maps.append_array(RoomLibrary.load_local())
	var catalog := NarrativePack.map_catalog(maps)
	var missions := []
	var keys := {}
	for t: Dictionary in NightOrders.TASKS:
		var id := "M%02d" % (missions.size() + 1)
		keys[t.id] = id
		missions.append({"id":id, "chapter":"秋雨值班簿", "title":t.title, "type":t.kind,
			"goal":t.objective, "complete":"完成每个阶段并安全撤离，在委托板领款。", "intensity":[2, 6, 2][missions.size()],
			"after":[keys[t.requires]] if keys.has(t.requires) else [], "channels":["对白", "环境叙事"],
			"tile":{"key":"post_" + str(t.id), "brief":t.brief, "reward":t.reward, "department":t.department, "stages":t.stages}})
	var sample := {"format":"narrative-export-v1", "narrative":{"schema":2, "id":"yunling-demo", "game":"雾线撤离",
		"project":"云岭矿区", "title":"夜班邮路 · 工作票示范", "summary":"1993 年秋。旧井口旁，一张沾湿的电报底联串起三次交班。",
		"structureMode":"linear", "status":"draft", "missions":missions, "channels":["对白", "环境叙事"],
		"stages":{"experience":{"hook":"一袋空邮件，怎么让老邹守到半夜？"},"world":{"premise":"云岭煤矿的雨夜，站里只剩一部转盘电话。"}}}}
	for name: String in ["maps.json", "yunling.narrative.json"]:
		var f := FileAccess.open(OUT + name, FileAccess.WRITE)
		if f == null:
			quit(1)
			return
		f.store_string(JSON.stringify(catalog if name == "maps.json" else sample, "\t", true, true))
		f.close()
	print("NARRATIVE_EXPORT: ", catalog.rooms.size(), " rooms, ", missions.size(), " missions")
	quit(0)
