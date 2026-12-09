extends Control

signal decided(option: int, decision: int)
signal pause_requested
signal pressure_requested

const Rules := preload("res://Scripts/Longspring.gd")
const TaskBrief := preload("res://Scripts/TaskBrief.gd")
const ART := preload("res://Assets/Backgrounds/longspring_overview.png")
const BACKDROP := preload("res://Assets/Backgrounds/Avg_bg_bg_deserttownD.png")
const SAND := Color("f3cc86")
const TERRAIN := {"market": "集市", "well": "井台", "cache": "驿站", "gate": "沙地", "recruit": "驻点"}
const ICONS := {"market": "⚔", "well": "◈", "cache": "◆", "gate": "✦", "recruit": "✚"}

var timer_dock: VBoxContainer
var _state := {}
var _vote := {}
var _coop := false
var _difficulty := "normal"
var _selected := 0
var _confirming := false
var _terrain: TextureRect
var _pin_stems: Control
var _markers := {}
var _balance: Button
var _seats: Label
var _title: Label
var _kind: Label
var _goal: Label
var _reward: Label
var _condition: Label
var _status: Label
var _instances: HBoxContainer
var _instance_scroll: ScrollContainer
var _explore: Button
var _enter: Button

func _ready() -> void:
	name = "LongspringMap"
	var bg := _texture(BACKDROP, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	bg.material = preload("res://Assets/Backgrounds/longspring_street.tres")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var scrim := ColorRect.new()
	scrim.color = Color("1d1411de")
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	margin.add_child(page)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	page.add_child(header)
	var heading := App.title(Rules.LEVEL.name, 38, App.TEXT)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	_seats = App.make_label("", 20, App.TEXT)
	header.add_child(_seats)
	_balance = App.button("", 20)
	_balance.name = "SandBalance"
	_balance.add_theme_color_override("font_color", SAND)
	_balance.pressed.connect(func(): pressure_requested.emit())
	header.add_child(_balance)
	var pause := App.button("暂停", 18)
	pause.custom_minimum_size = Vector2(88, 52)
	pause.pressed.connect(func(): pause_requested.emit())
	header.add_child(pause)
	page.add_child(App.hline(Color("ad8463")))

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	page.add_child(body)
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = SIZE_EXPAND_FILL
	plate.add_theme_stylebox_override("panel", _panel(Color("211813"), Color("84624a"), 1))
	body.add_child(plate)
	var map_col := VBoxContainer.new()
	map_col.add_theme_constant_override("separation", 8)
	plate.add_child(map_col)
	var map_root := Control.new()
	map_root.size_flags_vertical = SIZE_EXPAND_FILL
	map_root.clip_contents = true
	map_col.add_child(map_root)
	_terrain = _texture(ART, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_terrain.material = preload("res://Assets/Backgrounds/longspring_overview.tres")
	map_root.add_child(_terrain)
	_terrain.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pin_stems = Control.new()
	_pin_stems.mouse_filter = MOUSE_FILTER_IGNORE
	map_root.add_child(_pin_stems)
	_pin_stems.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pin_stems.draw.connect(_draw_stems)
	for id in Rules.TEMPLATES:
		var pin := App.button("", 20)
		pin.name = "Landmark_" + id
		pin.pressed.connect(_select_landmark.bind(id))
		map_root.add_child(pin)
		_markers[id] = pin
	map_root.resized.connect(_position_markers)
	_instance_scroll = ScrollContainer.new()
	_instance_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_instance_scroll.custom_minimum_size.y = 64
	map_col.add_child(_instance_scroll)
	_instances = HBoxContainer.new()
	_instances.add_theme_constant_override("separation", 8)
	_instance_scroll.add_child(_instances)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 392
	panel.add_theme_stylebox_override("panel", _panel(Color("231b17f8"), Color("aa805b"), 20))
	body.add_child(panel)
	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation", 14)
	panel.add_child(sidebar)
	var scroller := App.scroll()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.size_flags_vertical = SIZE_EXPAND_FILL
	sidebar.add_child(scroller)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 14)
	scroller.add_child(details)
	_kind = _line(details, 17, SAND)
	_title = _line(details, 30, App.TEXT)
	details.add_child(App.hline(Color("76553b")))
	_goal = _line(details, 22, App.TEXT)
	_reward = _line(details, 20, SAND)
	_condition = _line(details, 20, Color("e0c9b1"))
	_status = _line(sidebar, 19, App.TEXT)
	_explore = App.button("探索 · 1 格", 22)
	_explore.name = "ExploreLongspring"
	_explore.custom_minimum_size.y = 62
	_explore.pressed.connect(_explore_pressed)
	sidebar.add_child(_explore)
	_enter = App.button("进入节点", 22, true)
	_enter.name = "EnterLongspringNode"
	_enter.custom_minimum_size.y = 62
	_enter.pressed.connect(_enter_pressed)
	sidebar.add_child(_enter)
	timer_dock = page
	_position_markers()

func sync(state: Dictionary, coop: bool, vote: Dictionary, difficulty := "normal") -> void:
	if state.get("mode") != "map":
		hide()
		_confirming = false
		return
	var was_visible := visible
	show()
	if was_visible and _state == state and _vote == vote and _coop == coop and _difficulty == difficulty:
		return
	var decision_changed: bool = _state.get("decision", -1) != state.decision
	var nodes_changed: bool = _state.get("nodes", {}) != state.nodes
	if decision_changed or not was_visible:
		_confirming = false
		if state.last.has("node"):
			_selected = int(state.last.node)
	_state = state.duplicate(true)
	_vote = vote.duplicate(true)
	_coop = coop
	_difficulty = difficulty
	if nodes_changed or not was_visible:
		_rebuild_instances()
	_update_details()

func _texture(art: Texture2D, stretch: int) -> TextureRect:
	var node := TextureRect.new()
	node.texture = art
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = stretch
	node.mouse_filter = MOUSE_FILTER_IGNORE
	return node

func _panel(bg: Color, edge: Color, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

func _line(parent: VBoxContainer, font_size: int, ink: Color) -> Label:
	var label := App.make_label("", font_size, ink)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _position_markers() -> void:
	var available: Vector2 = _terrain.get_parent().size
	if available.x <= 0 or available.y <= 0:
		return
	var art_size := ART.get_size()
	var drawing := art_size * maxf(available.x / art_size.x, available.y / art_size.y)
	var origin := (available - drawing) * 0.5
	for id in _markers:
		var pin: Button = _markers[id]
		pin.size = Vector2(168, 56)
		var center: Vector2 = origin + drawing * Rules.TEMPLATES[id].pin
		var pos := center - Vector2(pin.size.x * 0.5, pin.size.y + 16)
		pin.position = pos.clamp(Vector2(4, 4), (available - pin.size - Vector2(4, 26)).max(Vector2(4, 4)))
	_pin_stems.queue_redraw()

func _draw_stems() -> void:
	for id in _markers:
		var pin: Button = _markers[id]
		var start := pin.position + Vector2(pin.size.x * 0.5, pin.size.y)
		var end := start + Vector2(0, 16)
		var color: Color = Color("c19d79") if pin.disabled else Rules.TEMPLATES[id].color
		_pin_stems.draw_line(start, end, color, 2.0, true)
		_pin_stems.draw_circle(end, 5.0, Color("251913"), true, -1.0, true)
		_pin_stems.draw_arc(end, 5.0, 0, TAU, 18, color, 1.5, true)

func _landmark_nodes(template: String) -> Array:
	return _state.nodes.values().filter(func(node): return node.template == template)

func _select_landmark(template: String) -> void:
	var matches := _landmark_nodes(template)
	if matches.is_empty():
		return
	matches.reverse()
	for node in matches:
		if not node.done:
			_select(int(node.id))
			return
	_select(int(matches.front().id))

func _rebuild_instances() -> void:
	for child in _instances.get_children():
		_instances.remove_child(child)
		child.queue_free()
	var nodes: Array = _state.nodes.values()
	nodes.reverse()
	for node in nodes:
		var data: Dictionary = Rules.TEMPLATES[node.template]
		var button := App.button("%s #%d  %s" % [data.name, node.id, "已完成" if node.done else "待进入"], 18)
		button.name = "Node_%d" % node.id
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(169, 48)
		button.set_meta("node_id", node.id)
		button.pressed.connect(_select.bind(int(node.id)))
		_instances.add_child(button)
	_instance_scroll.visible = not nodes.is_empty()
	_instance_scroll.set_deferred("scroll_horizontal", 0)

func _select(id: int) -> void:
	_selected = id
	_confirming = false
	_update_details()

func _update_details() -> void:
	var node: Dictionary = _state.nodes.get(_selected, {})
	var locked: bool = _coop and (not _vote.get("may_vote", false) or int(_vote.get("mine", -1)) >= 0)
	var stage: Dictionary = Rules.PRESSURE[_state.pressure_stage]
	_balance.text = "时之砂 %d / %d · 敌情%s ›" % [_state.balance, Rules.LEVEL.startingSand, stage.name]
	_balance.tooltip_text = Rules.forecast(_state, _difficulty)
	_seats.text = "已提交  %d / %d" % [_vote.get("submitted", []).size(), _vote.get("total", 0)] if _coop else ""
	for id in _markers:
		var pin: Button = _markers[id]
		var matches := _landmark_nodes(id)
		var ready := matches.filter(func(entry): return not entry.done).size()
		var caption: String = TERRAIN[id] if matches.is_empty() else Rules.TEMPLATES[id].name
		var count := "待探索" if matches.is_empty() else ("%d 处待进入" % ready if ready > 0 else "已完成")
		pin.text = "%s %s\n%s" % [ICONS[id], caption, count]
		var accent: Color = Rules.TEMPLATES[id].color if not matches.is_empty() else Color("e4cbb3")
		pin.add_theme_color_override("font_color", accent)
		pin.add_theme_color_override("font_disabled_color", accent)
		pin.add_theme_stylebox_override("normal", _panel(Color("21150ef4"), accent, 5))
		pin.add_theme_stylebox_override("disabled", _panel(Color("302016e8"), Color("967556"), 5))
		pin.add_theme_stylebox_override("hover", _panel(Color("4b3023fd"), accent, 5))
		if node.get("template") == id:
			pin.add_theme_stylebox_override("normal", _panel(Color("584032"), accent, 5))
		pin.disabled = matches.is_empty()
	_position_markers()
	for button in _instances.get_children():
		button.set_pressed_no_signal(int(button.get_meta("node_id")) == _selected)
	if node.is_empty():
		_kind.text = "节点勘察"
		_title.text = "勘察长泉镇"
		_goal.text = "每次探索随机揭示一处节点，命中的类型在本局降权。可自由进入已发现的节点。"
		_reward.text = "首个普通节点完成后，可从随机两件未持有藏品中选一件。"
		_condition.text = "节点内每完整一轮消耗 1 格时之砂。"
	else:
		var data: Dictionary = Rules.TEMPLATES[node.template]
		var benefit: Dictionary = node.get("reward", data.reward)
		_kind.text = "%s  ·  %s" % [data.kind, "已完成" if node.done else "待进入"]
		_title.text = "%s #%d" % [data.name, node.id]
		_goal.text = "%s · 危险度%s　%s" % [node.route, node.danger, data.goal]
		if node.template == "market":
			_goal.text += " 领队为%s。" % GameData.DATA.ENEMIES[node.formation[0]].name
		_reward.text = "奖励 · " + TaskBrief.reward(benefit)
		if _coop and benefit.t == "heal":
			_reward.text = "奖励 · 恢复全队核心 %d HP。" % int(benefit.n)
		if benefit.t == "recruit":
			_reward.text = "奖励 · 从本席合法后备中招募一名干员。默认最多展示两名，前线满员时先选择退役角色。"
		if not _state.first_ordinary and benefit.t != "relic":
			_reward.text += " 首个普通节点额外随机二选一藏品。"
		_condition.text = "全席达标并完成领奖后离开。进入不扣砂。" if _coop else "进入不扣砂。达标并完成领奖后离开。"
		if node.done and benefit.t == "recruit":
			_condition.text = "各席招募已结算。" if _coop else "招募已结算。"
			var skipped: Array = node.get("recruit_skipped", [])
			if not skipped.is_empty():
				var who := "席位 %s " % "、".join(skipped.map(func(slot): return str(slot))) if _coop else ""
				_condition.text += who + "没有可招募的后备角色。"
		elif node.done and _coop:
			_condition.text = "全队已恢复核心。" if benefit.t == "heal" else "席位 %d 已领取节点奖励。" % node.recipient
	_status.text = "时之砂耗尽。完成一个节点后迎战传奇战争幽灵。" if int(_state.balance) <= 0 else ""
	_condition.text += "\n真实击败敌人时额外获得 1 张升级牌。入场最多抽 4 张，补至 8 张。\n敌情在普通节点领完奖励后按队伍成长结算。"
	if _coop and int(_vote.get("mine", -1)) >= 0:
		var submitted := int(_vote.mine)
		var choice := "探索" if submitted == 0 else "进入 #%d" % submitted
		_status.text += ("\n" if not _status.text.is_empty() else "") + "已提交「%s」，等待其他席位。" % choice
	elif _coop and not locked:
		_status.text += ("\n" if not _status.text.is_empty() else "") + "各席各选一项。分歧时随机抽一席。"
	_explore.text = "确认探索 · 1 格" if _confirming else "探索 · 1 格"
	_explore.disabled = locked or int(_state.balance) <= 0
	_enter.text = "取消" if _confirming else "进入节点"
	_enter.disabled = not _confirming and (locked or not Rules.valid_option(_state, _selected) or _selected == 0)

func _explore_pressed() -> void:
	if _confirming:
		_confirming = false
		decided.emit(0, int(_state.decision))
	else:
		_confirming = true
		_update_details()

func _enter_pressed() -> void:
	if _confirming:
		_confirming = false
		_update_details()
	else:
		decided.emit(_selected, int(_state.decision))
