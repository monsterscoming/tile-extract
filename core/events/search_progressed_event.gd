class_name SearchProgressedEvent
extends GxEvent
## 搜索进度推进了（done/total）；completed 为 true 表示这一回合搜满。

var tier: String
var done: int
var total: int
var completed: bool


static func create(p_tier: String, p_done: int, p_total: int, p_completed: bool) -> SearchProgressedEvent:
	var event := SearchProgressedEvent.new()
	event.tier = p_tier
	event.done = p_done
	event.total = p_total
	event.completed = p_completed
	return event
