extends Button
## 从公共按钮工厂统一扩大触控热区，不改变桌面尺寸。

var in_map := false
var _design_minimum := Vector2.ZERO
var _finger := -1
var _origin := Vector2.ZERO
const TOUCH_SLOP_SQ := 100.0

func _ready() -> void:
	if App.inside_scroll(self):
		mouse_filter = MOUSE_FILTER_PASS
	if not App.touch_ui():
		return
	_design_minimum = custom_minimum_size
	gui_input.connect(_observe_touch)
	visibility_changed.connect(_clear_touch)
	set_process_input(false)
	Settings.changed.connect(_setting_changed)
	_update_touch_size()

func _setting_changed(key: String) -> void:
	if key == "touch_layout":
		_update_touch_size()

func _update_touch_size() -> void:
	var large: bool = Settings.value("touch_layout") == "large"
	var minimum := Vector2(76, 64) if large else Vector2(58, 50)
	if in_map:
		# 房间的逻辑尺寸不变，内嵌任务按钮不能挤出房间。
		minimum = Vector2(60, 46) if large else Vector2(52, 40)
	custom_minimum_size = _design_minimum.max(minimum)

func _observe_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		if App.touch_count() > 1:
			_cancel_press()
			return
		_finger = event.index
		_origin = get_global_transform_with_canvas() * event.position
		set_process_input(true)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _finger:
		if event.position.distance_squared_to(_origin) > TOUCH_SLOP_SQ:
			_cancel_press()
	elif event is InputEventScreenTouch:
		if event.pressed or event.canceled:
			_cancel_press()
		elif event.index == _finger:
			_clear_touch()
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and not event.pressed:
		# Android 先送鼠标模拟释放，再送原始触摸释放；不能等到后者才拦误按。
		if event.canceled or event.position.distance_squared_to(_origin) > TOUCH_SLOP_SQ:
			_cancel_press()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_cancel_press()

func _cancel_press() -> void:
	notification(NOTIFICATION_SCROLL_BEGIN)
	_clear_touch()

func _clear_touch() -> void:
	_finger = -1
	set_process_input(false)
