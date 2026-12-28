class_name SearchProgressedEvent
extends GxEvent
## 某个容器的搜索进度推进了（done/total）；completed 为 true 表示这一回合搜满。

var container_id: int
var tier: String
var done: int
var total: int
var completed: bool


static func create(p_container_id: int, p_tier: String, p_done: int, p_total: int, p_completed: bool) -> SearchProgressedEvent:
	var event := SearchProgressedEvent.new()
	event.container_id = p_container_id
	event.tier = p_tier
	event.done = p_done
	event.total = p_total
	event.completed = p_completed
	return event
