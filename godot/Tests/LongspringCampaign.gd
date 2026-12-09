extends Node
## Uses the campaign UI and ordinary card actions. Optional --evidence-dir saves source screenshots.

const Rules := preload("res://Scripts/Longspring.gd")
const CoopRules := preload("res://Scripts/CoopRules.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
const HISTORICAL_ROSTER := ["melan", "fang", "kroos", "hibisc", "rope", "greyy", "platinum", "wayfarer"]
var main: Control
var game: Game
var choice_counts := {}
var scenario_seed := 18
var difficulty := "normal"
var formations := []
var first_choices := []
var track: AudioStream
var shots := {}
var benchmark := false
@onready var root := get_tree().root
var longest_empty := 0
var empty_streak := 0
var played_round := -1
var alternative := false
var trace := false
var starter_roster := false
var avoid_warnings := true
var failures := 0
var evidence := ""
var pressure_history := []

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, text: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ", text)
	return ok

func _frames() -> void:
	for i in 4:
		await get_tree().process_frame

func _button(parent: Control, caption: String) -> Button:
	for b: Button in parent.find_children("*", "Button", true, false):
		if b.text == caption:
			return b
	return null

func _tap(button: Button) -> void:
	if not _check(button != null, "requested UI button exists"): return
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		var touch: bool = root.get_node("App").touch_ui()
		press.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
		press.position = point
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		press.pressed = down
		root.push_input(press, true)
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			root.push_input(finger, true)
	await _frames()

func _shot(filename: String) -> void:
	if evidence.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(evidence.path_join(filename)) == OK, "saved " + filename)

func _run() -> void:
	var dimensions := Vector2i.ZERO
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			scenario_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--difficulty="):
			difficulty = arg.trim_prefix("--difficulty=")
		elif arg == "--benchmark":
			benchmark = true
		elif arg == "--alternative":
			alternative = true
		elif arg == "--trace":
			trace = true
		elif arg == "--starter-roster":
			starter_roster = true
		elif arg == "--avoid-warnings":
			avoid_warnings = true
		elif arg == "--rush-goal":
			avoid_warnings = false
		elif arg.begins_with("--evidence-dir="):
			evidence = arg.trim_prefix("--evidence-dir=")
			DirAccess.make_dir_recursive_absolute(evidence)
		elif arg.begins_with("--qa-size="):
			var sizes := arg.trim_prefix("--qa-size=").split("x")
			dimensions = Vector2i(int(sizes[0]), int(sizes[1]))
	var profiles := root.get_node("Profiles")
	var profile_path := "user://longspring-qa-%d.json" % OS.get_process_id()
	profiles.store = Store.new(profile_path)
	profiles.store.create("长泉镇测试")
	var roster := CoopRules.DEFAULT_ROSTER if starter_roster else HISTORICAL_ROSTER
	if not starter_roster:
		var account: String = profiles.store.active_id()
		_check(profiles.store.settle(Store.new_id(), account, 1000).ok, "fund the historical comparison account")
		for station in 7:
			_check(profiles.store.unlock_cognition_station(account, station).ok, "claim comparison station %d" % station)
	seed(7091)
	main = get_tree().current_scene
	if main == null:
		main = load("res://Scenes/Main.tscn").instantiate()
		root.add_child(main)
	else:
		main.show_screen("menu")
	if dimensions != Vector2i.ZERO and DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = dimensions
	await _frames()
	await _tap(_button(main.current_screen, "开始挑战"))
	var card: Control = main.current_screen.find_child("Mission_04", true, false)
	var scroll := card.get_parent().get_parent() as ScrollContainer
	scroll.ensure_control_visible(card)
	await _frames()
	await _tap(_button(card, "进入"))
	if not _check(main.current_name == "team" and main.current_screen.level == Rules.ID, "campaign chapter opens Longspring squad"):
		await _done(profile_path)
		return
	var team: Control = main.current_screen
	team.map_seed = scenario_seed
	team.difficulty = difficulty
	for key in roster:
		team._toggle(key)
	await _tap(team.go_btn)
	if not _check(main.current_name == "battle", "official squad starts battle"):
		await _done(profile_path)
		return
	var battle: Control = main.current_screen
	game = battle.game
	if trace:
		game.log_added.connect(func(line): print("EVENT ", line.text))
	var music := root.get_node("Music")
	track = music.player.stream
	_check(music.player.playing and music.current_path.ends_with("/bat_seize.ogg"), "campaign plays original bat_seize")
	var portraits := 0
	for key in GameData.DATA.ENEMIES:
		if GameData.DATA.ENEMIES[key].has("role"):
			var pic := load("res://Assets/Enemies/" + key + ".png") as Texture2D
			if pic != null and pic.get_width() > 0: portraits += 1
	_check(portraits == 31, "31 battle portraits decode")
	print("MEDIA portraits=", portraits, " track=",music.current_path," loop=",track.loop_offset," length=",track.get_length())
	var choices := game.setup_choices.duplicate()
	choices.sort_custom(func(a, b): return _operator_rank(a) > _operator_rank(b) if alternative else _operator_rank(a) < _operator_rank(b))
	battle.setup_picked = [choices[0].key]
	for unit in choices.slice(1):
		if unit.def.suit != choices[0].def.suit:
			battle.setup_picked.append(unit.key)
			break
	if battle.setup_picked.size() == 1:
		battle.setup_picked.append(choices[1].key)
	battle._refresh_modal()
	await _frames()
	await _tap(_button(battle.modal_layer, "开始挑战"))
	var macro := battle.find_child("LongspringMap", true, false) as Control
	if not _check(macro != null and macro.visible, "deployment opens visible overview"):
		await _done(profile_path)
		return
	var explore: Button = macro.find_child("ExploreLongspring", true, false)
	var enter: Button = macro.find_child("EnterLongspringNode", true, false)
	if not evidence.is_empty():
		await _audio_check(music)
	_check(macro.get_global_rect().encloses(explore.get_global_rect()) and macro.get_global_rect().encloses(enter.get_global_rect()), "both map actions fit the landscape viewport")
	await _tap(explore)
	await _tap(enter)
	_check(game.longspring.balance == Rules.LEVEL.startingSand and game.longspring.nodes.is_empty(), "cancel exploration via visible controls")
	var cache_id := 0
	for n in 4:
		await _tap(explore)
		await _tap(explore)
		var sample: Dictionary = game.longspring.nodes.get(n + 1, {})
		if sample.get("template") == "cache":
			cache_id = n + 1
			break
	if cache_id == 0:
		cache_id = 1
	var first_node: Dictionary = game.longspring.nodes[cache_id]
	# The initial node is selected by its floating marker via the viewport.
	await _tap(macro.find_child("Landmark_" + first_node.template, true, false))
	_check(music.player.stream == track and music.player.playing, "node preview preserves playback")
	await _shot("overview.png")
	await _tap(enter)
	_check(game.longspring.mode == "node", "node entry control")
	var entry := _trace_entry(first_node)
	await _play_until(func(): return game.phase == "map" or game.game_over)
	_trace_leave(first_node, entry)
	if not _check(game.phase == "map" and game.longspring.nodes[cache_id].done and not game.relics.is_empty(), "normal card play claims and equips first relic"):
		await _done(profile_path)
		return
	print("FIRST_RELIC ", JSON.stringify(game.longspring.first_relic), " round=", game.round, " viewport=", root.size,
		" deployed=", game.frontline_roles().map(func(c): return c.key))
	while game.phase == "map":
		var available: Array = game.longspring.nodes.values().filter(func(n): return not n.done)
		if available.is_empty():
			if not game.resolve_longspring_option(0): break
			available = [game.longspring.nodes.values().back()]
		game.resolve_longspring_option(available[0].id)
		entry = _trace_entry(available[0])
		if available[0].template == "well" and not formations.has(available[0].route):
			formations.append(available[0].route)
			print("WELL ", JSON.stringify(available[0]), " seed=",scenario_seed)
			await _frames()
			if not evidence.is_empty() and DisplayServer.get_name() != "headless":
				await get_tree().create_timer(1.8).timeout
				battle.map_view.fit_board()
				await _frames()
			await _shot("well-" + available[0].route + ".png")
		await _play_until(func(): return game.phase == "map" or game.in_challenge or game.game_over)
		_trace_leave(available[0], entry)
		print("NODE ",available[0].template," sand=",game.longspring.balance," round=",game.round," completed=",game.longspring.nodes.values().filter(func(n): return n.done).size()," hp=",game.core_hp)
		if failures: break
	print("GROWTH choices=",choice_counts," boss=",game.in_challenge," seed=",scenario_seed," difficulty=",difficulty," first=",first_choices," max_rounds_without_move_attack_occupy=",longest_empty)
	await _frames()
	if game.in_challenge:
		_check(music.player.stream == track and music.player.playing, "boss preserves level music")
		await _shot("boss.png")
	await _play_until(func(): return game.game_over and game.modal == null)
	_check((benchmark or game.level_won) and battle.modal_layer.visible, "regular attacks reach victory settlement")
	_check(battle.settlement.eligible and battle.settlement.result.get("ok", false), "official run creates settlement receipt")
	_check((benchmark and not game.level_won) or battle.settlement.solo_trophy_summary().get("each", 0) > 0, "standard chapter win awards operator trophies")
	print("SETTLEMENT win=", game.level_won, " round=", game.round, " hp=", game.core_hp, " sand=", game.longspring.balance)
	print("FINAL_ACTIONS ", game.logs.slice(-65).map(func(l): return l.text))
	await _shot("settlement.png")
	main.show_screen("levels")
	_check(music.current_path == music.MENU_TRACK and music.player.playing, "exit restores menu music")
	await _done(profile_path)

func _operator_rank(unit: Dictionary) -> int:
	var priority := ["melan", "platinum", "kroos", "hibisc", "greyy", "fang", "rope", "wayfarer"]
	var index := priority.find(unit.key)
	return index if index >= 0 else priority.size()

func _trace_entry(node: Dictionary) -> Array:
	if trace:
		print("ENTER #", node.id, " ", node.template, " ", node.route, " sand=", game.longspring.balance,
			" growth=", game.longspring.pressure_score, " stage=", game.longspring.pressure_stage,
			" round=", game.round, " core=", game.core_hp, " enemies=",
			game.enemies.map(func(e): return [e.key, e.hp, game.enemy_attack_value(e), e.def.upgrade]))
	return [game.longspring.balance, game.core_hp]

func _trace_leave(node: Dictionary, entry: Array) -> void:
	if not evidence.is_empty() and node.done:
		pressure_history.append({"node": node.id, "sand": game.longspring.balance,
			"cards": game.longspring.pressure_cards, "relics": game.longspring.pressure_relics,
			"score": game.longspring.pressure_score, "stage": game.longspring.pressure_stage})
	if trace:
		print("LEAVE #", node.id, " ", node.template, " sand=", game.longspring.balance,
			" cards=", game.longspring.pressure_cards, " relics=", game.longspring.pressure_relics,
			" growth=", game.longspring.pressure_score, " stage=", game.longspring.pressure_stage,
			" completed_rounds=", entry[0] - int(game.longspring.balance), " core=", game.core_hp,
			" core_net_loss=", int(entry[1]) - game.core_hp, " reward_prompts=", choice_counts)

func _play_until(stop: Callable) -> void:
	for i in 720:
		if stop.call():
			return
		if not evidence.is_empty() and game.modal != null and game.modal.type == "relic" and not shots.has("reward"):
			shots.reward = true
			await _frames()
			await _shot("reward.png")
		if not evidence.is_empty() and game.in_challenge and not game.enemy_warnings().is_empty() and not shots.has("air"):
			shots.air = true
			await _frames()
			await _shot("air.png")
		if not _act():
			break
		await get_tree().process_frame
	_check(stop.call(), "progress made before action limit")

func _act() -> bool:
	if game.round != played_round:
		if played_round >= 0:
			empty_streak += 1
		longest_empty = maxi(longest_empty, empty_streak)
		played_round = game.round
	if game.modal != null:
		choice_counts[game.modal.type] = 1 + choice_counts.get(game.modal.type,0)
		match game.modal.type:
			"relic":
				var choices: Array = game.modal.choices
				var chosen: String = "r4" if choices.has("r4") else choices[0]
				print("OFFER ", choices, " -> ", chosen, " round=",game.round)
				first_choices.append({"round":game.round,"picked":chosen})
				game.choose_relic(chosen)
			"equip":
				var free: Array = game.modal.fronts.filter(func(key): return game.char_by_key[key].equip == null)
				game.choose_equip_target(game.modal.fronts[0] if free.is_empty() else free[0])
			"upgrade":
				game.auto_assign_upgrades()
			"recruit":
				game.choose_recruit(game.modal.choices[0])
			"retire":
				game.retire_front(game.modal.fronts.back())
			_:
				return false
		return true
	if game.pending != null:
		return _act_pending()
	match game.phase:
		"play":
			var legal: Array = range(game.hand.size()).filter(func(i): return game.can_play(game.hand[i]))
			for i in legal:
				if game.frontline_roles().any(func(c): return game.char_suits(c).has(game.hand[i].suit)):
					return game.play_card(i)
			if not legal.is_empty():
				return game.play_card(legal[0])
			if not game.hand.is_empty():
				return game.stuck_pass(0)
			game.end_play_phase()
		"dispatch": game.settle_longspring()
		"discard": game.discard_card(0)
		"enemy": game.enemy_step()
		_: return false
	return true

func _act_pending() -> bool:
	var p: Dictionary = game.pending
	var actor: Dictionary = p.get("char", {})
	var goal := _goal()
	match p.type:
		"action":
			var actions := game.available_actions(actor).filter(func(a): return a.ok).map(func(a): return a.kind)
			var moves := game.move_targets(actor)
			var can_approach := not goal.is_empty() and moves.any(func(pos): return game.distance(pos, goal) < game.distance(actor.pos, goal))
			var safe_tiles := _evacuation_tiles(actor)
			if "move" in actions and not safe_tiles.is_empty():
				empty_streak = -1
				print("DECISION evacuate ", actor.pos, " choices=", safe_tiles, " round=", game.round,
					" sand=", game.longspring.balance, " core=", game.core_hp, " enemies=",
					game.enemies.map(func(e): return [e.key, e.pos, e.hp, game.enemy_attack_value(e), e.def.upgrade, e.warning]))
				game.do_action("move")
			elif "occupy" in actions and game.tasks_in_room(actor).any(func(t): return t.get("nodeGoal", false)):
				empty_streak = -1
				game.do_action("occupy")
			elif "attack" in actions and game.enemies.any(func(e): return e.pos == goal and game.can_attack(actor, e)):
				empty_streak = -1
				game.do_action("attack")
			elif "move" in actions and can_approach:
				empty_streak = -1
				game.do_action("move")
			else:
				game.do_action("skip")
		"moveTarget":
			var options := _evacuation_tiles(actor)
			if options.is_empty():
				options = p.targets.duplicate()
			if not goal.is_empty():
				options.sort_custom(func(a, b): return game.distance(a, goal) < game.distance(b, goal))
			game.choose_move_target(options[0].y, options[0].x)
		"occupyTarget":
			var tasks: Array = p.tasks.filter(func(t): return t.get("nodeGoal", false))
			game.choose_occupy_task(tasks[0].id)
		"attackTarget", "attackMulti":
			var targets: Array = p.targets.filter(func(e): return e.pos == goal)
			game.choose_attack_target(int(p.targets[0].uid if targets.is_empty() else targets[0].uid))
			if p.type == "attackMulti":
				game.confirm_multi_attack()
		"chainPick", "remoteOccupy", "shieldPick":
			game.skip_choice()
		"fangSupport":
			game.choose_fang_support(p.targets[0].key)
		_:
			game.cancel()
	return true

func _evacuation_tiles(actor: Dictionary) -> Array:
	if not avoid_warnings or actor.get("pos") == null:
		return []
	var marked := []
	for enemy in game.enemies:
		marked.append_array(enemy.get("warning", {}).get("cells", []))
	if not marked.has(actor.pos):
		return []
	return game.move_targets(actor).filter(func(pos): return not marked.has(pos))

func _goal() -> Dictionary:
	for room in game.rooms:
		if room.tasks.any(func(t): return t.get("nodeGoal", false) and not t.done):
			return {"x": room.x, "y": room.y}
	for e in game.enemies:
		if game.is_boss_target(int(e.uid)) or e.spawnTag.ends_with("node_target"):
			return e.pos
	return {}

func _audio_check(music: Node) -> void:
	var settings := root.get_node("Settings")
	var saved_path: String = settings.config_path
	settings.config_path = "user://longspring-audio-%d.cfg" % OS.get_process_id()
	var previous: int = settings.value("music")
	var bus := AudioServer.get_bus_index("Music")
	settings.set_value("music", 0)
	_check(AudioServer.is_bus_mute(bus), "zero music volume")
	settings.set_value("music", 72)
	_check(not AudioServer.is_bus_mute(bus) and absf(db_to_linear(AudioServer.get_bus_volume_db(bus)) - 0.72) < 0.01, "music bus gain")
	var recorder := AudioEffectRecord.new()
	var index := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, recorder, index)
	recorder.set_recording_active(true)
	music.player.seek(track.get_length() - 0.45)
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 1200:
		await get_tree().process_frame
	recorder.set_recording_active(false)
	var sample := recorder.get_recording()
	var pos: float = music.player.get_playback_position()
	_check(music.player.playing and pos > 0.18 and pos < 4.0, "music crossed the original loop boundary")
	_check(sample != null and sample.get_length() > 0.5 and sample.save_to_wav(evidence.path_join("music-loop.wav")) == OK, "captured music bus across loop")
	print("AUDIO driver=", AudioServer.get_driver_name()," position_after_loop=",pos)
	AudioServer.remove_bus_effect(bus,index)
	settings.set_value("music", previous)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	settings.config_path = saved_path

func _done(path: String) -> void:
	main.queue_free()
	game = null
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	root.get_node("Sfx").clear_operator_voice_queue()
	await get_tree().create_timer(0.4).timeout
	for target in [path, path + ".bak"]:
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	if not evidence.is_empty():
		var receipt := FileAccess.open(evidence.path_join("result.json"), FileAccess.WRITE)
		if receipt:
			receipt.store_string(JSON.stringify({"version":ProjectSettings.get_setting("application/config/version"),"seed":scenario_seed,"platform":OS.get_name(),"failures":failures,"choices":choice_counts,"layouts":formations,"pressure":pressure_history}))
			receipt.close()
	print("Longspring campaign flow failures=", failures)
	get_tree().quit(1 if failures else 0)
