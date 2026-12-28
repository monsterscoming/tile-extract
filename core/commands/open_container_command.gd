class_name OpenContainerCommand
extends GxCommand
## 意图：打开某个容器的物品列表（把它设为"当前容器"）。
## 未搜过：开始搜索（进度从 0 起，之后由计时器自动推进回合）。
## 已搜完：只打开它的列表，**不消耗回合、不重新搜索**。

var _container_id: int


func _init(container_id: int) -> void:
	_container_id = container_id


func _on_execute() -> void:
	var loot_model := get_model(LootModel) as LootModel
	if loot_model == null:
		return
	var container: Dictionary = loot_model.get_container(_container_id)
	if container.is_empty():
		return
	loot_model.set_active_container(_container_id)
	if bool(container.get("searched", false)):
		return
	if int(container.get("done", 0)) == 0:
		send_event(SearchProgressedEvent.create(
			_container_id,
			String(container.get("tier", "")),
			0,
			int(container.get("total", 0)),
			false,
		))
