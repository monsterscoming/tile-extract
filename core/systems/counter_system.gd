class_name CounterSystem
extends GxSystem
## 柜台摆货规则：复用网格放置；草稿与原库存隔离，确认时整笔落账。


func owned_grid(source: String) -> GridModel:
	match source:
		"stash":
			return get_model(StashModel) as GridModel
		"backpack":
			return get_model(BackpackModel) as GridModel
		"vault":
			return get_model(VaultModel) as GridModel
		"shelf":
			return get_model(ShelfModel) as GridModel
	return null


func blocked() -> bool:
	var battle := get_model(BattleModel) as BattleModel
	var phone := get_model(PhoneModel) as PhoneModel
	return (battle.in_raid() and battle.report.is_empty()) or phone.state in [
		PhoneModel.STATE_ACTIVE, PhoneModel.STATE_DIRECTORY]


func snapshot() -> Dictionary:
	var out := {}
	for source: String in CounterModel.OWNED:
		var grid := owned_grid(source)
		out[source] = {"width": grid.width, "height": grid.height, "items": grid.get_items()}
	return out


func is_current() -> bool:
	var counter := get_model(CounterModel) as CounterModel
	var ops := get_model(OperationsModel) as OperationsModel
	return counter.active and counter.originals == snapshot() \
		and counter.token == String(counter.current(ops.extractions).get("token", ""))


func sync() -> void:
	var counter := get_model(CounterModel) as CounterModel
	if counter.committing or blocked() or is_current():
		return
	var ops := get_model(OperationsModel) as OperationsModel
	var offer := counter.current(ops.extractions)
	var goods := {}
	if offer.get("kind", "buy") == "sell":
		var loot := get_model(LootModel) as LootModel
		goods = {"uid": loot.new_uid(), "def_id": offer.item, "x": 0, "y": 0, "rotated": false}
	counter.begin(snapshot(), String(offer.get("token", "")), goods)


func plan(src: String, dst: String, uid: int, at: Vector2i, rotated: bool) -> Dictionary:
	if blocked() or not is_current() or src not in CounterModel.SOURCES \
			or dst not in CounterModel.SOURCES:
		return {}
	var counter := get_model(CounterModel) as CounterModel
	var from := counter.grid(src)
	var to := counter.grid(dst)
	var item := from.item_by_uid(uid)
	if item.is_empty():
		return {}
	var inventory := get_system(InventorySystem) as InventorySystem
	if from == to:
		return inventory.plan_drop(from, uid, String(item.def_id), at.x, at.y, rotated)
	return inventory.plan_drop_between(from, to, uid, String(item.def_id), at.x, at.y, rotated)


func move(src: String, dst: String, uid: int, at: Vector2i, rotated: bool) -> bool:
	var counter := get_model(CounterModel) as CounterModel
	var inventory := get_system(InventorySystem) as InventorySystem
	if not counter.active or src not in CounterModel.SOURCES or dst not in CounterModel.SOURCES:
		return false
	var from := counter.grid(src)
	var to := counter.grid(dst)
	var item := from.item_by_uid(uid)
	if item.is_empty():
		return false
	if at.x < 0:
		at = inventory.find_free_spot(to, String(item.def_id), uid if src == dst else -1, rotated)
		if at.x < 0:
			rotated = not rotated
			at = inventory.find_free_spot(to, String(item.def_id), uid if src == dst else -1, rotated)
	var drop := plan(src, dst, uid, at, rotated)
	if drop.is_empty():
		return false
	if from == to:
		from.set_position(uid, at.x, at.y, rotated)
		for placement: Dictionary in drop.get("placements", []):
			from.set_position(placement.uid, placement.x, placement.y, placement.rotated)
	else:
		inventory.apply_drop_between(from, to, uid, String(item.def_id), rotated, drop)
	# 纯粹整理己方容器立即保存；涉及交易台的摆货只留在隔离草稿里。
	if not counter.has_pending():
		_commit_owned()
	counter.notify_changed()
	return true


func issue() -> String:
	var counter := get_model(CounterModel) as CounterModel
	var ops := get_model(OperationsModel) as OperationsModel
	var offer := counter.current(ops.extractions)
	if blocked():
		return "眼下不便交易。"
	if not is_current() or offer.is_empty():
		return "这笔买卖已变动。"
	if offer.get("kind", "buy") == "sell":
		if ops.credits < int(offer.price):
			return "柜上余款不足。"
		if not counter.grid("counter").item_by_uid(counter.customer_uid).is_empty():
			return "还没定下收货位置。"
		if counter.grid("counter").item_count() > 0:
			return "台面上还有你的货。"
		return ""
	var goods := counter.grid("counter").get_items()
	if goods.size() != 1 or String(goods[0].def_id) != String(offer.item):
		return "台面货物与客人要的不符。"
	return ""


func settle(visitor_token: String, trade: bool) -> Dictionary:
	var counter := get_model(CounterModel) as CounterModel
	var ops := get_model(OperationsModel) as OperationsModel
	var offer := counter.current(ops.extractions)
	if blocked() or offer.is_empty() or String(offer.token) != visitor_token:
		return {"ok": false, "reason": "这位客人的买卖已经处理过了。"}
	if trade:
		var problem := issue()
		if not problem.is_empty():
			return {"ok": false, "reason": problem}
	# 先撤销会话和推进票号，防止同步通知里重复确认。
	counter.committing = true
	if trade:
		_commit_owned()
		ops.credits += -int(offer.price) if offer.get("kind", "buy") == "sell" else int(offer.price)
	counter.cancel()
	counter.advance(ops.extractions)
	if trade:
		ops.notify_changed()
	counter.committing = false
	counter.notify_changed()
	return {"ok": true, "reason": "买卖已结清。" if trade else "客人先去别处看看。"}


func _commit_owned() -> void:
	var counter := get_model(CounterModel) as CounterModel
	var was_committing := counter.committing
	counter.committing = true
	# 己方真实容器先一起替换，再发通知，存档或刷新永远看不到半笔转移。
	for source: String in CounterModel.OWNED:
		owned_grid(source)._items.assign(counter.grid(source).get_items())
	counter.originals = snapshot()
	for source: String in CounterModel.OWNED:
		var grid := owned_grid(source)
		grid.revision.set_value(int(grid.revision.get_value()) + 1)
	counter.committing = was_committing
