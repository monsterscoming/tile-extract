class_name EnterBattleCommand
extends GxCommand
## 意图：进入战斗演示（只发一个"请求进入战斗"的事实，切场景归 GameFlow）。

func _on_execute() -> void:
	send_event(BattleRequestedEvent.new())
