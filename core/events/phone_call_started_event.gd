class_name PhoneCallStartedEvent
extends GxEvent
## 一通电话已接通（state 进入 active）。全程 0 回合。

var call_id: String = ""
var contact_id: String = ""
var origin: String = "hub"


static func create(p_call_id: String, p_contact_id: String, p_origin: String) -> PhoneCallStartedEvent:
	var event := PhoneCallStartedEvent.new()
	event.call_id = p_call_id
	event.contact_id = p_contact_id
	event.origin = p_origin
	return event
