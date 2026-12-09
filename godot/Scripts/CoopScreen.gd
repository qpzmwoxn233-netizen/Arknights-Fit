extends Control
## Room management and the seat-filtered read model for BattleScreen.
const Lan := preload("res://Scripts/CoopLan.gd")
const Session := preload("res://Scripts/CoopSession.gd")
const Battle := preload("res://Scripts/BattleScreen.gd")
const BattleView := preload("res://Scripts/CoopBattleView.gd")
const TurnBar := preload("res://Scripts/CoopTurnBar.gd")
const Settlement := preload("res://Scripts/RunSettlement.gd")
const SquadPicker := preload("res://Scripts/SquadPicker.gd")
const SquadRules := preload("res://Scripts/SquadRules.gd")
const SquadView := preload("res://Scripts/SquadView.gd")

var lan: Lan
var page: VBoxContainer
var content: VBoxContainer
var status: Label
var level_pick: OptionButton
var difficulty_pick: OptionButton
var roster_pick: OptionButton
var slot_pick: SpinBox
var ai_pick: SpinBox
var binding: OptionButton
var host_port: LineEdit
var join_ip: LineEdit
var join_port: LineEdit
var room: LineEdit
var player: LineEdit
var _main: Control
var battle: Battle
var _turn_bar: TurnBar
var _reported_turn := -1
var _reported_blocked := false
var _lobby_shell: Control
var _setup_panel: VBoxContainer
var _last_view: Dictionary = {}
var _played_events: Array = []
var _settlement: Settlement
var _official_run := true
var _lobby_footer: VBoxContainer
var _seat_grid: GridContainer
var _lobby_start_button: Button
var _lobby_waiting_label: Label
var _start_in_flight := false
var _roster_id := ""
var _manual_keys: Array = []
var _manual_picker: SquadPicker
var _roster_confirm: Button
var _roster_summary: Label
var _roster_preview: VBoxContainer
var _profile_id := ""
var _danmaku := preload("res://Scripts/CoopDanmakuOverlay.gd").new()
var _chat_lobby_space: Control
var _chat_lobby_band := Control.new()

func setup(_main: Control, args: Dictionary) -> void:
	self._main = _main
	_official_run = bool(args.get("official_run", true))
	_lobby_shell = Control.new()
	_lobby_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_lobby_shell)
	_lobby_shell.add_child(App.page_chrome(0.90, 0.012, 19))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_lobby_shell.add_child(margin)
	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 7)
	margin.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	header.add_child(_button("返回主菜单", func(): App.goto("menu")))
	var title := App.head("局域网合作", 26, App.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_chat_lobby_band.custom_minimum_size.y = 104
	_chat_lobby_band.size_flags_stretch_ratio = 4
	_chat_lobby_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_lobby_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_chat_lobby_band)
	header.add_child(_button("断开 / 关闭房间", _leave))
	status = _label(page, "在同一个局域网中输入主持机 IPv4 地址与端口。", 15)
	status.name = "CoopConnectionStatus"
	page.add_child(App.deco_rule())
	var scroll := App.scroll()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	_lobby_footer = VBoxContainer.new()
	_lobby_footer.add_theme_constant_override("separation", 8)
	page.add_child(_lobby_footer)
	_seat_grid = GridContainer.new()
	_seat_grid.name = "RoomSeats"
	_seat_grid.add_theme_constant_override("h_separation", 10)
	_seat_grid.add_theme_constant_override("v_separation", 6)
	_lobby_footer.add_child(_seat_grid)
	get_viewport().size_changed.connect(_fit_seat_columns)
	var launch := HBoxContainer.new()
	launch.add_theme_constant_override("separation", 14)
	_lobby_footer.add_child(launch)
	_lobby_waiting_label = App.make_label("等待房主开始游戏", 15, App.TEXT)
	_lobby_waiting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_waiting_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch.add_child(_lobby_waiting_label)
	_roster_confirm = _button("确认本席编队", _confirm_roster)
	launch.add_child(_roster_confirm)
	_lobby_start_button = App.button("开始游戏", 18, true)
	_lobby_start_button.pressed.connect(_start_game)
	_lobby_start_button.name = "CoopStartGame"
	_lobby_start_button.custom_minimum_size = Vector2(240, 64 if App.touch_ui() else 52)
	launch.add_child(_lobby_start_button)
	_lobby_footer.hide()
	lan = Lan.new()
	if _official_run:
		lan.trophy_store = Profiles.store
	lan.name = "Lan"
	add_child(lan)
	lan.updated.connect(_render)
	lan.notice.connect(_notice)
	lan.combat.connect(_played_events.append)
	add_child(_danmaku)
	_chat_lobby_space = _danmaku.reserve_entry(header)
	lan.danmaku_line.connect(_danmaku.receive_line)
	lan.danmaku_error.connect(_danmaku.show_error)
	_danmaku.opened.connect(func():
		if is_instance_valid(battle):
			battle.hand_box.cancel_grab())
	_connection_forms()

func _button(title: String, callback: Callable) -> Button:
	var button := App.button(title, 15)
	button.pressed.connect(callback)
	return button

func _label(parent: Control, title: String, px := 15, color := App.TEXT) -> Label:
	var l := App.make_label(title, px, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func _box(parent: Control) -> VBoxContainer:
	var p := App.vgrad_panel(Color("253343"), Color("111923"), App.LINE2, 8, 10)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	p.add_child(col)
	return col

func _field(parent: Control, label: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var name_ := _label(row, label)
	name_.custom_minimum_size.x = 178
	name_.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = 36
	row.add_child(control)

func _line(value: String, limit: int, placeholder := "") -> LineEdit:
	var line := LineEdit.new()
	line.text = value
	line.max_length = limit
	line.placeholder_text = placeholder
	return line

func _choices(values: Array) -> OptionButton:
	var pick := OptionButton.new()
	pick.fit_to_longest_item = false
	for value in values:
		pick.add_item(value)
	return pick

func _counter(minimum: int, maximum: int, initial: int) -> SpinBox:
	var counter := SpinBox.new()
	counter.min_value = minimum
	counter.max_value = maximum
	counter.value = initial
	return counter

func _connection_forms() -> void:
	_danmaku.leave_room()
	_chat_lobby_band.hide()
	_chat_lobby_space.hide()
	_clear(content)
	_last_view = {}
	_settlement = null
	_lobby_footer.hide()
	_lobby_shell.show()
	_start_in_flight = false
	_roster_id = ""
	_manual_keys.clear()
	_profile_id = Profiles.store.active_id()
	var profile := Profiles.store.profile(_profile_id)
	player = _line(profile.get("nick","博士"), Profiles.Store.NICK_LIMIT, "玩家昵称（1–20 字）")
	_field(content, "玩家名", player)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	content.add_child(columns)
	var host := _box(columns)
	_label(host, "主持房间", 21, App.GOLD)
	room = _line("罗德岛合作房",24)
	_field(host, "房间名", room)
	binding = _choices([])
	for interface in Lan.interfaces():
		binding.add_item(interface.label)
		binding.set_item_metadata(binding.item_count - 1, interface.ip)
	binding.select(0)
	_field(host, "绑定网卡 / IP", binding)
	host_port = _line(str(lan.port), 5)
	_field(host, "监听端口", host_port)
	slot_pick = _counter(1,4,1)
	_field(host, "总席位", slot_pick)
	_label(host, "含房主在内，两人合作选 2 席。", 14, App.DIM)
	ai_pick = _counter(0,0,0)
	_field(host, "AI 队友", ai_pick)
	slot_pick.value_changed.connect(func(n): ai_pick.max_value = n - 1)
	# Rebuilding the lobby detaches the tapped controls. Finish dispatching
	# Android's mouse/touch pair before replacing the connection form.
	host.add_child(_button("创建房间", _host.call_deferred))
	var join := _box(columns)
	_label(join, "加入房间", 21, App.GOLD)
	join_ip = _line(lan.address if not lan.is_host else "",15,"例如 192.168.1.20")
	join_port = _line(str(lan.port),5)
	_field(join, "主持机 IPv4", join_ip)
	_field(join, "端口", join_port)
	join.add_child(_button("连接", _join.bind(false)))
	if not lan.resume_key.is_empty():
		join.add_child(_button("恢复原席位", _join.bind(true)))
	_label(join, "同一 Wi-Fi 或有线局域网。远程互联网联机规划中。", 14, App.DIM)

func _host() -> void:
	if not Lan.valid_port(host_port.text.strip_edges()):
		_notice("端口须在 1024–65535 之间")
		return
	var err := lan.host(binding.get_selected_metadata(), int(host_port.text), room.text, player.text, int(slot_pick.value), int(ai_pick.value))
	if err != "":
		_notice(err)

func _start_game() -> void:
	if not lan.is_host or lan.session == null or lan.session.stage != "lobby":
		return
	if lan.session.active_count() < 1:
		_notice("房间没有有效席位，暂时无法开始")
		return
	if level_pick == null or roster_pick == null or difficulty_pick == null:
		_notice("关卡或携带名单设置尚未就绪")
		return
	if _lobby_start_button.disabled or not _local_roster_valid():
		return
	_start_in_flight = true
	_lobby_start_button.disabled = true
	var chosen := level_pick.get_selected_id()
	lan.send("start", {"level":chosen, "roster":_chosen_roster(), "difficulty":Game.DIFFICULTIES[difficulty_pick.selected],
		"seed":int(Time.get_ticks_usec() % 2147483647),
		"cognition_unlocked":Profiles.store.unlocked_operators(_profile_id)})

func _confirm_roster() -> void:
	if _local_roster_valid():
		lan.send("set_roster", {"roster":_chosen_roster(), "cognition_unlocked":Profiles.store.unlocked_operators(_profile_id)})

func _local_roster_valid() -> bool:
	return is_instance_valid(roster_pick) and SquadRules.valid(
		_chosen_roster(), Profiles.store.unlocked_operators(_profile_id))

func _join(resume: bool) -> void:
	if not Lan.valid_port(join_port.text.strip_edges()):
		_notice("端口须在 1024–65535 之间")
		return
	var err := lan.join(join_ip.text.strip_edges(), int(join_port.text),player.text,resume)
	if err != "":
		_notice(err)
	else:
		status.text = "正在连接 %s:%d…" % [lan.address, lan.port]

func _leave() -> void:
	if not lan.is_host and lan.state == "connected":
		lan.leave_for_reconnect()
		return
	lan.close()
	_close_battle()
	Music.play_for_level(-1)
	_connection_forms()
	status.text = "会话已关闭"

func _notice(message: String) -> void:
	if is_instance_valid(_lobby_start_button) and lan.is_host and lan.session != null and lan.session.stage == "lobby":
		_start_in_flight = false
		_update_lobby_controls()
	if lan.state == "disconnected":
		_close_battle()
		Music.play_for_level(-1)
		_connection_forms()
	status.text = message
	if is_instance_valid(battle):
		battle.game.log_line(message, "bad")

func _close_battle() -> void:
	if is_instance_valid(battle):
		_main.close_pause()
		battle.hide()
		battle.queue_free()
		battle = null
		_turn_bar = null
		_reported_turn = -1
		Sfx.clear_operator_voice_queue()
	_played_events.clear()

func _render(view: Dictionary) -> void:
	var previous := _last_view
	_last_view = view
	if view.stage == "lobby":
		if is_instance_valid(battle):
			_close_battle()
			_settlement = null
			Music.play_for_level(-1)
		_chat_lobby_band.show()
		_chat_lobby_space.show()
		_danmaku.attach_entry(_chat_lobby_space, lan.send_danmaku, _chat_lobby_band, true)
		_lobby_shell.show()
		_lobby_footer.show()
		if previous.get("stage") != "lobby":
			_clear(content)
			_setup_panel = _box(content)
		if view != previous:
			status.text = "%s · %s:%d · %d/%d 席" % [lan.room_name,lan.address,lan.port,view.seats.size(),view.capacity]
			_render_lobby(view)
		return
	if not view.has("battle"):
		return
	_start_in_flight = false
	_lobby_shell.hide()
	Music.play_for_level(int(view.level))
	_render_battle(view, previous)

func _render_battle(view: Dictionary, prior: Dictionary) -> void:
	var snapshot: Dictionary = view.battle
	var vote: Dictionary = view.get("longspring_vote", {})
	var created := not is_instance_valid(battle)
	var mine: Dictionary = view.seats[view.your_slot]
	var human := not bool(mine.ai) and not bool(mine.get("takeover", false)) and not bool(view.get("can_stop_auto", false))
	var may_play: bool = human and view.stage in ["planning", "settlement"] and view.current_slot == view.your_slot
	var settling: bool = view.stage == "settlement"
	var may_deploy: bool = human and view.stage == "setup" and not mine.get("deployed", false)
	if created:
		var read_model := Game.new()
		BattleView.apply(read_model, snapshot, may_play)
		if lan.is_host:
			_settlement = Settlement.new(Profiles.store, _official_run)
			lan.session.game.run_ended.connect(_settlement.finish)
		battle = Battle.new()
		battle.longspring_vote = vote
		battle.coop_trophy_reader = lan.local_trophy_reader()
		battle.name = "CoopBattle"
		add_child(battle)
		battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_turn_bar = TurnBar.new()
		_turn_bar.stop_requested.connect(_stop_auto)
		_turn_bar.draws_requested.connect(_show_round_draws)
		battle.danmaku = _danmaku
		battle.setup(_main, {"game":read_model, "your_slot":view.your_slot, "action_sink":_battle_input, "settlement":_settlement})
		move_child(_danmaku, -1)
	battle.place_coop_turn_bar(_turn_bar, view.stage == "longspring_map")
	_turn_bar.sync(view)
	if view.stage == "over":
		var ready := PackedStringArray()
		var waiting := PackedStringArray()
		for id in range(1, int(view.capacity) + 1):
			var seat: Dictionary = view.seats.get(id, {})
			if seat.get("online", false) and not seat.ai:
				if seat.get("return_ready", false):
					ready.append(str(id))
				else:
					waiting.append(str(id))
		battle.coop_return_confirmed = mine.get("return_ready", false)
		battle.coop_return_caption = "确认回到原房间"
		if battle.coop_return_confirmed:
			battle.coop_return_caption = "已确认 · 等待席 %s" % "、".join(waiting)
		elif not ready.is_empty():
			battle.coop_return_caption = "席 %s 已确认 · 确认回大厅" % "、".join(ready)
	var new_turn: bool = created or view.get("turn_id") != prior.get("turn_id") or view.get("current_slot") != prior.get("current_slot")
	if new_turn or snapshot != prior.get("battle") or vote != prior.get("longspring_vote", {}) or view.seats != prior.get("seats") or view.stage != prior.get("stage") or view.get("can_stop_auto") != prior.get("can_stop_auto"):
		if new_turn:
			battle.hand_box.cancel_grab()
		if not created:
			BattleView.apply(battle.game, snapshot, may_play)
		battle.longspring_vote = vote
		battle.apply_coop_controls(may_play, may_deploy, _seat_progress(view) if view.stage == "setup" else "",
			settling, snapshot.get("may_stuck_pass", true), mine.get("ended", false))
		battle.set_coop_teammate(snapshot.get("teammate_actor", ""), snapshot.get("teammate_name", ""))
	if is_instance_valid(battle.danmaku_band):
		_danmaku.attach_entry(battle.danmaku_space, lan.send_danmaku, battle.danmaku_band, false, battle.performance)
	for event in _played_events:
		battle.game.presentation.emit(event)
	_played_events.clear()
	_report_presentation()

func _process(_delta: float) -> void:
	_report_presentation()

func _report_presentation() -> void:
	if not is_instance_valid(battle) or _last_view.get("stage") not in ["planning", "settlement"] or _last_view.get("current_slot", 0) != lan.slot:
		_reported_turn = -1
		return
	var turn := int(_last_view.turn_id)
	var blocked := battle.coop_presentation_blocked()
	if turn != _reported_turn or blocked != _reported_blocked:
		_reported_turn = turn
		_reported_blocked = blocked
		lan.report_presentation(blocked)

func _stop_auto() -> void:
	if _last_view.get("can_stop_auto", false):
		lan.send("stop_auto")

func _show_round_draws() -> void:
	var lines := PackedStringArray()
	for id in _last_view.round_draws:
		var count: Dictionary = _last_view.round_draws[id]
		lines.append("席位 %d · %s　基础 %d 张，额外 %d 张" % [id, _last_view.seats[id].name, count.base, count.extra])
	battle._open_map_info("第 %d 轮发牌" % _last_view.round, "\n".join(lines))

func _battle_input(intent: Dictionary) -> void:
	if not is_instance_valid(battle) or not battle.accepts_coop_action(intent.method):
		return
	match intent.method:
		"longspring_vote":
			lan.send("longspring_vote", intent.args)
		"begin_setup":
			if _last_view.get("stage") == "setup" and not _last_view.seats[lan.slot].get("deployed", false):
				var definitions: Array = intent.args.char_keys.map(func(key): return battle.game.char_by_key[key].def_key)
				lan.send("deploy", {"keys":definitions})
		"leave_battle":
			App.goto("menu")
		"restart_battle":
			lan.send("return_to_lobby")
		_:
			lan.send("battle_input", {"method":intent.method, "args":intent.args,
				"choice_revision":_last_view.get("choice_revision", 0)})

func _seat_progress(view: Dictionary) -> String:
	var people := PackedStringArray()
	var slots: Array = view.seats.keys()
	slots.sort()
	for id in slots:
		var seat: Dictionary = view.seats[id]
		var activity := "在线" if seat.online else "等待重连"
		if seat.online:
			if view.stage == "setup":
				activity = "首发已确认" if seat.get("deployed", false) else "选择首发中"
			else:
				activity = "编队已确认" if seat.get("roster_ready", false) or seat.ai else "选择编队中"
		people.append("%d %s · %s%s" % [id,seat.name,"AI · " if seat.ai else "",activity])
	return "  /  ".join(people)

func _fit_seat_columns() -> void:
	var compact := App.touch_ui() or get_window().size.x < 1100
	_seat_grid.columns = mini(maxi(1, _seat_grid.get_child_count()), 2 if compact else 4)

func _render_seats(view: Dictionary) -> void:
	_clear(_seat_grid)
	for id in range(1, int(view.capacity) + 1):
		var seat: Dictionary = view.seats.get(id, {})
		var mine := id == lan.slot
		var ready := bool(seat.get("ai", false)) or bool(seat.get("roster_ready", false))
		var card := _box(_seat_grid)
		var title := App.make_label("席 %d　%s" % [id, seat.get("name", "空席")], 17, App.GOLD if mine else App.TEXT)
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.tooltip_text = title.text
		card.add_child(title)
		var state := "可加入"
		if not seat.is_empty():
			var role := "AI" if seat.ai else ("本人" if mine else "玩家")
			if not seat.online:
				state = role + " · 等待重连"
			elif mine and lan.is_host and not ready:
				state = "本人 · 开局时确认"
			else:
				state = role + (" · 编队已确认" if ready else " · 选择编队中")
		_label(card, state, 14, App.CYAN if ready else App.DIM)
	_fit_seat_columns()

func _render_lobby(view: Dictionary) -> void:
	var level := level_pick.get_selected_id() if is_instance_valid(level_pick) else 1
	var difficulty := difficulty_pick.selected if is_instance_valid(difficulty_pick) else 0
	_clear(_setup_panel)
	_render_seats(view)
	if not lan.is_host:
		_lobby_start_button.hide()
		_render_roster()
		return
	_lobby_start_button.show()
	var ips := PackedStringArray()
	if lan.address == "0.0.0.0":
		for network in Lan.interfaces().slice(1):
			ips.append(network.ip)
	elif not lan.address.begins_with("127."):
		ips.append(lan.address)
	if not ips.is_empty():
		var addresses := HBoxContainer.new()
		_setup_panel.add_child(addresses)
		addresses.add_theme_constant_override("separation", 8)
		addresses.add_child(App.make_label("来宾连接地址", 15))
		var copy_address := _choices(Array(ips))
		copy_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		addresses.add_child(copy_address)
		addresses.add_child(_button("复制所选地址", func(): DisplayServer.clipboard_set(ips[copy_address.selected])))
	else:
		_label(_setup_panel, "没有可公布的局域网地址。")
	level_pick = _choices([])
	for level_id in Game.COOP_LEVELS:
		level_pick.add_item(GameData.DATA.LEVELS[str(level_id)].name, level_id)
	level_pick.select(level_pick.get_item_index(level))
	difficulty_pick = _choices(["简单", "普通", "困难"])
	difficulty_pick.select(difficulty)
	_field(_setup_panel, "关卡", level_pick)
	_field(_setup_panel, "难度", difficulty_pick)
	_render_roster()

func _render_roster() -> void:
	roster_pick = _choices(["默认合作编队"])
	roster_pick.set_item_metadata(0, {"id": "", "keys": Session.Rules.DEFAULT_ROSTER})
	var squads := Profiles.store.squads(_profile_id)
	var unlocked := Profiles.store.unlocked_operators(_profile_id)
	for id in squads:
		var saved: Dictionary = squads[id]
		var index := roster_pick.item_count
		roster_pick.add_item(saved["name"] if SquadRules.valid(saved["keys"], unlocked) else "%s（不可用）" % saved["name"])
		roster_pick.set_item_metadata(index, {"id": id, "keys": saved["keys"]})
		if id == _roster_id:
			roster_pick.select(index)
	roster_pick.add_item("手动编队")
	roster_pick.set_item_metadata(roster_pick.item_count - 1, {"id":"manual"})
	if _roster_id == "manual":
		roster_pick.select(roster_pick.item_count - 1)
	_roster_id = roster_pick.get_selected_metadata().id
	_field(_setup_panel, "本席携带名单", roster_pick)
	_roster_summary = _label(_setup_panel, "", 19)
	_roster_preview = VBoxContainer.new()
	_setup_panel.add_child(_roster_preview)
	roster_pick.item_selected.connect(func(_i):
		_roster_id = roster_pick.get_selected_metadata().id
		_show_manual_picker()
		_update_lobby_controls())
	_manual_picker = null
	_show_manual_picker()
	_update_lobby_controls()

func _chosen_roster() -> Array:
	return _manual_keys if _roster_id == "manual" else roster_pick.get_selected_metadata().keys

func _show_manual_picker() -> void:
	if _roster_id == "manual" and not is_instance_valid(_manual_picker):
		_manual_picker = SquadPicker.new()
		_setup_panel.add_child(_manual_picker)
		_manual_picker.custom_minimum_size.y = 400
		_manual_picker.build(_manual_keys, [], Profiles.store, _profile_id)
		_manual_picker.updated.connect(func():
			_manual_keys = _manual_picker.picked.duplicate()
			_update_lobby_controls())
	if is_instance_valid(_manual_picker):
		_manual_picker.visible = _roster_id == "manual"

func _update_lobby_controls() -> void:
	if not is_instance_valid(roster_pick) or _last_view.get("stage") != "lobby":
		return
	var review := SquadRules.inspect_roster(_chosen_roster(), Profiles.store.unlocked_operators(_profile_id))
	var valid: bool = review.error.is_empty()
	_roster_summary.visible = _roster_id != "manual"
	_roster_preview.visible = _roster_summary.visible
	_clear(_roster_preview)
	if _roster_summary.visible:
		_roster_preview.add_child(SquadView.slots(_chosen_roster(), review))
		_roster_summary.text = SquadRules.suit_summary(review.counts)
		if not valid:
			_roster_summary.text += "\n编队需修复 · " + String(review.error)
	_roster_confirm.disabled = not valid
	var waiting := PackedStringArray()
	for id in _last_view.seats:
		var seat: Dictionary = _last_view.seats[id]
		if id != lan.slot and not seat.ai and not seat.get("roster_ready", false):
			waiting.append(str(id))
	waiting.sort()
	_lobby_start_button.disabled = _start_in_flight or not valid or not waiting.is_empty() or not lan.is_host
	if not valid:
		_lobby_waiting_label.text = "本席编队：" + String(review.error)
	elif not lan.is_host:
		_lobby_waiting_label.text = "等待房主开始游戏" if _last_view.seats[lan.slot].get("roster_ready", false) else "请确认本席编队"
	elif not waiting.is_empty():
		_lobby_waiting_label.text = "等待席位 %s 确认编队" % "、".join(waiting)
	else:
		_lobby_waiting_label.text = "正在开局" if _start_in_flight else "可开始游戏 · %d 席入场" % _last_view.seats.size()

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
