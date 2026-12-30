class_name CounterTradeCommand
extends GxCommand
## 柜台草稿同步 / 搬货 / 取消；真实交易仍经 ServeCustomerCommand 确认。

var applied := false
var _action: String
var _src: String
var _dst: String
var _uid: int
var _at: Vector2i
var _rotated: bool


func _init(action: String, src := "", dst := "", uid := -1,
		at := Vector2i(-1, -1), rotated := false) -> void:
	_action = action
	_src = src
	_dst = dst
	_uid = uid
	_at = at
	_rotated = rotated


func _on_execute() -> void:
	var system := get_system(CounterSystem) as CounterSystem
	match _action:
		"sync":
			system.sync()
			applied = system.is_current()
		"cancel":
			(get_model(CounterModel) as CounterModel).cancel()
			applied = true
		"move":
			applied = system.move(_src, _dst, _uid, _at, _rotated)
