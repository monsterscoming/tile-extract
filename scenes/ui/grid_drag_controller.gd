class_name GridDragController
extends RefCounted
## 通用网格拖拽控制器：main.gd（背包 / 仓库 / 容器）与 battle.gd（死亡宝箱 / 背包）共用。
## 自己驱动拖拽（不用引擎内置拖放预览）：残影每帧对齐鼠标（跟手）、按 R 旋转、松开左键按落点分发。
## 本类只负责「拖到哪个可见视图、落点格子是多少、调 apply_drop 回调」；
## 能不能放由各 GridGridView 注入的 can_drop_same / can_drop_cross 判定，放下后干什么由场景回调决定。

## apply_drop(view, source_view, payload, origin) -> bool（返回是否处理成功）
var _apply_drop: Callable = Callable()
var _root: Control = null
var _views: Array[GridGridView] = []
var _ghost: ItemGhost = null
var _payload: DragPayload = null
var _source_view: GridGridView = null
var _press_local: Vector2 = Vector2.ZERO
var _pointer := Vector2.ZERO
var _moved: bool = false
## 大厅可选择点击拿起/放下；局内默认沿用原有拖拽和双击规则。
var click_to_pick := false
var _click_held := false


## root：残影挂载的根 Control（坐标换算以它为准）；views：参与拖拽的 GridGridView 列表；apply_drop：落点分发回调。
func setup(root: Control, views: Array[GridGridView], apply_drop: Callable) -> void:
	_root = root
	_views = views
	_apply_drop = apply_drop
	_ghost = ItemGhost.new()
	_ghost.visible = false
	_ghost.z_index = 100
	_root.add_child(_ghost)


func is_dragging() -> bool:
	return _payload != null


func current_payload() -> DragPayload:
	return _payload


func source_view() -> GridGridView:
	return _source_view


## 视图的 item_pressed 信号直接接这里（连接时用 bind(view) 把来源视图带上）。
func on_item_pressed(payload: DragPayload, mouse_global: Vector2, view: GridGridView) -> void:
	if _root == null or _payload != null:
		return
	_click_held = false
	_payload = payload
	_source_view = view
	_pointer = mouse_global
	_press_local = _global_to_local(_root, mouse_global)
	_moved = false
	view.set_dragging_uid(payload.uid)
	_ghost.art = view.art
	_ghost.setup(payload, _root.get_theme_default_font())
	_ghost.visible = true
	_ghost.position = _press_local
	_ghost.queue_redraw()


## 每帧由场景的 _process 调用：残影对齐鼠标 + 记录是否真的拖动了。
func process() -> void:
	if _payload == null or _root == null:
		return
	var mouse_local := _global_to_local(_root, _pointer)
	_ghost.position = mouse_local
	for view: GridGridView in _views:
		if is_instance_valid(view) and view.is_visible_in_tree():
			view.show_drop(_payload, _global_to_local(view, _pointer))
	if not _moved and mouse_local.distance_to(_press_local) > 5.0:
		_moved = true


## 拖拽中的输入都由这里消费（返回 true 表示调用方不用再处理这个事件）。
## 场景应在自己的 _input 里优先调用：拖拽中 Esc 取消、松开左键落点分发、R 旋转、鼠标移动当帧跟手。
func handle_input(event: InputEvent) -> bool:
	if _payload == null or _root == null:
		return false
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE:
				cancel()
				return true
			if key.keycode == KEY_R:
				_moved = true
				_payload.rotate_cw()
				_ghost.queue_redraw()
				return true
		return false
	if event is InputEventMouseMotion:
		_pointer = event.position
		_ghost.position = _global_to_local(_root, _pointer)
		return true
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_pointer = mb.position
			if _click_held:
				if mb.pressed:
					if mb.double_click and _global_to_local(_root, _pointer).distance_to(_press_local) <= 5.0:
						var selected := _payload
						var view := _source_view
						_end_drag()
						view.item_double_clicked.emit(selected, mb.position)
					else:
						_finish_drag(true)
				return true
			if not mb.pressed:
				_finish_drag()
				return true
	return false


## 取消拖拽（Esc / 重置 / 关闭界面时用），不发任何 Command。
func cancel() -> void:
	_end_drag()


func _finish_drag(place_click := false) -> void:
	var payload: DragPayload = _payload
	var source_view: GridGridView = _source_view
	var mouse_local := _global_to_local(_root, _pointer)
	if not place_click and not _moved and mouse_local.distance_to(_press_local) <= 5.0:
		if click_to_pick:
			_click_held = true
		else:
			_end_drag()
		return
	var mouse_global: Vector2 = _local_to_global(_root, mouse_local)
	for view: GridGridView in _views:
		if not is_instance_valid(view) or not view.is_visible_in_tree():
			continue
		if not _contains_visible_point(view, mouse_global):
			continue
		var local: Vector2 = _global_to_local(view, mouse_global)
		if not view.can_drop_at(payload, local):
			continue
		var origin: Vector2i = view.drop_origin_at(payload, local)
		if _apply_drop.is_valid() and bool(_apply_drop.call(view, source_view, payload, origin)):
			_end_drag()
			return
	# 点击到非法位置继续拿着；按住拖动失败则回原处，两种情况都不写库存。
	if not place_click:
		_end_drag()


## 扩容仓库放在 ScrollContainer 中，裁切区域外的隐藏行不能成为落点。
func _contains_visible_point(view: Control, point: Vector2) -> bool:
	if not view.is_visible_in_tree() or not view.get_global_rect().has_point(point):
		return false
	var ancestor := view.get_parent()
	while ancestor != null:
		if ancestor is Control:
			var control := ancestor as Control
			if control.clip_contents and not control.get_global_rect().has_point(point):
				return false
		ancestor = ancestor.get_parent()
	return true


func _end_drag() -> void:
	_click_held = false
	_payload = null
	_source_view = null
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.visible = false
	for view: GridGridView in _views:
		if is_instance_valid(view):
			view.show_drop(null)
			view.set_dragging_uid(-1)


func _global_to_local(ctrl: Control, global_pos: Vector2) -> Vector2:
	return ctrl.get_global_transform().affine_inverse() * global_pos


func _local_to_global(ctrl: Control, local_pos: Vector2) -> Vector2:
	return ctrl.get_global_transform() * local_pos
