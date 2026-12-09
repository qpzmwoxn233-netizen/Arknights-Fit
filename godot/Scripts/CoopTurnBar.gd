extends MarginContainer
## Countdown samples come from the host. Only the displayed value advances locally.

signal stop_requested
signal draws_requested

const LIMIT_MS := 20000
var caption: Label
var progress := ProgressBar.new()
var seconds: Label
var stop_button: Button
var draw_button: Button
var _turn := -1
var _slot := 0
var _remaining := -1
var _running := false
var _revision := -1
var _sample_time := 0

func _ready() -> void:
	name = "CoopTurnBar"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("margin_left", 14)
	add_theme_constant_override("margin_right", 14)
	add_theme_constant_override("margin_bottom", 3)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	caption = App.make_label("", 14, App.TEXT)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(caption)
	progress.name = "TurnCountdown"
	progress.max_value = LIMIT_MS
	progress.step = 0
	progress.show_percentage = false
	progress.mouse_filter = MOUSE_FILTER_IGNORE
	progress.size_flags_horizontal = SIZE_EXPAND_FILL
	progress.size_flags_stretch_ratio = 2
	progress.size_flags_vertical = SIZE_SHRINK_CENTER
	progress.custom_minimum_size = Vector2(80, 7)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("89ff62")
	fill.set_corner_radius_all(4)
	fill.shadow_color = Color("65ff5488")
	fill.shadow_size = 4
	var track := StyleBoxFlat.new()
	track.bg_color = Color("24352f")
	track.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("fill", fill)
	progress.add_theme_stylebox_override("background", track)
	row.add_child(progress)
	seconds = App.make_label("", 14, Color("b5ffa3"))
	seconds.custom_minimum_size.x = 50
	seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(seconds)
	draw_button = _compact_button("本轮发牌")
	draw_button.pressed.connect(func(): draws_requested.emit())
	row.add_child(draw_button)
	stop_button = _compact_button("停止托管", true)
	stop_button.pressed.connect(func(): stop_requested.emit())
	row.add_child(stop_button)

func _compact_button(title: String, primary := false) -> Button:
	var button := App.button(title, 14, primary, true)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state)
		style.content_margin_top = 4
		style.content_margin_bottom = 4
	return button

func sync(view: Dictionary) -> void:
	var seat_id := int(view.get("current_slot", 0))
	var seat: Dictionary = view.seats.get(seat_id, {})
	var in_turn: bool = view.stage in ["planning", "settlement"] and not seat.is_empty()
	var in_vote: bool = view.stage == "longspring_map"
	var automatic := bool(seat.get("ai", false)) or bool(seat.get("takeover", false))
	stop_button.visible = bool(view.get("can_stop_auto", false))
	draw_button.visible = view.stage in ["planning", "enemy"] and not view.get("round_draws", {}).is_empty()
	visible = in_turn or in_vote or stop_button.visible or view.stage == "enemy"
	caption.text = "敌方回合" if view.stage == "enemy" else "回合结算"
	if in_vote:
		caption.text = "长泉镇 · 探索决策"
	if in_turn:
		var state := "你的回合" if seat_id == view.your_slot else "行动中"
		if automatic:
			state = "托管中" if seat.get("takeover", false) else "AI 行动中"
		elif not seat.get("online", true):
			state = "等待重连"
		elif view.stage == "settlement":
			state = "领取结算奖励"
		elif not view.timer_running:
			state = "计时暂停"
		caption.text = "%s　席位 %d · %s" % [state, seat_id, seat.name]
	caption.tooltip_text = caption.text
	progress.visible = in_vote or (in_turn and not automatic)
	seconds.visible = progress.visible
	var turn := int(view.get("turn_id", 0))
	var revision := int(view.get("choice_revision", 0))
	var remaining := clampi(int(view.get("remaining_ms", 0)), 0, LIMIT_MS)
	var running := progress.visible and bool(view.get("timer_running", false))
	if turn != _turn or seat_id != _slot or running != _running or remaining != _remaining or revision != _revision:
		_sample_time = Time.get_ticks_msec()
		_turn = turn
		_slot = seat_id
		_revision = revision
		_running = running
		_remaining = remaining
	_draw_sample()
	set_process(_running)

func _process(_delta: float) -> void:
	_draw_sample()

func _draw_sample() -> void:
	var elapsed := Time.get_ticks_msec() - _sample_time if _running else 0
	progress.value = maxi(0, _remaining - elapsed)
	seconds.text = "%d 秒" % ceili(progress.value / 1000.0)
