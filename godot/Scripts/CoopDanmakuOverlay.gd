extends Control
## Kept above both coop screens so a target picker or a new snapshot cannot steal the editor.
signal opened

const Chat := preload("res://Scripts/CoopDanmakuProtocol.gd")
const LANES := 4
const GAP := 30.0
var _rng := RandomNumberGenerator.new()
var _waiting: Array[String] = []
var _band := Control.new()
var _composer := Control.new()
var _entry: Button
var _anchor: Control
var _display_area: Control
var _fx: Node
var _in_lobby := true
var _edit := LineEdit.new()
var _hint: Label
var _send: Callable
var _next_send := 0
var _restore_back := true

func _ready() -> void:
	name = "CoopDanmaku"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_rng.randomize()
	_band.name = "DanmakuLines"
	_band.mouse_filter = MOUSE_FILTER_IGNORE
	_band.clip_contents = true
	add_child(_band)
	_entry = App.button("弹幕", 15)
	_entry.name = "OpenDanmaku"
	_entry.pressed.connect(open_editor)
	add_child(_entry)
	_composer.name = "DanmakuComposer"
	add_child(_composer)
	_composer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_composer.hide()
	var panel := App.vgrad_panel(Color("263746"), Color("111923"), App.CYAN, 10)
	_composer.add_child(panel)
	panel.anchor_left = 0.18
	panel.anchor_right = 0.82
	panel.offset_top = 16
	var col := VBoxContainer.new()
	panel.add_child(col)
	var row := HBoxContainer.new()
	col.add_child(row)
	_edit.name = "DanmakuText"
	_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_edit.placeholder_text = "输入弹幕（最多 60 字）"
	_edit.keep_editing_on_text_submit = true
	_edit.virtual_keyboard_show_on_focus = true
	row.add_child(_edit)
	_edit.text_submitted.connect(func(_text): _submit())
	for title in ["发送", "取消"]:
		var button := App.button(title, 15, title == "发送")
		button.focus_mode = FOCUS_NONE
		row.add_child(button)
		button.pressed.connect(_submit if title == "发送" else close_editor)
	_hint = App.make_label("", 15, App.GOLD)
	col.add_child(_hint)
	Settings.changed.connect(_setting_changed)
	RenderingServer.frame_pre_draw.connect(_place_controls)

func reserve_entry(parent: Container) -> Control:
	var space := Control.new()
	space.mouse_filter = MOUSE_FILTER_IGNORE
	space.custom_minimum_size = _entry.get_combined_minimum_size().max(Vector2(72, 42))
	space.size_flags_vertical = SIZE_SHRINK_CENTER
	parent.add_child(space)
	return space

func attach_entry(space: Control, send: Callable, area: Control, lobby := false, fx: Node = null) -> void:
	_anchor = space
	_display_area = area
	_in_lobby = lobby
	_fx = fx
	_send = send
	show()
	_place_controls()

func leave_room() -> void:
	_fx = null
	close_editor()
	clear_lines()
	_next_send = 0
	hide()

func editing() -> bool:
	return _composer.visible

func open_editor() -> void:
	if not is_visible_in_tree() or editing():
		return
	opened.emit()
	_restore_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	_composer.show()
	_hint.text = ""
	_edit.grab_focus()
	_edit.edit()

func close_editor() -> void:
	if not editing():
		return
	get_tree().quit_on_go_back = _restore_back
	_edit.cancel_ime()
	_edit.unedit()
	_edit.release_focus()
	_edit.clear()
	_composer.hide()

func _exit_tree() -> void:
	if editing():
		get_tree().quit_on_go_back = _restore_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and editing():
		close_editor()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if App.main != null and App.main.pause_screen != null:
		return
	var enter: bool = event.keycode in [KEY_ENTER, KEY_KP_ENTER]
	if editing():
		if (enter or event.keycode == KEY_ESCAPE) and _edit.has_ime_text():
			# Native IME commits through the text input path; this key is not a submit.
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			close_editor()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_TAB:
			_edit.grab_focus()
			get_viewport().set_input_as_handled()
	elif enter and not get_viewport().gui_get_focus_owner() is LineEdit:
		open_editor()
		get_viewport().set_input_as_handled()

func _submit() -> void:
	if not editing() or _edit.has_ime_text():
		return
	if Time.get_ticks_msec() < _next_send:
		_hint.text = "每 2 秒可发一条弹幕"
		return
	var error: String = _send.call(_edit.text)
	if not error.is_empty():
		_hint.text = error
		return
	_next_send = Time.get_ticks_msec() + Chat.INTERVAL_MS
	close_editor()

func show_error(message: String) -> void:
	open_editor()
	_hint.text = message

func receive_line(line: String) -> void:
	if is_visible_in_tree() and Settings.value("danmaku_enabled"):
		_waiting.append(line)

func clear_lines() -> void:
	_waiting.clear()
	for label in _band.get_children():
		_band.remove_child(label)
		label.queue_free()

func _place_controls() -> void:
	if not is_visible_in_tree() or not is_instance_valid(_anchor):
		return
	var home := _anchor.get_global_rect()
	_entry.global_position = home.position
	_entry.size = home.size
	_entry.show()
	_band.show()
	if not is_instance_valid(_fx):
		return
	var kill = _fx.cut_in
	var card := Rect2()
	if kill.is_visible_in_tree() and not kill.cue.is_empty():
		card = (kill.get_global_transform() * kill.card_rect(kill.cue)).grow(3)
	var activation = _fx.s_cut_in
	var strip := Rect2()
	if activation.is_visible_in_tree() and activation.is_active():
		strip = activation.get_global_rect().grow(2)
	if not card.has_area() and not strip.has_area():
		return
	var band := _band.get_global_rect()
	_band.visible = not (band.intersects(card) or band.intersects(strip))
	if home.intersects(card) or home.intersects(strip):
		# The whole header column is reserved, including the free space above the centered button.
		var column := _anchor.get_parent_control().get_global_rect()
		var alternate := Rect2(Vector2(home.position.x, column.position.y), home.size)
		var viewport_bounds := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
		if column.encloses(alternate) and viewport_bounds.encloses(alternate) and not alternate.intersects(card) and not alternate.intersects(strip):
			_entry.global_position = alternate.position
		else:
			_entry.hide()

func _setting_changed(key: String) -> void:
	if key == "danmaku_enabled" and not Settings.value(key):
		clear_lines()
	if key in ["danmaku_font", "danmaku_opacity"]:
		for label: Label in _band.get_children():
			_style(label)

func _style(label: Label) -> void:
	label.add_theme_font_size_override("font_size", roundi(24.0 * float(Settings.value("danmaku_font")) / 100.0))
	label.modulate.a = float(Settings.value("danmaku_opacity")) / 100.0
	label.reset_size()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _waiting.is_empty() and _band.get_child_count() == 0:
		_place_controls()
		return
	if not is_instance_valid(_display_area):
		return
	var area := _display_area.get_global_rect()
	_band.global_position = area.position
	_band.size = area.size
	_place_controls()
	if not _band.visible or not area.has_area():
		return
	var travel := _band.size.x * 0.24 * float(Settings.value("danmaku_speed")) / 100.0 * delta
	var tails := PackedFloat32Array()
	var line_height := get_theme_default_font().get_height(roundi(24.0 * float(Settings.value("danmaku_font")) / 100.0)) + 4
	var lanes := clampi(floori(area.size.y / line_height), 1, 2 if _in_lobby else LANES)
	tails.resize(lanes)
	tails.fill(-INF)
	for label: Label in _band.get_children():
		var lane := int(label.get_meta("lane")) % lanes
		# Increasing font size mid-flight can widen the preceding label.
		label.position = Vector2(maxf(label.position.x - travel, tails[lane] + GAP), _band.size.y * lane / lanes)
		tails[lane] = label.position.x + label.size.x
		if tails[lane] <= 0:
			_band.remove_child(label)
			label.queue_free()
	var available := []
	for lane in lanes:
		if tails[lane] + GAP <= _band.size.x:
			available.append(lane)
	while not _waiting.is_empty() and not available.is_empty():
		var lane: int = available.pop_at(_rng.randi_range(0, available.size() - 1))
		var label := Label.new()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.text = _waiting.pop_front()
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_constant_override("outline_size", 5)
		label.add_theme_color_override("font_outline_color", Color("0a101a"))
		label.set_meta("lane", lane)
		_band.add_child(label)
		_style(label)
		label.position = Vector2(_band.size.x, _band.size.y * lane / lanes)
