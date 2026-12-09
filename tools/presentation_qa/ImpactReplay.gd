extends SceneTree
## Seeded combat fixture. Run with --write-movie <path>.avi --fixed-fps 30.

var sequence := 0
var trace: Array[Dictionary] = []
var timings: Array[int] = []

func _initialize() -> void:
	call_deferred("_run")

func _capture_event(event: Dictionary) -> void:
	if event.kind in ["attack", "impact", "hit", "blocked", "kill", "tactic", "s_activation"]:
		trace.append({"step": sequence, "event": event.kind, "id": event.number,
			"source": event.actor.get("key", ""), "target": event.target.get("key", ""),
			"amount": event.get("amount", 0), "hp_lost": event.get("hp_lost", 0),
			"shield": event.get("shield_absorbed", 0)})

func _frames(count: int) -> void:
	for frame in count:
		await process_frame
		timings.append(roundi(Performance.get_monitor(Performance.TIME_PROCESS) * 1000000))

func _run() -> void:
	seed(41)
	var settings = root.get_node("Settings")
	settings.config_path = "user://impact-replay-%d.cfg" % OS.get_process_id()
	settings.reload()
	settings.set_value("music", 0)
	settings.set_value("voice", 0) # Compare the effects mix independently of the simultaneous voice update.
	settings.set_value("shake", not "--no-shake" in OS.get_cmdline_user_args())
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	var battle = main.current_screen
	var g: Game = battle.game
	await _frames(4)
	g._rules_rng = RandomNumberGenerator.new()
	g._rules_rng.seed = 41
	g.enemies.clear()
	var attacker: Dictionary = g.char_by_key.melan
	attacker.pos = {"x": 2, "y": 1}
	attacker.facing = 1
	attacker.on_field = true
	attacker.stats.atk = 4
	attacker.str = 3
	attacker.str_round = g.round
	var enemy: Dictionary = g.spawn_enemy("longmen_patrol", {"x": 3, "y": 1})
	enemy.hp = 30
	enemy.hpMax = 30
	enemy.shield = 0
	var another: Dictionary = g.spawn_enemy("longmen_patrol", {"x": 4, "y": 1})
	another.hp = 30
	another.hpMax = 30
	g.presentation.connect(_capture_event)
	g.emit_changed()
	await _frames(8)
	battle.map_view.center_on(Vector2i(3, 1))
	await _frames(20)
	var fan: Control = battle.hand_box
	var card: Control = fan.card_at(0)
	var first_card_point := card.get_global_transform_with_canvas() * (card.size * Vector2(0.2, 0.4))
	for shield in [0, 20, 1]:
		sequence += 1
		enemy.shield = shield
		g.emit_changed()
		await _frames(7)
		g.perform_attack(attacker, enemy)
		g.emit_changed()
		await _frames(35)
	sequence += 1
	g.run_tactic(attacker, attacker.def.abilities[3])
	g.choose_tactic_dir("front")
	g.emit_changed()
	await _frames(40)
	sequence += 1
	enemy.hp = 1
	g.perform_attack(attacker, enemy)
	g.emit_changed()
	await _frames(97)
	print("IMPACT_EVENTS ", JSON.stringify(trace))
	timings.sort()
	print("IMPACT_FRAME_PROCESS_US ", timings[timings.size() / 2], " ", timings[floori(timings.size() * 0.95)])
	print("IMPACT_VIEWPORT ", root.size)
	var passed := true
	if "--probe-input" in OS.get_cmdline_user_args():
		var chosen: Array = []
		fan.chosen.connect(func(slot): chosen.append(slot))
		for pressed in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.device = 0
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = pressed
			mouse.position = first_card_point
			root.push_input(mouse, true)
			await process_frame
		passed = chosen == [0] and battle._shake_layer.position == Vector2.ZERO
		print("IMPACT_HAND ", chosen, " shake=", battle._shake_layer.position, " passed=", passed)
	main.queue_free()
	var music = root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await process_frame
	await process_frame
	quit(0 if passed else 1)
