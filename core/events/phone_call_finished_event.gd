class_name PhoneCallFinishedEvent
extends GxEvent
## 一通电话正常办结（走完选项 action=end；主动挂断 / 未接不计入办结）。

var call_id: String = ""
var contact_id: String = ""
var outcome: String = "success"
var summary: String = ""


static func create(p_call_id: String, p_contact_id: String, p_outcome: String, p_summary: String = "") -> PhoneCallFinishedEvent:
	var event := PhoneCallFinishedEvent.new()
	event.call_id = p_call_id
	event.contact_id = p_contact_id
	event.outcome = p_outcome
	event.summary = p_summary
	return event
