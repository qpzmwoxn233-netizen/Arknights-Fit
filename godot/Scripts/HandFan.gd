extends Control
## 扇形布局与指针捕获，不读 Game。只有松手确认才发出 chosen。

signal chosen(index: int)

const Face := preload("res://Scripts/PlayingCard.gd")
const DRAG_THRESHOLD := 8.0
const DROP_Y := -18.0
const GLOW_PERIOD := 1.8
var _cards: Array[Control] = []
var _slots: Array[Transform2D] = []
var _specs: Array = []
var _hovered := -1
var _grabbed := -1
var _raised := -1
var _press_pos := Vector2.ZERO
var _pointer := Vector2.ZERO
var _grab_offset := Vector2.ZERO
var _dragged := false
var _interactive := false
var _finger := -1
var _glow_cards: Array[Face] = []
var _glow_age := 0.0
var _glow_blocked := false
var _glow_paused := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_exited.connect(func(): _hovered = -1)
	resized.connect(_layout)
	set_process(false)

func sync(specs: Array, interactive: bool) -> void:
	if _specs == specs and _interactive == interactive:
		return
	# An ENet update may recolor a different card between press and release.
	# Retain capture only for the same physical card and the same action.
	if _grabbed >= 0:
		var held: Dictionary = _specs[_grabbed]
		var next_index := specs.find(held) if interactive else -1
		if next_index < 0:
			cancel_grab()
		else:
			_grabbed = next_index
	var same_cards := _specs.size() == specs.size()
	if same_cards:
		for i in specs.size():
			if _specs[i].card != specs[i].card:
				same_cards = false
				break
	_interactive = interactive
	_specs = specs
	if not same_cards:
		_hovered = -1
		_raised = -1
		for old in _cards:
			remove_child(old)
			old.queue_free()
		_cards.clear()
		for spec in specs:
			var face := Face.new()
			face.card = spec.card
			face.size = Face.FORMAT
			face.pivot_offset = Face.FORMAT * 0.5
			_cards.append(face)
			add_child(face)
		_layout(false)
	_glow_cards.clear()
	for i in specs.size():
		var face := _cards[i] as Face
		face.mode = specs[i].mode
		face.queue_redraw()
		if specs[i].get("glow", false):
			_glow_cards.append(face)
		else:
			face.set_play_glow(false)
	_apply_glow_visibility()
	set_process(not _cards.is_empty())

## Logical hand order is independent of the draw order of raised cards.
func card_at(index: int) -> Control:
	return _cards[index] if index >= 0 and index < _cards.size() else null

func set_glow_blocked(blocked: bool) -> void:
	_glow_blocked = blocked
	_apply_glow_visibility()

func _apply_glow_visibility() -> void:
	for card_node in _glow_cards:
		card_node.set_play_glow(not _glow_blocked and not _glow_paused)
	_glow_intensity()

func _glow_intensity() -> void:
	if _glow_cards.is_empty() or _glow_blocked or _glow_paused:
		return
	var brightness := 0.43 + 0.57 * (0.5 - 0.5 * cos(TAU * _glow_age / GLOW_PERIOD))
	for card_node in _glow_cards:
		card_node.play_glow.self_modulate.a = brightness

func _layout(cancel_pointer := true) -> void:
	if cancel_pointer:
		cancel_grab()
	_slots.clear()
	var n := _cards.size()
	if n == 0:
		return
	var avail := maxf(Face.FORMAT.x, size.x - 364.0)
	var spacing := minf(Face.FORMAT.x * 0.69, (avail - Face.FORMAT.x) / maxf(float(n - 1), 1.0))
	var left := 144.0 + (avail - Face.FORMAT.x - spacing * (n - 1)) * 0.5
	var center_y := maxf(8.0, size.y - Face.FORMAT.y - 57.0)
	var spread := minf(14.0, 4.0 + 1.25 * n)
	var pivot := Face.FORMAT * 0.5
	for i in n:
		var t := 0.0 if n == 1 else float(i) / float(n - 1) * 2.0 - 1.0
		var angle := deg_to_rad(t * spread)
		var pos := Vector2(left + spacing * i, center_y + t * t * 35.0)
		_slots.append(Transform2D(angle, pos + pivot - pivot.rotated(angle)))
		_cards[i].position = pos
		_cards[i].rotation = angle

func _rest_hit(point: Vector2) -> int:
	for i in range(_slots.size() - 1, -1, -1):
		if Rect2(Vector2.ZERO, Face.FORMAT).has_point(_slots[i].affine_inverse() * point):
			return i
	return -1

func _pick(point: Vector2) -> int:
	var slot := _rest_hit(point)
	if slot >= 0:
		return slot
	# 鼠标可以滑进已经提起的牌，但不会因为其动画而抖动或改变相邻牌的命中顺序。
	if _hovered >= 0 and _hovered < _cards.size():
		var card_node := _cards[_hovered]
		if Rect2(Vector2.ZERO, Face.FORMAT).has_point(card_node.get_transform().affine_inverse() * point):
			return _hovered
	return -1

func _has_point(point: Vector2) -> bool:
	return _grabbed >= 0 or _pick(point) >= 0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not event.canceled and App.touch_count() < 2:
		_begin_grab(event.position, event.index)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion and _grabbed < 0:
			_hovered = _pick(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_begin_grab(event.position)

func _begin_grab(point: Vector2, finger := -1) -> void:
	var i := _pick(point)
	if i < 0 or not _interactive or _grabbed >= 0:
		return
	_finger = finger
	_grabbed = i
	_hovered = i
	_press_pos = point
	_pointer = point
	_grab_offset = _cards[i].position - point
	_dragged = false
	accept_event()

# 离开手牌栏仍追踪；触屏只追踪起手指头，第二指会取消而不是误出牌。
func _input(event: InputEvent) -> void:
	if _grabbed < 0:
		return
	if _finger >= 0:
		if event is InputEventScreenDrag and event.index == _finger:
			_move_grab(make_input_local(event).position)
		elif event is InputEventScreenTouch:
			if not event.pressed and event.index == _finger:
				_finish_grab(event.position, event.canceled, false)
			elif event.pressed and event.index != _finger:
				cancel_grab()
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		_move_grab(make_input_local(event).position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_grab(event.position, event.canceled, true)

func _move_grab(point: Vector2) -> void:
	_pointer = point
	_dragged = _dragged or _pointer.distance_to(_press_pos) > DRAG_THRESHOLD

func _finish_grab(point: Vector2, canceled: bool, mouse: bool) -> void:
	var release := get_global_transform_with_canvas().affine_inverse() * point
	var slot := _grabbed
	var was_dragged := _dragged or release.distance_to(_press_pos) > DRAG_THRESHOLD
	var valid_drop := release.y < DROP_Y and Rect2(Vector2.ZERO, get_viewport_rect().size).has_point(point)
	var choose: bool = not canceled and (not was_dragged or (valid_drop and bool(_specs[slot]["draggable"])))
	cancel_grab()
	_hovered = _pick(release) if mouse else -1
	if choose:
		if mouse:
			chosen.emit(slot)
		else:
			_commit_touch.call_deferred(slot, _cards[slot], _specs[slot])

func _commit_touch(slot: int, card: Control, spec: Dictionary) -> void:
	if _interactive and slot < _cards.size() and is_instance_valid(card) and _cards[slot] == card and _specs[slot] == spec:
		chosen.emit(slot)

func cancel_grab() -> void:
	if _finger >= 0:
		_hovered = -1
	_finger = -1
	_grabbed = -1
	_dragged = false

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		cancel_grab()
		_hovered = -1
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		_glow_paused = what == NOTIFICATION_PAUSED
		_apply_glow_visibility()

func _process(dt: float) -> void:
	if not _glow_cards.is_empty() and not _glow_blocked and not _glow_paused:
		_glow_age = fposmod(_glow_age + dt, GLOW_PERIOD)
		_glow_intensity()
	var t := 1.0 - exp(-dt * 18.0)
	var raised_idx := _grabbed if _grabbed >= 0 else _hovered
	if _raised != raised_idx:
		# 只在手牌容器内调整绘制顺序，不用 z_index 把卡牌带到任务/藏品弹窗之上。
		if _raised >= 0:
			move_child(_cards[_raised], _raised)
		if raised_idx >= 0:
			move_child(_cards[raised_idx], _cards.size() - 1)
		_raised = raised_idx
	for i in _cards.size():
		var node := _cards[i]
		var pivot := node.pivot_offset
		var basis := _slots[i]
		var settled_pos := basis.origin + pivot.rotated(basis.get_rotation()) - pivot
		var target_pos := settled_pos
		var target_rot := basis.get_rotation()
		var target_scale := 1.0
		var raised := i == raised_idx
		if raised:
			target_rot = 0.0
			target_pos.y -= 42.0
			target_scale = 1.09
			if i == _grabbed:
				if _dragged:
					target_pos = _pointer + _grab_offset
				target_scale = 1.045
		node.position = node.position.lerp(target_pos, 1.0 if i == _grabbed and _dragged else t)
		node.rotation = lerp_angle(node.rotation, target_rot, t)
		node.scale = node.scale.lerp(Vector2.ONE * target_scale, t)
		node.picked = raised
