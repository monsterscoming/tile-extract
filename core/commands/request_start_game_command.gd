class_name RequestStartGameCommand
extends GxCommand
## 意图：从标题画面开始游戏（只发一个"请求开始"的事实，切场景归 GameFlow）。

func _on_execute() -> void:
	send_event(StartGameRequestedEvent.new())
