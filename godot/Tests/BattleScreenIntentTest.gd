extends SceneTree
## Run with --path godot --script res://Tests/BattleScreenIntentTest.gd.
const BattleView := preload("res://Scripts/CoopBattleView.gd")
const Rules := preload("res://Scripts/CoopRules.gd")

var viewport: SubViewport
var host_ui: Control
var screen: Control
var model: Game
var intents: Array[Dictionary] = []
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)

func _capture(intent: Dictionary) -> void:
	intents.append(intent)

func _frames() -> void:
	for frame in 4:
		await process_frame

func _mount(args: Dictionary) -> void:
	var script: Script = load("res://Scripts/BattleScreen.gd")
	screen = script.new()
	host_ui.add_child(screen)
	screen.setup(host_ui, args)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.banner_layer.hide()
	await _frames()

func _state() -> PackedByteArray:
	return var_to_bytes([model.phase, model.round, model.core_hp, model.hand, model.discard,
		model.draw_deck, model.upg_deck, model.chars, model.enemies, model.rooms,
		model.relics, model.pending, model.modal, model.pending_upgrades, model.logs])

func _expect(method: String, args: Dictionary, gesture: Callable) -> void:
	var before := _state()
	intents.clear()
	gesture.call()
	await _frames()
	var expected := {"method": method, "args": args}
	_check(intents == [expected], "%s envelope, got %s" % [method, str(intents)])
	if intents.size() == 1:
		_check(bytes_to_var(var_to_bytes(intents[0])) == expected, "%s supports Variants on the wire" % method)
	_check(_state() == before, "%s waits for the authority before changing state" % method)

func _move(point: Vector2, dragging: bool = false) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = point
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if dragging else 0
	viewport.push_input(ev, true)

func _mouse(point: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = point
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	viewport.push_input(ev, true)

func _click(point: Vector2) -> void:
	_move(point)
	_mouse(point, true)
	_mouse(point, false)

func _tap(control: Control) -> void:
	if control == null:
		_check(false, "tap target is present")
		return
	_click(control.get_global_rect().get_center())

func _card_point(index: int) -> Vector2:
	var fan: Control = screen.hand_box
	return fan.get_global_transform() * (fan.get("_slots")[index] * Vector2(24, 72))

func _drag_card(index: int) -> void:
	var start := _card_point(index)
	var finish := Vector2(start.x, screen.hand_layer.get_global_rect().position.y - 36.0)
	_move(start)
	_mouse(start, true)
	_move(finish, true)
	_mouse(finish, false)

func _escape() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	viewport.push_input(ev, true)

func _button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child in node.get_children():
		var found := _button(child, caption)
		if found != null:
			return found
	return null

func _task_tile(node: Node) -> Control:
	if node is PanelContainer and node.tooltip_text in ["右击查看详情", "点击详情查看需求与奖励"]:
		return node
	for child in node.get_children():
		var found := _task_tile(child)
		if found != null:
			return found
	return null

func _prepare(phase: String, pending = null, modal = null) -> void:
	model.phase = phase
	model.pending = pending
	model.modal = modal
	model.changed.emit()
	await _frames()

func _test_battle_inputs() -> void:
	model.set_level(0)
	model.begin_setup(["fang", "melan"])
	model.hand = [{"id": 510, "rank": 2, "suit": "H"}, {"id": 511, "rank": 3, "suit": "H"}]
	model.discard = [{"id": 500, "rank": 2, "suit": "H"}]
	var fang: Dictionary = model.char_by_key["fang"]
	var enemy: Dictionary = model.spawn_enemy("slug", {"y": 1, "x": 2})
	var before := _state()
	await _mount({"game": model, "action_sink": _capture, "level": 2, "demo": true,
		"rounds": 2, "official_run": true, "wheel": true, "upgrade": true})
	_check(is_same(screen.game, model) and _state() == before and screen.settlement == null,
		"setup uses the injected Game without solo initialization or settlement")

	await _expect("play_card", {"card_id": 510, "use_as_club": false}, func(): _click(_card_point(0)))
	await _expect("play_card", {"card_id": 511, "use_as_club": false}, _drag_card.bind(1))
	await _expect("end_play_phase", {}, _tap.bind(screen.end_btn))

	await _prepare("dispatch", {"type": "action", "char": fang})
	await _expect("do_action", {"kind": "move", "extra": {}}, _tap.bind(_button(screen.action_bar, "移行")))
	var dest := {"y": 1, "x": 2}
	await _prepare("dispatch", {"type": "moveTarget", "char": fang, "targets": [dest]})
	await _expect("choose_move_target", dest, _tap.bind(screen.board.find_child("Room_1_2", true, false)))
	await _expect("cancel", {}, _escape)

	await _prepare("dispatch", {"type": "attackTarget", "char": fang, "targets": [enemy]})
	var uid := int(enemy["uid"])
	await _expect("choose_attack_target", {"enemy_uid": uid}, _tap.bind(screen.unit_nodes["e:" + str(uid)]))
	await _prepare("dispatch", {"type": "attackMulti", "char": fang, "targets": [enemy], "picked": [uid]})
	await _expect("confirm_multi_attack", {}, _tap.bind(_button(screen.action_bar, "确认攻击")))
	await _prepare("dispatch", {"type": "enginePlace", "char": fang, "targets": [dest]})
	await _expect("choose_engine_cell", dest, _tap.bind(screen.board.find_child("Room_1_2", true, false)))
	await _prepare("dispatch", {"type": "shieldPick", "char": fang, "amount": 2})
	await _expect("choose_shield_char", {"char_key": "melan"}, _tap.bind(screen.unit_nodes["c:melan"]))

	var room: Dictionary = model.room_of(fang["pos"])
	var task: Dictionary = room["tasks"][0]
	var task_id := String(task["id"])
	await _prepare("dispatch", {"type": "occupyTarget", "char": fang, "tasks": [task]})
	var tile: Control = screen.board.find_child("Room_%d_%d" % [room["y"], room["x"]], true, false)
	await _expect("choose_occupy_task", {"task_id": task_id}, _tap.bind(_task_tile(tile)))
	var remote := {"type": "remoteOccupy", "char": fang, "rooms": model.rooms,
		"origin": fang["pos"], "targets": [{"pos": fang["pos"], "task": task}]}
	await _prepare("dispatch", remote)
	tile = screen.board.find_child("Room_%d_%d" % [room["y"], room["x"]], true, false)
	await _expect("choose_remote_occupy", {"y": room["y"], "x": room["x"], "task_id": task_id},
		_tap.bind(_task_tile(tile)))

	await _prepare("play", {"type": "wildPick", "char": fang})
	await _expect("pick_wild_card", {"card_id": 510}, func(): _click(_card_point(0)))
	await _prepare("play", {"type": "cameraDiscard", "char": fang})
	await _expect("pick_camera_discard", {"card_id": 511}, func(): _click(_card_point(1)))
	await _prepare("discard")
	await _expect("discard_card", {"card_id": 510}, func(): _click(_card_point(0)))
	model.discard = [{"id": 500, "rank": 6, "suit": "S"}]
	await _prepare("play")
	_check(_label_texts(screen.action_bar).has("首张为 ♥2，弃置后结束本席出牌"), "idle guest reads first card")
	model.hand.reverse()
	await _prepare("play")
	_check(_label_texts(screen.action_bar).has("首张为 ♥3，弃置后结束本席出牌"), "hint follows hand order on snapshot")
	await _expect("stuck_pass", {"card_id": 510}, func(): _click(_card_point(1)))
	model.hand.reverse()
	await _prepare("play")
	await _expect("stuck_pass", {"card_id": 510}, _tap.bind(_button(screen.action_bar, "弃首张并结束本席出牌")))

	fang["upgrade"].assign([Game.make_card({"r": 3}), Game.make_card({"r": 3})])
	model.refresh_char(fang)
	await _prepare("play")
	_tap(screen.unit_nodes["c:fang"])
	await _frames()
	var command := _button(screen.unit_layer, "发动统领")
	_check(command != null and not command.disabled, "usable command in unit details")
	if command != null:
		screen.inspector_scroll.ensure_control_visible(command)
		await _frames()
		await _expect("use_command", {"char_key": "fang", "ability_key": "a1"}, _tap.bind(command))
	_check(not screen.unit_layer.visible, "command allows subsequent target clicks")

	await _prepare("play", null, {"type": "pickAll", "kind": "char", "choices": ["kroos"]})
	await _expect("cancel_modal", {}, _escape)
	await _expect("cancel_modal", {}, _tap.bind(_button(screen.modal_layer, "放弃 ✕")))
	model.relics.append(model.make_relic(model._relic_def("r20")))
	model.pending_upgrades = [{"card": {"id": 810, "rank": 2, "suit": "S"}, "assigned": null}]
	await _prepare("play", null, {"type": "upgrade"})
	var upgrade := _button(screen.modal_layer, "全部分配给随机角色")
	var upgrade_scroll := upgrade.find_parent("*Scroll*") as ScrollContainer
	if upgrade_scroll:
		upgrade_scroll.ensure_control_visible(upgrade)
		await _frames()
	await _expect("auto_assign_upgrades", {"card_id": 810}, _tap.bind(upgrade))
	var panel: Control = upgrade.get_parent().get_parent()
	var char_choices: Control = panel.get_child(2)
	var relic_choices: Control = panel.get_child(4)
	if upgrade_scroll:
		upgrade_scroll.ensure_control_visible(char_choices.get_child(0))
		await _frames()
	var upgrade_key: String = model.upgrade_targets()[0]["key"]
	await _expect("assign_upgrade", {"card_id": 810, "char_key": upgrade_key}, _tap.bind(char_choices.get_child(0)))
	await _expect("assign_upgrade_to_relic", {"card_id": 810, "relic_key": "r20"}, _tap.bind(relic_choices.get_child(0)))
	model.pending_upgrades.clear()
	await _prepare("play")

	# An authority update drives the renderer, including a replaced hand.
	model.hand.pop_front()
	model.changed.emit()
	await _frames()
	_check(screen.hand_box.get_child_count() == 1, "the next snapshot updates the rendered hand")
	await _prepare("enemy")
	before = _state()
	await create_timer(0.65).timeout
	_check(_state() == before and not screen.enemy_running, "external enemy phase never advances locally")

func _test_personal_turn_controls() -> void:
	var fang: Dictionary = model.char_by_key["fang"]
	model.hand = [{"id": 612, "rank": 4, "suit": "S"}, {"id": 613, "rank": 5, "suit": "C"}]
	model.discard = [{"id": 601, "rank": 6, "suit": "S", "usedAs": "C"}]
	await _prepare("dispatch", {"type": "action", "char": fang})
	var root_node = screen.root_box
	var before := _state()
	screen.apply_coop_controls(true, false)
	await _frames()
	var displayed_pile: Control = screen.piles_box.get_child(1)
	var face = displayed_pile.get_child(0).get_child(0)
	_check(face.card["id"] == 601 and face.card["suit"] == "C" and displayed_pile.get_child(1).text == "弃牌堆 1",
		"public discard top shows the effective suit and actual pile count")
	_check(_state() == before and screen.root_box == root_node, "controls refresh the same screen and leave the Game intact")
	intents.clear()
	_click(_card_point(1))
	screen.end_btn.pressed.emit()
	_check(intents.is_empty() and screen.end_btn.disabled, "pending action prevents another play and ending the turn")
	await _expect("do_action", {"kind":"skip", "extra":{}}, _tap.bind(_button(screen.action_bar, "待机")))
	await _prepare("play")
	await _expect("play_card", {"card_id": 613, "use_as_club": false}, _drag_card.bind(1))
	intents.clear()
	_click(_card_point(0))
	_check(intents.is_empty(), "only the effective suit or matching rank can follow")
	screen.apply_coop_controls(false, false)
	await _frames()
	intents.clear()
	_click(_card_point(1))
	screen.end_btn.pressed.emit()
	_check(intents.is_empty() and screen.end_btn.disabled and screen.hand_box.get_child_count() == 2,
		"ended seat still sees both cards, with no play or end intent")
	await _prepare("discard")
	_click(_card_point(0))
	_check(intents.is_empty() and not screen.hand_box._interactive, "observer cannot discard")
	await _prepare("dispatch", {"type": "action", "char": fang})
	_escape()
	_check(intents.is_empty() and _button(screen.action_bar, "待机") == null, "observer has no dispatch or cancel action")
	await _prepare("play")
	model.discard.clear()
	screen.apply_coop_controls(true, false)
	await _frames()
	await _expect("play_card", {"card_id": 612, "use_as_club": false}, func(): _click(_card_point(0)))

func _test_fixed_teammate_locator() -> void:
	var fang: Dictionary = model.char_by_key["fang"]
	await _prepare("dispatch", {"type": "action", "char": fang})
	_check(screen.map_roster == null, "fixed battle has no extra dock before a teammate is supplied")
	screen.set_coop_teammate("fang", "队友乙")
	await _frames()
	var locator: Button = screen.map_roster.get_node_or_null("LocateTeammate")
	_check(locator != null and locator.text.is_empty() and locator.tooltip_text.contains("队友乙 · 芬")
		and locator.accessibility_name == locator.tooltip_text and screen.map_roster.get_child_count() == 1,
		"fixed board dock has only the current teammate's actor")
	var before := _state()
	intents.clear()
	_tap(locator)
	var cell := Vector2i(fang["pos"]["x"], fang["pos"]["y"])
	_check(screen._fx_rooms[cell].has_node("MapLocateOutline") and screen.unit_nodes["c:fang"].has_node("MapLocateOutline"),
		"fixed locator highlights the room and its actor")
	_check(intents.is_empty() and _state() == before and screen.selected == null,
		"fixed locator cannot submit a pending target or open an inspector")
	screen.set_coop_teammate("fang", "队友甲")
	_check(locator == screen.map_roster.get_node("LocateTeammate") and locator.accessibility_name.contains("队友甲 · 芬"),
		"the same actor can be controlled by a different seat")
	screen.set_coop_teammate("", "")
	_check(screen.map_roster.get_child_count() == 0 and not screen.map_roster.is_visible_in_tree(),
		"the fixed dock hides when no teammate is acting")

func _test_deployment_and_settlement() -> void:
	model = Game.new()
	model.set_level(0)
	var receipt_model = load("res://Scripts/RunSettlement.gd").new(null, false)
	await _mount({"game": model, "action_sink": _capture, "settlement": receipt_model})
	_check(screen.settlement == receipt_model, "host receipt model is injected")
	screen.apply_coop_controls(false, false)
	await _frames()
	var go := _button(screen.modal_layer, "开始挑战")
	var cards: Control = go.get_parent().get_parent().get_child(2)
	intents.clear()
	_tap(cards.get_child(0))
	_tap(cards.get_child(1))
	go.pressed.emit()
	_check(intents.is_empty() and go.disabled and screen.setup_picked.is_empty()
		and cards.get_child_count() == model.setup_choices.size(), "guest can view standard deployment candidates but cannot choose")
	screen.apply_coop_controls(false, true)
	await _frames()
	go = _button(screen.modal_layer, "开始挑战")
	cards = go.get_parent().get_parent().get_child(2)
	_tap(cards.get_child(0))
	await _frames()
	go = _button(screen.modal_layer, "开始挑战")
	cards = go.get_parent().get_parent().get_child(2)
	_tap(cards.get_child(1))
	await _frames()
	await _expect("begin_setup", {"char_keys": [model.setup_choices[0]["key"], model.setup_choices[1]["key"]]},
		_tap.bind(_button(screen.modal_layer, "开始挑战")))
	receipt_model.finish(20, true)
	model.level_won = true
	await _prepare("over")
	_check(screen.modal_layer.find_child("SettlementStamp", true, false) != null, "host receipt appears after the supplied settlement is finished")

func _test_focus_and_missing_sink() -> void:
	model = Game.new()
	model.set_level(2, 41)
	model.begin_setup(["melan", "kroos"])
	model.hand = [{"id": 52, "rank": 2, "suit": "H"}]
	model.discard.clear()
	await _mount({"game": model})
	var before := _state()
	intents.clear()
	_click(_card_point(0))
	_tap(screen.end_btn)
	var map: Control = screen.map_view
	map.fit_board()
	var position: Dictionary = model.char_by_key["melan"]["pos"]
	screen.focus_character("missing")
	screen.action_sink = _capture
	var initial_count: int = screen.map_roster.get_child_count()
	screen.set_coop_teammate("melan", "队友甲")
	await _frames()
	var teammate: Button = screen.map_roster.get_node_or_null("LocateTeammate")
	var regular: Button = screen.map_roster.get_node("Locate_melan")
	_check(teammate != null and teammate.text.is_empty() and regular.text.is_empty() and teammate.accessibility_name.contains("队友甲 · 玫兰莎")
		and teammate.icon != null and teammate.icon == regular.icon and teammate.size == Vector2(64, 64) and regular.size == teammate.size
		and screen.map_roster.get_child_count() == initial_count + 1, "continuous map adds one matching teammate locator")
	_tap(teammate)
	var rect: Rect2 = map.get("_rects")[Vector2i(position["x"], position["y"])]
	var world: Rect2 = map.world.get_global_rect()
	var clip := map.get_global_rect()
	_check(clip.has_point(map.world.get_global_transform() * rect.get_center()) and map.zoom_factor >= 0.94
		and (world.size.x < clip.size.x or (world.position.x <= clip.position.x + 1 and world.end.x >= clip.end.x - 1)), "teammate focus in view without lost columns")
	_check(intents.is_empty() and _state() == before, "focus and missing action sink leave model untouched")
	var focus: Vector2 = map.center
	var zoom: float = map.zoom_factor
	model.rooms = model.rooms.duplicate(true)
	model.rooms[0]["name"] = "快照更新"
	model.changed.emit()
	await _frames()
	_check(map.center.is_equal_approx(focus) and is_equal_approx(map.zoom_factor, zoom),
		"refreshing room data keeps the cooperative camera position and zoom")
	screen._open_unit_details("char", model.char_by_key["melan"])
	var refreshed: Dictionary = model.char_by_key["melan"].duplicate(true)
	refreshed["shield"] = 7
	model.chars[model.chars.find(model.char_by_key["melan"])] = refreshed
	model.char_by_key["melan"] = refreshed
	model.changed.emit()
	await _frames()
	_check(screen.unit_layer.visible and screen.selected.ref.shield == 7,
		"the open unit inspector follows a refreshed unit instance")
	screen.close_info_overlay()
	screen.set_coop_teammate("", "")
	_check(screen.map_roster.get_child_count() == initial_count, "normal continuous locators remain when clearing teammate")

func _test_independent_seats() -> void:
	var authority := Game.new()
	var roster := preload("res://Tests/CognitionFixture.gd").HISTORICAL_ROSTER
	authority.setup_coop(1, 712, "normal", 2, roster)
	for seat in [1, 2]:
		_check(authority.deploy_coop_team(seat, roster, ["platinum", "fang"]), "same definitions can deploy for seat %d" % seat)
	var first: Dictionary = authority.team_char("platinum", 1)
	var second: Dictionary = authority.team_char("platinum", 2)
	first.pos = second.pos.duplicate()
	authority.set_coop_team(1)
	authority.relics.append(authority.make_relic(authority._relic_def("r20")))
	authority.phase = "dispatch"
	var dest: Dictionary = authority.coop_spawn(2)
	authority.pending = {"kind":"coopTeleport", "char":first, "targets":[{"floor":dest.y, "col":dest.x}]}
	var reward := {"card":{"id":811, "rank":4, "suit":"S"}, "assigned":null}
	authority.coop_rewards[2] = [reward]
	var host := BattleView.capture(authority, [], {}, true, false, 1)
	var guest := BattleView.capture(authority, [], {}, false, true, 2)
	_check(host.pending != null and host.pending_upgrades.is_empty() and guest.pending == null and guest.pending_upgrades == [reward],
		"recipient sees only their reward even after ending and while the other seat owns the active card")
	_check(guest.relics.is_empty() and host.relics.size() == 1 and guest.chars.all(func(c): return c.seat == 2 or c.on_field),
		"each seat receives its own inventory and bench")
	model = Game.new()
	BattleView.apply(model, guest)
	await _mount({"game":model, "your_slot":2, "action_sink":_capture})
	screen.apply_coop_controls(false, false)
	await _frames()
	var own: Control = screen.unit_nodes["c:" + second.key]
	var other: Control = screen.unit_nodes["c:" + first.key]
	_check(own != other and own.get_child(0).texture != null and own.get_child(0).texture == other.get_child(0).texture,
		"both Platinum instances render distinct portraits from the same definition")
	_check(own.get_theme_stylebox("panel").border_color == Color("409aff") and other.get_theme_stylebox("panel").border_color != Color("409aff"),
		"only the viewer's instance has the blue frame")
	screen.set_coop_teammate(first.key, "甲")
	_check(screen.map_roster.has_node("LocateTeammate") and screen._teammate_actor_key == first.key, "teammate locator retains the instance ID")
	_check(not screen.modal_layer.visible, "unclaimed rewards wait while another seat acts")
	model.level_won = true
	screen.apply_coop_controls(true, false, "", true)
	await _frames()
	var auto := _button(screen.modal_layer, "全部分配给随机角色")
	var targets: Control = auto.get_parent().get_parent().get_child(2)
	_check(targets.get_child_count() == 2 and screen.end_btn.disabled, "ended recipient sees only their two upgrade targets")
	await _expect("assign_upgrade", {"char_key":model.upgrade_targets()[0].key, "card_id":811}, _tap.bind(targets.get_child(0)))
	authority.coop_rewards[2] = []
	BattleView.apply(model, BattleView.capture(authority, [], {}, false, true, 2))
	screen.apply_coop_controls(false, false)
	await _frames()
	screen.map_view.center_on(Vector2i(dest.x, dest.y))
	await _frames()
	await _select_instance(second.key)
	await _select_instance(first.key)
	screen.queue_free()
	await _frames()
	model = Game.new()
	BattleView.apply(model, host)
	await _mount({"game":model, "your_slot":1, "action_sink":_capture})
	var spawn_room: Dictionary = model.room_of(dest)
	var wake: Dictionary = spawn_room.tasks.filter(func(t): return t.get("infinite", false))[0]
	for state in [[0,0], [0,1], [1,0], [1,1], [2,1]]:
		wake.completed = state[0]
		wake.progress = state[1]
		model.changed.emit()
		await _frames()
		var tile := screen.board.find_child("Room_%d_%d" % [dest.y,dest.x], true, false) as Control
		var labels := _label_texts(tile)
		var cycle: Label = tile.find_children("*", "Label", true, false).filter(func(n): return n.text.begins_with("可重复"))[0]
		var progress: Label = cycle.get_parent().get_child(1)
		_check(progress.text == "%d / 2" % state[1] and absf(cycle.global_position.y - progress.global_position.y) < 1
			and cycle.get_global_rect().end.x <= progress.global_position.x and cycle.get_theme_font_size("font_size") == progress.get_theme_font_size("font_size"), "cycle and progress share a readable line")
		_check(labels.has("可重复 · 第 %d 次" % (state[0] + 1)) and labels.has("%d / 2" % state[1])
			and labels.has("剩 2 / 2 次") and labels.count("剩 2 / 2 次") == 1
			and labels.filter(func(t): return t.begins_with("剩 ")).size() == 1, "wake cycle and finite module on same tile %s" % [state])
	var cell := Vector2i(dest.x, dest.y)
	screen.map_view.center_on(cell)
	await _frames()
	_check(screen._target_cells().keys() == [model.pos_name(dest)], "module projects floor/col to one highlighted map target")
	await _expect("choose_coop_teleport", dest, _tap.bind(screen.board.find_child("Room_%d_%d" % [dest.y,dest.x], true, false)))
	await _expect("cancel", {}, _tap.bind(_button(screen.action_bar, "取消")))
	await _expect("cancel", {}, _escape)
	for room in model.rooms:
		for task in room.tasks:
			if task.get("coop_kind") == "contribution":
				task.contributors = [2]
				task.progress = 1
				screen._open_task_detail(room, task)
				var details := ""
				for label in screen.task_detail_layer.find_children("*", "RichTextLabel", true, false):
					details += label.text
				_check(details.contains("席位 2") and details.contains("1 / %d" % task.need) and details.contains("%d 张升级牌" % task.reward.n), "task detail lists actual contributors, progress and per-seat reward")
				screen.close_task_detail()
				return
	_check(false, "two-seat board contains a contribution task")

func _select_instance(key: String) -> void:
	_tap(screen.unit_nodes["c:" + key])
	await _frames()
	_check(screen.unit_layer.visible and screen.selected.ref.key == key, "map selects the tapped instance at the shared location: " + key)
	screen.close_info_overlay()

func _label_texts(node: Control) -> Array:
	return node.find_children("*", "Label", true, false).map(func(label): return label.text)

func _run() -> void:
	root.get_node("Sfx").enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(1600, 920)
	root.add_child(viewport)
	viewport.notify_mouse_entered()
	host_ui = Control.new()
	viewport.add_child(host_ui)
	host_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	model = Game.new()
	await _test_battle_inputs()
	await _test_personal_turn_controls()
	await _test_fixed_teammate_locator()
	screen.queue_free()
	await _frames()
	await _test_deployment_and_settlement()
	screen.queue_free()
	await _frames()
	await _test_focus_and_missing_sink()
	screen.queue_free()
	await _frames()
	await _test_independent_seats()
	screen.queue_free()
	await _frames()
	await _mount({"level": 0, "demo": true, "action_sink": _capture})
	var solo: Game = screen.game
	screen.set_coop_teammate("melan", "队友甲")
	_check(screen.map_roster == null, "solo fixed battle retains its original layout")
	solo.hand = [{"id": 7, "rank": 2, "suit": "H"}]
	solo.discard.clear()
	solo.changed.emit()
	await _frames()
	intents.clear()
	_click(_card_point(0))
	_check(solo.hand.is_empty() and not solo.discard.is_empty() and solo.discard.back()["id"] == 7
		and intents.is_empty(), "solo still plays through the original Game")
	solo.phase = "play"
	solo.pending = null
	solo.hand = [{"id":8,"rank":4,"suit":"C"}, {"id":9,"rank":5,"suit":"D"}]
	solo.changed.emit()
	await _frames()
	_check(_label_texts(screen.action_bar).has("首张为 ♣4，弃置后结束出牌阶段"), "solo pass identifies first card")
	_tap(_button(screen.action_bar, "弃首张并结束出牌"))
	await _frames()
	_check(solo.logs.any(func(e): return e.text.contains("弃置 ♣4 并结束出牌阶段")), "solo button discards the displayed card")
	viewport.queue_free()
	root.get_node("Sfx").clear_operator_voice_queue()
	await _frames()
	print("BattleScreen intents: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)
