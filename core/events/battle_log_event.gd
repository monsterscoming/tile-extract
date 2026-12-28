class_name BattleLogEvent
extends GxEvent
## 战斗里发生了一件值得写进日志的事（命中 / 闪避 / 弹反 / 击杀 / 消除…）。

var text: String
var kind: String


static func create(p_text: String, p_kind: String = "info") -> BattleLogEvent:
	var event := BattleLogEvent.new()
	event.text = p_text
	event.kind = p_kind
	return event
