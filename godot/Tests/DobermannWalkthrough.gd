extends SceneTree
## Drives Main with input events. No direct combat commands or stage setters.
## Run with --script res://Tests/DobermannWalkthrough.gd -- --evidence=<directory>
var main: Control
var battle: Control
var output := ""
var touch := false
var lose := false
var events: Array = []
var failed := false
var store
var original_profile: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _frames(count := 4) -> void:
	for i in count:
		await process_frame

func _must(condition: bool, label: String) -> bool:
	if not condition and not failed:
		failed = true
		printerr("FAIL ", label, " stage=", battle.stage() if is_instance_valid(battle) else "menu")
		await _shot("failure")
		quit(1)
	return condition

func _button(parent: Node, caption: String) -> Control:
	for b in parent.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.contains(caption):
			return b
	return null

func _click(point: Vector2) -> void:
	# Feed the OS input pipeline (including Godot's touch-to-mouse emulation).
	var pixel := root.get_final_transform() * point
	if not touch:
		var motion := InputEventMouseMotion.new()
		motion.position = pixel
		motion.global_position = pixel
		Input.parse_input_event(motion)
		await _frames(1)
	for down in [true, false]:
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.index = 0
			finger.position = pixel
			finger.pressed = down
			Input.parse_input_event(finger)
		else:
			var mouse := InputEventMouseButton.new()
			mouse.position = pixel
			mouse.global_position = pixel
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = down
			Input.parse_input_event(mouse)
		await _frames(2)
	await _frames()

func _tap(node: Control) -> void:
	if await _must(is_instance_valid(node), "clickable control exists"):
		print("tap ", node.name, " ", node.get_global_rect().get_center())
		await _click(node.get_global_rect().get_center())

func _card(index: int) -> void:
	var fan: Control = battle.hand_box
	await _click(fan.get_global_transform() * (fan._slots[index] * Vector2(25,72)))

func _probe_card(raised: int, label: String) -> bool:
	var fan: Control = battle.hand_box
	var point: Vector2 = root.get_final_transform() * (fan.get_global_transform() * (fan._slots[raised] * Vector2(25,72)))
	if touch:
		var press := InputEventScreenTouch.new()
		press.position = point
		press.pressed = true
		Input.parse_input_event(press)
	else:
		var hover := InputEventMouseMotion.new()
		hover.position = point
		hover.global_position = point
		Input.parse_input_event(hover)
	await _frames(8)
	var expected: Control = fan.card_at(0)
	var bounds: Rect2 = expected.get_global_transform() * Rect2(Vector2.ZERO, expected.size)
	var ordered: bool = fan.get_child(fan.get_child_count()-1) == fan.card_at(raised)
	var matched: bool = expected.card.id == battle.game.hand[0].id and battle._focus_target() == expected and battle.guide.target == expected
	if not await _must(ordered and fan._raised == raised and matched and battle.guide.highlight.is_equal_approx(bounds), "raised card and live blue frame " + label):
		return false
	print("CARD FRAME ", label, " id=", expected.card.id, " raised=", raised, " drawn_at=", expected.get_index(), " rect=", bounds)
	await _shot("03-frame-" + label)
	if touch:
		var release := InputEventScreenTouch.new()
		release.position = point
		release.canceled = true
		Input.parse_input_event(release)
		await _frames()
	return true

func _shot(label: String) -> void:
	if output == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(output.path_join(label + ".png"))
	if err != OK:
		printerr("Cannot save ", label)
		failed = true
		quit(1)

func _record(label: String) -> void:
	var g: Game = battle.game
	var row := {"input":label, "stage":battle.stage(), "round":g.round, "phase":g.phase,
		"core":g.core_hp, "top":Game.card_text(g.discard.back()), "hand":g.hand.map(Game.card_text),
		"position":g.pos_name(g.char_by_key.melan.pos), "hp":g.enemies[0].hp if g.enemies else 0,
		"task":g.rooms[1].tasks[0].completed, "slash":g.active(g.char_by_key.melan,"a4")}
	events.append(row)
	print(JSON.stringify(row))

func _opening_state() -> PackedByteArray:
	var g: Game = battle.game
	return var_to_bytes([g.phase, g.round, g.core_hp, g.hand, g.discard, g.draw_deck,
		g.upg_deck, g.char_by_key.melan.upgrade, g.char_by_key.melan.pos, g.rooms,
		g.enemies[0].hp, g.enemies[0].pos, g._rules_rng.state])

func _coach_clear(control: Control, label: String) -> bool:
	if not await _must(is_instance_valid(control) and control.is_visible_in_tree(), label + " is visible"):
		return false
	var coach: Rect2 = battle.guide.strip.get_global_rect()
	var bounds := control.get_global_rect()
	print("LAYOUT ", label, " coach=", coach, " control=", bounds)
	return await _must(not coach.intersects(bounds) and main.get_global_rect().encloses(coach), label + " clear of guide")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):
			output = arg.trim_prefix("--evidence=")
		if arg == "--touch-ui":
			touch = true
		if arg == "--lose":
			lose = true
	if output:
		DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1440, 648) if touch else Vector2i(1280, 736)
		await _frames(10)
	# Isolate the entire account store, even on a device with existing players.
	var profile_script = load("res://Scripts/ProfileStore.gd")
	store = profile_script.new(OS.get_temp_dir().path_join("dobermann-" + profile_script.new_id() + ".json"))
	root.get_node("Profiles").store = store
	var fresh: Dictionary = store.create("独立演练")
	if not await _must(fresh.ok, "new account"):
		return
	store.reload()
	if not await _must(store.active_id() == fresh.id, "fresh account persisted"):
		return
	original_profile = store.profile(store.active_id()).duplicate(true)
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _frames(12)
	await _tap(_button(main.current_screen, "开始挑战"))
	if main.current_name == "menu":
		await _tap(_button(main.current_screen, "开始挑战"))
	await _tap(_button(main.current_screen, "杜宾实战教学"))
	battle = main.current_screen
	if not await _must(battle.has_method("stage") and battle.stage() == "ally", "normal single-player entry"):
		return
	var first_hand: Array = battle.game.hand.duplicate(true)
	var opening := _opening_state()
	if not await _must(first_hand.map(Game.card_text) == ["♠3","♠4","♠5"] and Game.card_text(battle.game.discard.back()) == "♥3", "fixed opening hand and public top"):
		return
	_record("enter")
	if not await _must(battle.hand_box._glow_blocked and battle.hand_box.modulate.a < 0.5 and battle.end_btn.modulate.a < 0.5 and battle.end_btn.focus_mode == Control.FOCUS_NONE and not battle.hint_label.visible, "map focus precedes hand focus"):
		return
	await _shot("01-map")
	await _tap(battle.end_btn)
	await _card(0)
	if not await _must(battle.stage() == "ally" and battle.rejected == 2 and battle.game.hand == first_hand and battle.game.round == 1, "early end and card receive feedback"):
		return
	for name in ["ally","task","foe","core"]:
		if not await _must(battle.stage() == name, name):
			return
		await _tap(battle.guide.target)
		var overlay: Control = battle.task_detail_layer if name == "task" else (battle.map_info_layer if name == "core" else battle.unit_layer)
		if not await _must(overlay.visible, name + " opened"):
			return
		await _shot("02-" + name)
		await _tap(_button(overlay,"返回战场" if name == "core" else "关闭"))
		_record(name)
	if not await _probe_card(0, "target-raised") or not await _probe_card(1, "neighbor-raised"):
		return
	await _card(1)
	if not await _must(battle.stage() == "rank" and battle.game.hand == first_hand and battle.rejected == 3 and not battle.hand_box._glow_blocked, "wrong S4 retained"):
		return
	await _shot("03-wrong-card")
	_record("wrong S4")
	await _tap(_button(battle.guide, "规则速查"))
	if not await _must(not battle.is_visible_in_tree() and main.pause_screen.get_global_rect().encloses(main.get_global_rect()), "manual covers battle"):
		return
	await _tap(_button(main.pause_screen, "下一步"))
	if not await _must(main.pause_screen.idx == 1, "manual paged"):
		return
	await _shot("04-manual")
	await _tap(_button(main.pause_screen, "继续实战"))
	if not await _must(main.pause_screen == null and battle.is_visible_in_tree() and battle.stage() == "rank" and battle.game.hand == first_hand, "resume state"):
		return
	for name in ["rank","move","cell","suit","attack","hit","supply_card","occupy","claim","assign","armed","tactic","slash","front","end","enemy1","pass","enemy2"]:
		if not await _must(battle.stage() == name, name):
			return
		if name.begins_with("enemy"):
			for wait in 100:
				if battle.stage() != name:
					break
				await create_timer(0.05).timeout
		elif name == "pass":
			var pass_button: Button = battle.action_bar.get_node_or_null("StuckPass")
			if not await _must(pass_button != null and pass_button == battle.guide.target and pass_button.text == "弃首张并结束出牌", "named pass button and caption"):
				return
			await _tap(pass_button)
		elif name in ["rank","suit","supply_card","armed"]:
			if name == "suit" and not await _probe_card(0, "after-play"):
				return
			await _card(0)
		else:
			await _tap(battle.guide.target)
		_record(name)
		if name == "claim":
			var random_button := _button(battle.modal_layer, "全部分配给随机角色")
			if not await _coach_clear(random_button, "random allocation") or not await _coach_clear(battle.focus_upgrade, "operator allocation"):
				return
			var before: int = battle.rejected
			await _tap(random_button)
			if not await _must(battle.stage() == "assign" and battle.rejected == before + 1 and not battle.game.pending_upgrades.is_empty(), "random button receives tap without skipping assignment"):
				return
		if name == "assign":
			for frame in 60:
				if is_instance_valid(battle._ability_panel) and battle._ability_panel.modulate.a > 0.92:
					break
				await process_frame
			if not await _coach_clear(battle._ability_panel, "slash unlock banner") or not await _coach_clear(battle.guide.target, "spade six"):
				return
		if name in ["move","cell","hit","claim","assign","tactic","front","end","enemy1","enemy2"]:
			await _shot("05-" + name)
	if not await _must(battle.stage() == "free" and battle.guide.target == null and battle.game.core_hp < 12, "independent combat"):
		return
	if lose:
		for turn in 12:
			if battle.game.game_over:
				break
			await _tap(battle.end_btn)
			while battle.game.phase == "discard":
				await _card(0)
			while battle.game.phase == "enemy":
				await create_timer(0.1).timeout
		if not await _must(battle.game.game_over and battle.game.core_hp == 0 and not battle.game.level_won, "core defeat"):
			return
		_record("core defeat")
	# Use the public discard top and real attack buttons after the guide stops.
	for strike in 4:
		if battle.game.game_over:
			break
		# Wait for the previous impact to settle before aiming a new tap.
		while battle.shake_left > 0.0:
			await process_frame
		var idx: int = battle.game.hand.find_custom(func(c): return c.suit == "S" and battle.game.can_play(c))
		if not await _must(idx >= 0, "legal spade"):
			return
		await _card(idx)
		if not await _must(battle.game.pending != null and battle.game.pending.type == "action", "free card committed"):
			return
		await _tap(battle.action_bar.get_node("Action_attack"))
		if not await _must(battle.game.pending != null and battle.game.pending.type == "attackTarget", "attack picker visible before tapping the enemy"):
			return
		var before_hit: int = battle.game.enemies[0].hp
		await _tap(battle.unit_nodes["e:" + str(battle.game.final_boss_uid)])
		if not await _must(battle.game.level_won or battle.game.enemies[0].hp < before_hit, "free hit committed"):
			return
		_record("free attack")
	store.reload()
	if not await _must(battle.game.level_won != lose and store.profile(store.active_id()) == original_profile, "result with unchanged persisted account"):
		return
	await create_timer(3.2).timeout
	await _shot("06-settlement")
	if touch and not lose:
		await _tap(_button(battle.modal_layer, "返回选关"))
		if not await _must(main.current_name == "levels", "return to level select"):
			return
		await _tap(main.current_screen.find_child("DobermannLesson", true, false))
	else:
		await _tap(_button(battle.modal_layer, "重新演练"))
	battle = main.current_screen
	if not await _must(battle.stage() == "ally" and _opening_state() == opening, "identical board, both decks, entity IDs and rule RNG after replay"):
		return
	_record("restart")
	print("REPLAY exact opening matched (including both decks and RNG). path=", "defeat" if lose else "victory", " touch=", touch)
	await _shot("07-restart")
	if output:
		var file := FileAccess.open(output.path_join("events.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(events, "  "))
	main.queue_free()
	for player in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await _frames(8)
	print("PASS Dobermann normal entry, wrong input, manual, combat, settlement, replay")
	quit()
