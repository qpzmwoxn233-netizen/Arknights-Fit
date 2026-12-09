extends Control
## 连续棋盘镜头。坐标、缩放、输入在此；不决定任何战斗规则。

signal zoom_changed(factor: float)

const MIN_COLUMN_WIDTH := 282.0
const GAP := Vector2(22, 42)
const MARGIN := Vector2(38, 30)
const FOCUS_ZOOM := 0.94
const MAX_ZOOM := 1.52
const COMPACT_ZOOM := 0.48
const DRAG_THRESHOLD := 7.0
const TOUCH_SLOP := 10.0

var world: Control
var extent := Vector2.ONE
var zoom_factor := 1.0
var center := Vector2.ZERO
var blocks_input: Callable
var blocks_wheel_at: Callable
# Keep room geometry and fit zoom while a docked report gives its width back to the map.
var folded_sidebar_width := 0.0
var _rects := {}
var _tiles: Dictionary[Vector2i, Control] = {}
var _floors: Array = []
var _layout_queued := false
var _links: Array = []
var _floor_spans := {}
# 最近一次重排使用的输入（视口、侧栏、每个房间的最小尺寸与实例）。
# 只有这些真的变了才重排，避免 minimum_size_changed 连坐。
var _layout_inputs := ""
# 镜头重置只由显式请求触发（进入新节点、切棋盘、定位、全图），
# 重排与视口变化一律不碰 zoom_factor。
var _reset_pending := false
# 最近一次镜头命令是否「全图」。只决定重排时是否回到棋盘中心，不再参与倍率计算。
var _fit_mode := false
var _focused_cell := Vector2i.ZERO
# Offset within the viewport for the most recent wheel or pinch point.
var _reflow_point: Variant = null
var _pointer_down := false
var _panning := false
var _schematic := false
var _last_pointer := Vector2.ZERO
var _press_point := Vector2.ZERO
var _pressed_control: Control
var _click_action: Callable
# Viewport 坐标；指尖不依赖世界节点或地图缩放。
var _fingers: Dictionary[int, Vector2] = {}
var _touch_panned := false
var _pinched := false

func _init() -> void:
	name = "TacticalMap"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = 260
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	world = Control.new()
	world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world)
	world.draw.connect(_draw_world)
	resized.connect(_resized)

func configure(rooms: Array, links: Array, reset_camera := true) -> void:
	_cancel_gesture()
	_floor_spans.clear()
	_links = links
	for room in rooms:
		var cell := Vector2i(int(room["x"]), int(room["y"]))
		var spans: Array = _floor_spans.get(cell.y, [])
		spans.append(cell.x)
		_floor_spans[cell.y] = spans
	_floors = _floor_spans.keys()
	_floors.sort()
	for columns: Array in _floor_spans.values():
		columns.sort()
	if reset_camera:
		_rects.clear()
		_focused_cell = Vector2i.ZERO
		_reflow_point = null
		_fit_mode = true
		_schematic = false
		_reset_pending = true

func add_room(cell: Vector2i, tile: Control) -> void:
	_passive_room_children(tile)
	world.add_child(tile)
	_tiles[cell] = tile
	_set_room_lod(tile)
	tile.minimum_size_changed.connect(_queue_layout)

func _queue_layout() -> void:
	if not _layout_queued:
		_layout_queued = true
		_flush_layout.call_deferred()

func _flush_layout() -> void:
	_layout_queued = false
	if not is_inside_tree() or _tiles.is_empty():
		return
	# 容器量完换行文本会再报一次最小尺寸；输入没变就不再重排。
	if not _reset_pending and _layout_signature() == _layout_inputs:
		return
	layout_rooms()

# 视口、侧栏与房间最小尺寸的指纹。房间实例变了（棋盘重建）也算变化。
func _layout_signature() -> String:
	var parts := PackedStringArray(["%.2f/%.2f/%.2f" % [size.x, size.y, folded_sidebar_width]])
	for cell: Vector2i in _tiles:
		var minimum := _tiles[cell].get_combined_minimum_size()
		parts.append("%d,%d,%d,%.1f,%.1f" % [cell.x, cell.y, _tiles[cell].get_instance_id(), minimum.x, minimum.y])
	return "|".join(parts)

# Preserve the point within the viewed room across width, font and floor-height changes.
func _view_cell(point: Vector2) -> Vector2i:
	var closest := Vector2i.ZERO
	var distance := INF
	for cell: Vector2i in _rects:
		var rect: Rect2 = _rects[cell]
		var d := point.distance_squared_to(point.clamp(rect.position, rect.end))
		if d < distance:
			closest = cell
			distance = d
			if is_zero_approx(d):
				break
	return closest

## 重排只改房间位置、棋盘范围与画面中心；倍率只有显式缩放命令能改。
func layout_rooms() -> void:
	if _tiles.is_empty():
		return
	var anchor := _camera_anchor()
	_reflow()
	if _reset_pending:
		if size.x < 2.0 or size.y < 2.0:
			# 视口还没量出尺寸；保留待重置，等真实尺寸到位再拟合。
			_restore_camera(anchor)
		else:
			_reset_pending = false
			_fit_camera()
	else:
		_restore_camera(anchor)
	_update_transform()

# 只算几何：列宽、楼层高度、房间矩形、棋盘范围。不碰 zoom_factor 与 center。
func _reflow() -> void:
	# Aim for three detail columns. Wider unbreakable content can enlarge all columns.
	var width := clampf(floorf((size.x - folded_sidebar_width - 2 * (MARGIN.x + GAP.x)) / 3.0), MIN_COLUMN_WIDTH, 400.0)
	var heights := {}
	for cell: Vector2i in _tiles:
		var minimum := _tiles[cell].get_combined_minimum_size().ceil()
		width = maxf(width, minimum.x)
		heights[cell.y] = maxf(heights.get(cell.y, 1.0), minimum.y)
	_rects.clear()
	var top := MARGIN.y
	var right := MARGIN.x
	for y: int in _floors:
		var height: float = heights[y]
		for x: int in _floor_spans[y]:
			var cell := Vector2i(x, y)
			var rect := Rect2(MARGIN.x + (x - 1) * (width + GAP.x), top, width, height)
			_rects[cell] = rect
			var tile := _tiles[cell]
			tile.position = rect.position
			tile.size = rect.size
			right = maxf(right, rect.end.x)
		top += height + GAP.y
	extent = Vector2(right + MARGIN.x, top - GAP.y + MARGIN.y)
	world.size = extent
	world.queue_redraw()
	_layout_inputs = _layout_signature()

# 记下镜头正指向的位置：全图模式回中心，聚焦格按格，其余按格内比例。
func _camera_anchor() -> Dictionary:
	if _fit_mode:
		return {}
	if _rects.has(_focused_cell):
		return {"cell": _focused_cell}
	var offset := _reflow_offset()
	var cell := _view_cell(center + offset)
	if not _rects.has(cell):
		return {}
	var previous: Rect2 = _rects[cell]
	return {"cell": cell, "fraction": (center + offset - previous.position) / previous.size}

func _reflow_offset() -> Vector2:
	if _reflow_point == null:
		return Vector2.ZERO
	return ((_reflow_point as Vector2) - size * 0.5) / zoom_factor

func _restore_camera(anchor: Dictionary) -> void:
	if anchor.is_empty():
		center = extent * 0.5
		return
	var cell: Vector2i = anchor["cell"]
	if not _rects.has(cell):
		return
	var rect: Rect2 = _rects[cell]
	if anchor.has("fraction"):
		center = rect.position + rect.size * (anchor["fraction"] as Vector2) - _reflow_offset()
		return
	# Include the existing board margins. On a short axis both limits meet
	# at its midpoint. Re-evaluate after wrapped text settles or the view resizes.
	var half_view := ((size - Vector2(folded_sidebar_width, 0)) * 0.5 / zoom_factor).min(extent * 0.5)
	center = rect.get_center().clamp(half_view, extent - half_view)

# 显式重置：整盘装进视口。只有这里和缩放按钮/手势能写 zoom_factor。
func _fit_camera() -> void:
	zoom_factor = fit_scale()
	if not _schematic and zoom_factor < COMPACT_ZOOM:
		_set_schematic(true)
		_reflow()
		zoom_factor = fit_scale()
	center = extent * 0.5

# 房间内的容器、空白垫片、装饰只能展示，不能吞掉左键按下。
# 只有实际需要点按或右击的控件保留命中；其他新增内容默认穿透给房间。
func _passive_room_children(root: Control) -> void:
	for child in root.get_children():
		if child is Control:
			if not child.has_meta("map_hit"):
				child.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_passive_room_children(child)

func _set_room_lod(tile: Control) -> void:
	var detail: Control = tile.get_meta("detail")
	var summary: Control = tile.get_meta("summary")
	detail.visible = not _schematic
	summary.visible = _schematic

func _set_schematic(value: bool) -> void:
	if value == _schematic:
		return
	_schematic = value
	for tile: Control in _tiles.values():
		_set_room_lod(tile)

func clear_rooms() -> void:
	# 棋盘重绘会替换旧目标，点击作废，但仍可继续拖镜头。
	_pressed_control = null
	_click_action = Callable()
	_tiles.clear()
	_reflow_point = null
	for tile in world.get_children():
		world.remove_child(tile)
		tile.queue_free()

func center_on(cell: Vector2i) -> void:
	if not _tiles.has(cell):
		return
	_fit_mode = false
	_reset_pending = false
	_focused_cell = cell
	_reflow_point = null
	zoom_factor = maxf(zoom_factor, FOCUS_ZOOM)
	_set_schematic(false)
	layout_rooms()

func fit_board() -> void:
	_fit_mode = true
	_focused_cell = Vector2i.ZERO
	_reflow_point = null
	_set_schematic(false)
	_reset_pending = true
	layout_rooms()

func fit_scale() -> float:
	var available := (size - Vector2(12 + folded_sidebar_width, 12)).max(Vector2(60, 60))
	return minf(COMPACT_ZOOM - 0.001 if _schematic else 1.0, minf(available.x / extent.x, available.y / extent.y))

func local_to_map(point: Vector2) -> Vector2:
	return (point - size * 0.5) / zoom_factor + center

## 触屏按钮默认以视野中心为锚点；滚轮仍以鼠标指向的位置为锚点。
func step_zoom(direction: int, anchor_point: Variant = null) -> void:
	_cancel_pointer()
	var local: Vector2 = size * 0.5 if anchor_point == null else anchor_point
	var next := clampf(zoom_factor * pow(1.16, direction), fit_scale(), MAX_ZOOM)
	if is_equal_approx(next, zoom_factor):
		return
	var anchor := local_to_map(local)
	_focused_cell = Vector2i.ZERO
	_fit_mode = false
	_reset_pending = false
	zoom_factor = next
	_reflow_point = local
	center = anchor - (local - size * 0.5) / zoom_factor
	_apply_camera()

func _resized() -> void:
	# 视口变化只重排：倍率与画面中心都不动，需要整盘请按「全图」。
	_reflow_point = null
	layout_rooms()

func _apply_camera() -> void:
	var next_lod := zoom_factor < COMPACT_ZOOM
	if _schematic != next_lod:
		_set_schematic(next_lod)
		layout_rooms()
	else:
		_update_transform()

func _update_transform() -> void:
	center = center.clamp(Vector2.ZERO, extent)
	world.scale = Vector2.ONE * zoom_factor
	world.position = size * 0.5 - center * zoom_factor
	zoom_changed.emit(zoom_factor)

func _gui_input(event: InputEvent) -> void:
	begin_board_input(self, event, Callable())

func begin_board_input(control: Control, event: InputEvent, action: Callable) -> bool:
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		return _begin_touch(control, event.index, control.get_global_transform_with_canvas() * event.position, action)
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return begin_pointer(control, control.get_global_transform_with_canvas() * event.position, action)
	return false

func _begin_touch(control: Control, index: int, point: Vector2, action: Callable) -> bool:
	if _input_blocked() or not _map_contains(point) or _fingers.size() >= 2:
		return false
	if _fingers.is_empty():
		# 不抢占从手牌或侧栏开始的手势。
		if App.touch_count() > 1:
			return false
		_cancel_pointer()
		_touch_panned = false
		_pinched = false
		_pressed_control = control
		_click_action = action
		_press_point = point
	_fingers[index] = point
	if _fingers.size() == 2:
		_pinched = true
		_pressed_control = null
		_click_action = Callable()
	return true

func _map_local(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point

func _map_contains(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(_map_local(point))

func _handle_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed and _fingers.has(event.index):
		var tap: bool = _fingers.size() == 1 and not _pinched and not _touch_panned and not event.canceled and event.position.distance_squared_to(_press_point) <= TOUCH_SLOP * TOUCH_SLOP
		if not event.canceled:
			_move_touch(event.index, event.position)
		_fingers.erase(event.index)
		if _fingers.is_empty():
			var action := _click_action if tap and not _touch_panned and _can_click(event.position) else Callable()
			var target := _pressed_control
			_cancel_gesture()
			if action.is_valid():
				_commit_touch.call_deferred(target, action)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		_move_touch(event.index, event.position)

func _commit_touch(target: Control, action: Callable) -> void:
	if not _input_blocked() and is_instance_valid(target) and target.is_visible_in_tree() and action.is_valid():
		action.call()

func _move_touch(index: int, point: Vector2) -> void:
	var previous: Vector2 = _fingers[index]
	if previous.is_equal_approx(point):
		return
	if _fingers.size() == 2:
		var other_index: int = _fingers.keys()[1] if _fingers.keys()[0] == index else _fingers.keys()[0]
		var other: Vector2 = _fingers[other_index]
		var old_mid := _map_local((previous + other) * 0.5)
		var new_mid := _map_local((point + other) * 0.5)
		var old_distance := _map_local(previous).distance_to(_map_local(other))
		var new_distance := _map_local(point).distance_to(_map_local(other))
		var ratio := maxf(new_distance, 12.0) / maxf(old_distance, 12.0)
		var anchor := local_to_map(old_mid)
		zoom_factor = clampf(zoom_factor * ratio, fit_scale(), MAX_ZOOM)
		_reflow_point = new_mid
		center = anchor - (new_mid - size * 0.5) / zoom_factor
	elif _pinched or _touch_panned or _press_point.distance_squared_to(point) > TOUCH_SLOP * TOUCH_SLOP:
		_reflow_point = null
		center -= (_map_local(point) - _map_local(previous)) / zoom_factor
		_touch_panned = true
	else:
		return
	_fingers[index] = point
	_fit_mode = false
	_reset_pending = false
	_focused_cell = Vector2i.ZERO
	_apply_camera()

func _can_click(point: Vector2) -> bool:
	if not is_instance_valid(_pressed_control) or not _pressed_control.is_visible_in_tree():
		return false
	var local := _pressed_control.get_global_transform_with_canvas().affine_inverse() * point
	return _map_contains(point) and Rect2(Vector2.ZERO, _pressed_control.size).has_point(local)

func _cancel_gesture() -> void:
	_fingers.clear()
	_touch_panned = false
	_pinched = false
	_cancel_pointer()

func begin_pointer(control: Control, viewport_point: Vector2, action: Callable) -> bool:
	# 从真实 GUI 命中开始，而不是仅用矩形拦截屏幕事件（弹窗和手牌优先）。
	var local := _map_local(viewport_point)
	if _input_blocked() or not Rect2(Vector2.ZERO, size).has_point(local):
		return false
	_pointer_down = true
	_pressed_control = control
	_click_action = action
	_press_point = viewport_point
	_last_pointer = local
	return true

func _cancel_pointer() -> void:
	_pointer_down = false
	_pressed_control = null
	_click_action = Callable()
	_panning = false

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED, NOTIFICATION_VISIBILITY_CHANGED]:
		_cancel_gesture()

func _input_blocked() -> bool:
	return not is_visible_in_tree() or (blocks_input.is_valid() and blocks_input.call())

func _update_pointer(point: Vector2, local: Vector2) -> void:
	if not _panning and _press_point.distance_squared_to(point) < DRAG_THRESHOLD * DRAG_THRESHOLD:
		return
	_panning = true
	_focused_cell = Vector2i.ZERO
	_fit_mode = false
	_reset_pending = false
	_reflow_point = null
	center -= (local - _last_pointer) / zoom_factor
	_last_pointer = local
	_apply_camera()

func _input(event: InputEvent) -> void:
	if _input_blocked():
		_cancel_gesture()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_handle_touch(event)
		return
	# Android 同时发模拟鼠标事件；地图只认真实鼠标和上方按指头跟踪的触屏事件。
	if event.device == InputEvent.DEVICE_ID_EMULATION or not _fingers.is_empty():
		return
	if event is InputEventMouseButton:
		var local := _map_local(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed or event.canceled:
				_cancel_pointer()
			elif _pointer_down:
				_update_pointer(event.position, local)
				var click := not _panning and _can_click(event.position)
				var action := _click_action
				_cancel_pointer()
				if click and action.is_valid():
					action.call()
				# 仍交给 Godot 的 GUI 处理释放，以正常清除鼠标捕获。
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and Rect2(Vector2.ZERO, size).has_point(local):
			if blocks_wheel_at.is_valid() and blocks_wheel_at.call(event.position):
				return
			step_zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, local)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pointer_down:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_cancel_pointer()
			return
		_update_pointer(event.position, _map_local(event.position))
		if _panning:
			get_viewport().set_input_as_handled()

func _draw_world() -> void:
	for y in _floor_spans:
		var columns: Array = _floor_spans[y]
		var start := int(columns.front())
		for i in columns.size():
			var last := int(columns[i])
			if i + 1 < columns.size() and int(columns[i + 1]) == last + 1:
				continue
			var first: Rect2 = _rects[Vector2i(start, y)]
			var right: Rect2 = _rects[Vector2i(last, y)]
			var band := Rect2(first.position - Vector2(34, 7), Vector2(right.end.x - first.position.x + 68, first.size.y + 14))
			world.draw_rect(band, Color(0.11, 0.16, 0.2, 0.44))
			world.draw_line(band.position, Vector2(band.end.x, band.position.y), Color(App.DIM, 0.24), 2.0)
			var floor_px := App.font_px(App.FONT_MARK)
			world.draw_string(get_theme_default_font(), band.position + Vector2(2, 5 + get_theme_default_font().get_ascent(floor_px)), "%02d" % int(y), HORIZONTAL_ALIGNMENT_LEFT, -1, floor_px, App.GOLD_DIM)
			if i + 1 < columns.size():
				start = int(columns[i + 1])
	for link in _links:
		var a: Vector2i = link[0]
		var b: Vector2i = link[1]
		var first: Rect2 = _rects[a]
		var second: Rect2 = _rects[b]
		if a.y == b.y:
			var y := first.get_center().y
			for offset in [-4.0, 4.0]:
				world.draw_line(Vector2(first.end.x, y + offset), Vector2(second.position.x, y + offset), Color(App.DIM, 0.75), 2.0)
		else:
			var x := first.get_center().x
			for offset in [-14.0, 14.0]:
				world.draw_line(Vector2(x + offset, first.end.y), Vector2(x + offset, second.position.y), App.GOLD_DIM, 2.0)
			for step in range(8, int(second.position.y - first.end.y), 8):
				world.draw_line(Vector2(x - 14, first.end.y + step), Vector2(x + 14, first.end.y + step), Color(App.GOLD, 0.65), 2.0)
