class_name LootFoundEvent
extends GxEvent
## 某个容器搜满了，搜出 count 件物品（已放进它自己的物品列表）。

var container_id: int
var tier: String
var count: int


static func create(p_container_id: int, p_tier: String, p_count: int) -> LootFoundEvent:
	var event := LootFoundEvent.new()
	event.container_id = p_container_id
	event.tier = p_tier
	event.count = p_count
	return event
