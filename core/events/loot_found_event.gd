class_name LootFoundEvent
extends GxEvent
## 一个容器搜满了，搜出了 count 件物品（已放进待拾取列表）。

var tier: String
var count: int


static func create(p_tier: String, p_count: int) -> LootFoundEvent:
	var event := LootFoundEvent.new()
	event.tier = p_tier
	event.count = p_count
	return event
