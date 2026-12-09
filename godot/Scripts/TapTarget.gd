extends Node
## 为卡片等自绘控件提供统一点按；在可滚动区域，手指滑过卡片绝不确认。

const SLOP := 10.0
var _target: Control
var _action: Callable
var _finger := -1
var _origin := Vector2.ZERO
var _passive_decoration := true

func attach(target: Control, action: Callable, passive_decoration: bool) -> void:
	_passive_decoration = passive_decoration
	_target = target
	_action = action
	target.gui_input.connect(_gui_pointer)
	target.add_child(self, false, Node.INTERNAL_MODE_BACK)

func _ready() -> void:
	# 图标和文字不能截断从卡片到 ScrollContainer 的事件传递。
	if _passive_decoration:
		_disable_decoration(_target)
	if App.inside_scroll(_target):
		_target.mouse_filter = Control.MOUSE_FILTER_PASS
	_target.visibility_changed.connect(_cancel)
	set_process_input(false)

func _disable_decoration(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_decoration(child)

func _gui_pointer(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not event.canceled and App.touch_count() < 2:
		_finger = event.index
		_origin = _target.get_global_transform_with_canvas() * event.position
		set_process_input(true)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_target.accept_event()
		_action.call()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _finger and event.position.distance_squared_to(_origin) > SLOP * SLOP:
		_cancel()
	elif event is InputEventScreenTouch:
		if event.index == _finger and not event.pressed:
			var local: Vector2 = _target.get_global_transform_with_canvas().affine_inverse() * event.position
			var click: bool = not event.canceled and event.position.distance_squared_to(_origin) <= SLOP * SLOP and Rect2(Vector2.ZERO, _target.size).has_point(local)
			_cancel()
			if click:
				# 先让 Viewport 释放 touch focus，再允许回调重建当前列表。
				_commit.call_deferred()
		elif event.pressed and event.index != _finger:
			_cancel()

func _commit() -> void:
	if _target.is_inside_tree() and _target.is_visible_in_tree() and _action.is_valid():
		_action.call()

func _cancel() -> void:
	_finger = -1
	set_process_input(false)

func _notification(what: int) -> void:
	if what in [Control.NOTIFICATION_SCROLL_BEGIN, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_cancel()
