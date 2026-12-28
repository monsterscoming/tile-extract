class_name ReturnToStartCommand
extends GxCommand
## 意图：从仓库或战斗返回标题画面（只发一个"请求返回标题"的事实，切场景归 GameFlow）。

func _on_execute() -> void:
	send_event(ReturnToStartEvent.new())
