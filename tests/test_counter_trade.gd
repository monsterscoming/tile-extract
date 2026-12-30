extends SceneTree
## 柜台交易隔离、跨容器摆放、确认前存档及原子结算回归。

const ProfileCommand := preload("res://core/commands/profile_command.gd")

class ProbeCapture extends ProfileCommand:
	var data: Dictionary = {}
	var valid := false

	func _init() -> void:
		super(Action.SAVE)

	func _on_execute() -> void:
		data = _capture()
		valid = _valid(data)

var _failures := 0
var _a: GameArchitecture
var _counter: CounterModel
var _system: CounterSystem
var _ops: OperationsModel
var _uid := -1


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL: " + message)


func _fresh(seller := false) -> void:
	if _a != null:
		_a.deinitialize()
	_a = GameArchitecture.new()
	_a.initialize()
	_a.send_command(RigCommand.new())
	_counter = _a.get_model(CounterModel) as CounterModel
	_system = _a.get_system(CounterSystem) as CounterSystem
	_ops = _a.get_model(OperationsModel) as OperationsModel
	GxWriteGuard.begin()
	for source: String in CounterModel.OWNED:
		_system.owned_grid(source).clear()
	_ops.extractions = 2 if seller else 0
	var loot := _a.get_model(LootModel) as LootModel
	_uid = loot.new_uid()
	_system.owned_grid("stash").add_item({"uid": _uid, "def_id": "cloth", "x": 0, "y": 0})
	GxWriteGuard.end()
	_a.send_command(CounterTradeCommand.new("sync"))


func _move(src: String, dst: String, uid: int, at := Vector2i.ZERO, rotated := false) -> bool:
	var command := CounterTradeCommand.new("move", src, dst, uid, at, rotated)
	_a.send_command(command)
	return command.applied


func _confirm(token: String, trade := true) -> ServeCustomerCommand:
	var command := ServeCustomerCommand.new(token, trade)
	_a.send_command(command)
	return command


func _uid_count() -> int:
	var count := 0
	for source: String in CounterModel.SOURCES:
		for item: Dictionary in _counter.grid(source).get_items():
			if int(item.uid) == _uid:
				count += 1
	return count


func _containers() -> void:
	for src: String in CounterModel.SOURCES:
		for dst: String in CounterModel.SOURCES:
			_fresh()
			if src != "stash":
				_check(_move("stash", src, _uid), "prepare source " + src)
			var to := Vector2i(0, 1) if src == dst else Vector2i.ZERO
			_check(_move(src, dst, _uid, to), "all containers connect: " + src + " -> " + dst)
			var moved := _counter.grid(dst).item_by_uid(_uid)
			_check(not moved.is_empty() and int(moved.y) == to.y,
				"requested slot is real, not repacked preview")
			_check(_uid_count() == 1, "cross-container move preserves exactly one copy")
	_fresh()
	var before := _system.snapshot()
	_check(not _move("stash", "counter", _uid, Vector2i(14, 0)), "out of bounds rejected")
	_check(not _move("stash", "vault", 999999), "unknown uid rejected")
	_check(not _move("weapon", "counter", _uid), "equipped items not sold through forged sources")
	_check(_system.snapshot() == before and _uid_count() == 1, "failed moves are no-ops")
	GxWriteGuard.begin()
	var loot := _a.get_model(LootModel) as LootModel
	var bolt := loot.new_uid()
	_system.owned_grid("backpack").add_item({"uid": bolt, "def_id": "bolt", "x": 0, "y": 0})
	GxWriteGuard.end()
	_a.send_command(CounterTradeCommand.new("sync"))
	_check(_move("backpack", "counter", bolt, Vector2i(3, 0), true), "rotated tall item fits tray")
	_check(bool(_counter.grid("counter").item_by_uid(bolt).rotated), "rotation saved in draft")


func _sale_and_cancel() -> void:
	_fresh()
	var offer := _counter.current(_ops.extractions)
	var credits := _ops.credits
	var before := _system.snapshot()
	_check(not _confirm(offer.token).applied, "inventory alone cannot auto-sell without staging")
	_check(_move("stash", "counter", _uid), "stage requested goods")
	_check(_system.snapshot() == before and _ops.credits == credits,
		"staging cannot mutate owned inventory or balance")
	var capture := ProbeCapture.new()
	_a.send_command(capture)
	_check(capture.valid and capture.data.stash.size() == 1,
		"saving or quitting during staging retains the real original item")
	_check(_move("counter", "vault", _uid), "return goods to another owned container")
	_check(_system.owned_grid("vault").item_count() == 1
		and _system.owned_grid("stash").item_count() == 0,
		"pure owner rearrangement commits without requiring a trade")
	_check(_move("vault", "counter", _uid), "restage from vault")
	_a.send_command(CounterTradeCommand.new("cancel"))
	_check(_system.owned_grid("vault").item_count() == 1 and _ops.credits == credits,
		"cancel restores ownership without needing free space or rewriting save")
	_a.send_command(CounterTradeCommand.new("sync"))
	_check(_move("vault", "counter", _uid), "stage from any owned container")
	_check(_confirm(offer.token).applied, "confirm staged sale")
	_check(_system.owned_grid("vault").item_count() == 0
		and _ops.credits == credits + int(offer.price), "one item out, exact credit in")
	_check(not _confirm(offer.token).applied, "old ticket rejected")
	_check(_ops.credits == credits + int(offer.price), "no double payout")


func _purchase() -> void:
	_fresh(true)
	var offer := _counter.current(_ops.extractions)
	var credits := _ops.credits
	var customer_uid := _counter.customer_uid
	_check(offer.kind == "sell" and customer_uid > 0, "seller places real offer on tray")
	_check(not _counter.grid("counter").item_by_uid(customer_uid).is_empty(), "customer goods visible")
	_check(_move("counter", "backpack", customer_uid), "customer goods can be staged into bag")
	_check(_move("backpack", "vault", customer_uid), "unpaid goods can be arranged across containers")
	_check(_system.owned_grid("vault").item_count() == 0 and _ops.credits == credits,
		"unpaid staged goods are not yet owned")
	var capture := ProbeCapture.new()
	_a.send_command(capture)
	_check(capture.valid and capture.data.vault.is_empty(), "unpaid goods never enter save data")
	GxWriteGuard.begin()
	_ops.credits = 0
	GxWriteGuard.end()
	_check(not _confirm(offer.token).applied, "insufficient credit cannot acquire item")
	_check(_system.owned_grid("vault").item_count() == 0 and _counter.has_pending(),
		"failed purchase leaves draft available and ownership unchanged")
	GxWriteGuard.begin()
	_ops.credits = credits
	GxWriteGuard.end()
	_check(_confirm(offer.token).applied, "confirm purchase")
	_check(_ops.credits == credits - int(offer.price)
		and not _system.owned_grid("vault").item_by_uid(customer_uid).is_empty(),
		"purchase debits once and preserves chosen destination")
	_check(not _confirm(offer.token).applied, "duplicate purchase rejected")
	capture = ProbeCapture.new()
	_a.send_command(capture)
	_check(capture.valid and capture.data.vault.size() == 1, "confirmed purchase is save-compatible")
	_fresh(true)
	offer = _counter.current(_ops.extractions)
	customer_uid = _counter.customer_uid
	_check(_move("counter", "stash", customer_uid, Vector2i(2, 0)), "stage then decline")
	_check(_confirm(offer.token, false).applied, "seller can leave without sale")
	_check(_system.owned_grid("stash").item_count() == 1 and _ops.credits == credits,
		"decline returns customer goods and preserves player goods")


func _stale_and_swap() -> void:
	_fresh()
	var offer := _counter.current(_ops.extractions)
	var credits := _ops.credits
	_check(_move("stash", "counter", _uid), "prepare stale sale")
	GxWriteGuard.begin()
	_system.owned_grid("stash").remove_by_uid(_uid)
	GxWriteGuard.end()
	_check(not _confirm(offer.token).applied and _ops.credits == credits,
		"external inventory change cannot resurrect or sell stale goods")
	_a.send_command(CounterTradeCommand.new("sync"))
	_check(_counter.grid("counter").item_count() == 0, "resync drops stale visual reservations")
	_fresh()
	GxWriteGuard.begin()
	var other_uid := (_a.get_model(LootModel) as LootModel).new_uid()
	_system.owned_grid("backpack").add_item({"uid": other_uid, "def_id": "tape", "x": 0, "y": 0})
	GxWriteGuard.end()
	_a.send_command(CounterTradeCommand.new("sync"))
	_check(_move("stash", "backpack", _uid), "occupied destination swaps using existing inventory rules")
	_check(not _system.owned_grid("stash").item_by_uid(other_uid).is_empty()
		and not _system.owned_grid("backpack").item_by_uid(_uid).is_empty(), "swap commits both sides")
	_a.send_command(OpenPhoneDirectoryCommand.new("hub"))
	_check(not _move("backpack", "counter", _uid), "phone modal blocks staged movement")
	_a.send_command(ClosePhoneCommand.new())


func _run() -> void:
	_containers()
	_sale_and_cancel()
	_purchase()
	_stale_and_swap()
	_a.deinitialize()
	_check(GxWriteGuard.violation_count() == 0, "all writes go through commands")
	print("COUNTER_TRADE_TEST: all passed" if _failures == 0 else "COUNTER_TRADE_TEST: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
