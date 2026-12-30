class_name ServeCustomerCommand
extends GxCommand
## 确认柜台买卖：按当前票号与摆货草稿校验，整笔提交库存和信用。

var applied := false
var reason := ""
var _token: String
var _sell: bool


func _init(token: String, sell: bool = true) -> void:
	_token = token
	_sell = sell


func _on_execute() -> void:
	var result := (get_system(CounterSystem) as CounterSystem).settle(_token, _sell)
	applied = bool(result.ok)
	reason = String(result.reason)
