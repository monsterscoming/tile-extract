class_name CounterModel
extends GxModel
## 来访队列与待成交摆货；草稿不进入玩家存档，确认前真实库存始终完整。

const OWNED := ["stash", "backpack", "vault", "shelf"]
const SOURCES := ["stash", "backpack", "vault", "shelf", "counter"]
const TRAY_SIZE := Vector2i(14, 2)

var batch := -1
var served := 0
var revision := GxBindableProperty.new(0)
var active := false
var committing := false
var token := ""
var customer_uid := -1
var drafts: Dictionary = {}
var originals: Dictionary = {}


func current(extractions: int) -> Dictionary:
	return CustomerCatalog.visitor(extractions, served if batch == extractions else 0)


func advance(extractions: int) -> void:
	if batch != extractions:
		batch = extractions
		served = 0
	served += 1
	notify_changed()


func begin(snapshot: Dictionary, visitor_token: String, goods: Dictionary = {}) -> void:
	originals = snapshot.duplicate(true)
	drafts.clear()
	for source: String in OWNED:
		var data: Dictionary = snapshot[source]
		var grid := GridModel.new()
		grid.width = int(data.width)
		grid.height = int(data.height)
		grid._items.assign(data.items)
		drafts[source] = grid
	var tray := GridModel.new()
	tray.width = TRAY_SIZE.x
	tray.height = TRAY_SIZE.y
	customer_uid = -1
	if not goods.is_empty():
		tray.add_item(goods)
		customer_uid = int(goods.uid)
	drafts["counter"] = tray
	token = visitor_token
	active = true
	notify_changed()


func cancel() -> void:
	active = false
	token = ""
	customer_uid = -1
	drafts.clear()
	originals.clear()
	notify_changed()


func grid(source: String) -> GridModel:
	return drafts.get(source) as GridModel


func has_pending() -> bool:
	if not active:
		return false
	for item: Dictionary in grid("counter").get_items():
		if int(item.uid) != customer_uid:
			return true
	return customer_uid > 0 and grid("counter").item_by_uid(customer_uid).is_empty()


func notify_changed() -> void:
	revision.set_value(int(revision.get_value()) + 1)
