class_name ReturnToMainCommand
extends GxCommand
## 意图：从战斗返回仓库界面（只发一个"请求返回"的事实，切场景归 GameFlow）。

func _on_execute() -> void:
	send_event(ReturnToMainEvent.new())
