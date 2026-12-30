extends SceneTree
## 在隔离的 --script 运行中抓取真实画面，不读写玩家档案。
const DEST := "res://builds/pawnshop/"

class ProbeCounterGoods extends GxCommand:
	var uid := -1

	func _on_execute() -> void:
		var ops := get_model(OperationsModel) as OperationsModel
		var counter := get_model(CounterModel) as CounterModel
		var offer := counter.current(ops.extractions)
		uid = (get_model(LootModel) as LootModel).new_uid()
		var inventory := get_system(InventorySystem) as InventorySystem
		inventory.auto_place(get_model(ShelfModel) as GridModel,
			{"uid": uid, "def_id": offer.item})


func _initialize() -> void:
	_run.call_deferred()


func _frames(count := 8) -> void:
	for i: int in range(count):
		await process_frame


func _shot(id: String) -> void:
	await _frames()
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(DEST + id + ".png")
	if result != OK:
		push_error("Capture failed: " + id)
	print("CAPTURE " + id)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/start.tscn")
	await _frames(20)
	await _shot("01_title")
	current_scene.get_node("%StartButton").pressed.emit()
	await _frames(20)
	var home := current_scene
	home.set("_hub_phone_fired", true)
	var shop := home.get_node("%HubPage") as PawnshopView
	root.gui_release_focus()
	await create_timer(0.4).timeout
	await _shot("02_counter")
	shop.hotspots.customer.pressed.emit()
	await create_timer(0.3).timeout
	shop.customer_dialogue.handle_key(KEY_SPACE)
	await _shot("03_customer")
	shop.close_customer()
	shop.hotspots.map.pressed.emit()
	await _shot("04_map")
	home.get_node("%CloseDeployment").pressed.emit()
	shop.hotspots.stash.pressed.emit()
	await create_timer(0.3).timeout
	await _shot("05_cabinet")
	home.get_node("%CloseCabinet").pressed.emit()
	await create_timer(0.25).timeout
	shop.hotspots.map.pressed.emit()
	home.get_node("%OpenStash").pressed.emit()
	await _shot("05_warehouse")
	home.get_node("%HomeTab").pressed.emit()
	shop.hotspots.ledger.pressed.emit()
	await _shot("06_tasks")
	home.get_node("%HomeTab").pressed.emit()
	shop.hotspots.workshop.pressed.emit()
	await _shot("07_upgrades")
	home.get_node("%HomeTab").pressed.emit()
	root.size = Vector2i(960, 540)
	await _shot("08_small")
	root.size = Vector2i(1680, 720)
	await _shot("09_wide")
	root.size = Vector2i(1280, 720)
	for i: int in range(1, CustomerCatalog.VISITORS.size()):
		# 只切换视图样例，不结算、不改变模型或玩家档案。
		shop.set_customer(CustomerCatalog.visitor(0, i))
		shop.open_customer()
		await create_timer(0.4).timeout
		shop.customer_dialogue.handle_key(KEY_SPACE)
		await _shot("10_visitor_%d" % i)
		shop.close_customer()
		await create_timer(0.2).timeout
	# 对应本轮标注图尺寸；隔离进程内演示真实摆货，不接触玩家存档。
	root.size = Vector2i(1568, 882)
	var counter: CounterModel = home.get("_counter")
	var ops: OperationsModel = home.get("_operations")
	home.call("send_command", ServeCustomerCommand.new(counter.current(ops.extractions).token, false))
	var goods := ProbeCounterGoods.new()
	home.call("send_command", goods)
	home.call("send_command", CounterTradeCommand.new("move", "shelf", "counter", goods.uid,
		Vector2i(6, 0)))
	root.gui_release_focus()
	await create_timer(0.4).timeout
	await _shot("11_counter_trade_1568x882")
	shop.open_customer()
	await create_timer(0.3).timeout
	shop.customer_dialogue.handle_key(KEY_SPACE)
	await _shot("12_counter_confirmation_1568x882")
	shop.close_customer()
	home.call("send_command", ServeCustomerCommand.new(counter.current(ops.extractions).token, false))
	await create_timer(0.4).timeout
	await _shot("13_customer_selling_1568x882")
	counter = null
	ops = null
	goods = null
	current_scene = null
	home.queue_free()
	shop = null
	home = null
	await _frames(12)
	await root.get_node("GameFlow").shutdown()
