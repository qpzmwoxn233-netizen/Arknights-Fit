extends SceneTree
## Exercises actual Voice-bus streams in an isolated source battle, plus authority and guest deduplication.
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL " + label)

func run() -> void:
	var sfx := root.get_node("Sfx")
	var settings := root.get_node("Settings")
	settings.config_path = OS.get_temp_dir().path_join("fit-voice-%d.cfg" % OS.get_process_id())
	settings.reload()
	settings.set_value("mute", false)
	settings.set_value("voice", 100)
	var main := load("res://Scenes/Main.tscn").instantiate() as Control
	root.add_child(main)
	var g := Game.new()
	g.setup_coop(0, 887, "easy", 2, [])
	g.set_coop_team(1)
	main.show_screen("battle", {"game": g, "your_slot": 1, "official_run": false})
	var battle: Control = main.current_screen
	var hit_log: Array = []
	g.presentation.connect(func(e): if e.get("damage_voice", false): hit_log.append(e))
	var args := OS.get_cmdline_user_args()
	var receipt := args[0] if not args.is_empty() else OS.get_temp_dir().path_join("voice-source-%d.tsv" % OS.get_process_id())
	var written := FileAccess.open(receipt, FileAccess.WRITE)
	if written == null:
		printerr("无法写入语音记录 ", receipt, " ", error_string(FileAccess.get_open_error()))
		quit(1)
		return
	written.store_line("角色\t情境\t第一次\t第二次\t全挡发声数")
	for def: Dictionary in GameData.DATA.CHARACTERS:
		if def.get("token", false):
			continue
		var key: String = def.key
		var c: Dictionary = g.team_char(key, 1)
		if c.is_empty():
			check(false, "missing operator " + key)
			continue
		sfx.clear_operator_voice_queue()
		g.recruit(c.key)
		if key == "chen":
			g.add_round_strength(c, 1)
		var quiet := key == "yanyou"
		if quiet:
			check(not sfx._voice_player.playing and sfx.voice_clip_count(key, "deploy") == 0, key + " deploy")
		else:
			check(sfx._voice_player.playing and sfx.operator_voice_paths(key, "deploy", sfx.Art.PRIVATE).has(sfx._voice_player.stream.resource_path), key + " deploy")
		sfx.clear_operator_voice_queue()
		for kind in ["select", "damage"]:
			var paths := PackedStringArray()
			for i in 2:
				sfx.clear_operator_voice_queue()
				if kind == "select":
					battle.focus_character(c.key)
				else:
					var enemy: Dictionary = g.spawn_enemy("slug", c.pos)
					enemy.hp = 30
					enemy.shield = 0
					var prior := hit_log.size()
					g.perform_attack(c, enemy)
					check(hit_log.size() - prior == (0 if quiet else 1), key + " committed action")
				var stream: AudioStream = sfx._voice_player.stream
				var actual := stream.resource_path if sfx._voice_player.playing and stream != null else ""
				paths.append(actual)
				check(actual.is_empty() if quiet else sfx.operator_voice_paths(key, kind, sfx.Art.PRIVATE).has(actual), "%s/%s/%d file" % [key, kind, i])
				if not quiet:
					check(sfx._voice_player.bus == settings.VOICE_BUS and stream != null and stream.get_length() > 0.0, key + " playable")
			check(paths[0] != paths[1] or quiet, "%s/%s alternates" % [key, kind])
			if kind == "damage":
				sfx.clear_operator_voice_queue()
				g.enemies.clear()
				var shielded: Dictionary = g.spawn_enemy("slug", c.pos)
				shielded.shield = 9999
				shielded.hp = 30
				g.perform_attack(c, shielded)
				check(not sfx._voice_player.playing and shielded.hp == 30, key + " fully blocked")
			written.store_line("%s\t%s\t%s\t%s\t%s" % [def.name, kind, paths[0].get_file(), paths[1].get_file(), "0" if kind == "damage" and not sfx._voice_player.playing else "—"])
	written.close()
	var istina: Dictionary = g.team_char("istina", 1)
	istina.upgrade = g.craft_cards(istina.def.abilities[2].cd)
	g.refresh_char(istina)
	var attacker: Dictionary = g.spawn_enemy("slug", istina.pos)
	attacker.hp = 50
	var heard := hit_log.size()
	istina.shield = 2
	g.damage_char(istina, 2, attacker)
	check(hit_log.size() == heard and attacker.hp == 50, "Istina fully protected")
	g.damage_char(istina, 1, attacker)
	check(hit_log.size() == heard and attacker.hp == 50, "Istina had no protection")
	istina.shield = 1
	g.damage_char(istina, 2, attacker)
	check(hit_log.size() == heard + 1 and hit_log.back().actor.skin == "istina", "independent retaliation")
	attacker.shield = 999
	istina.shield = 1
	g.damage_char(istina, 2, attacker)
	check(hit_log.size() == heard + 1, "fully blocked retaliation")
	var wayfarer: Dictionary = g.team_char("wayfarer", 1)
	var slots: Array = g.floating_engine_targets(wayfarer)
	g.phase = "dispatch"
	g.modal = null
	g.pending = {"type": "enginePlace", "char": wayfarer, "targets": slots}
	var spawned := not slots.is_empty() and g.choose_engine_cell(slots[0].y, slots[0].x)
	check(spawned, "place floating engine")
	if spawned:
		var victim: Dictionary = g.spawn_enemy("slug", slots[0])
		victim.hp = 1
		var kills: Array = []
		g.presentation.connect(func(e): if e.kind == "kill" and e.target.uid == victim.uid: kills.append(e))
		sfx.clear_operator_voice_queue()
		heard = hit_log.size()
		g._pulse_floating_engines()
		check(heard == hit_log.size() and not sfx._voice_player.playing, "engine pulse has no operator voice")
		check(kills.size() == 1 and kills[0].credit.owner == wayfarer.key and kills[0].credit.seat == 1, "engine kill owner and seat")
	var a: Dictionary = g.team_char("melan", 1)
	g.set_coop_team(2)
	var b: Dictionary = g.team_char("melan", 2)
	g.recruit(b.key)
	var events: Array = []
	g.presentation.connect(func(e): if e.get("damage_voice", false): events.append(e))
	var target: Dictionary = g.spawn_enemy("slug", b.pos)
	target.hp = 100
	target.shield = 1
	target.buffer = 1
	g.damage_enemy(target, 1, {"source": a, "kill_group": 1081})
	g.damage_enemy(target, 1, {"source": a, "kill_group": 1081})
	check(events.is_empty(), "buffer and shield")
	g.damage_enemy(target, 1, {"source": a, "kill_group": 1081})
	g.damage_enemy(target, 1, {"source": a, "kill_group": 1081})
	g.damage_enemy(target, 1, {"source": b, "kill_group": 1081})
	g.damage_enemy(target, 1, {"credit": a})
	g.true_damage_enemy(target, 1, false, a, "hp_loss")
	check(events.size() == 2, "one positive hit per action and source instance")
	if events.size() == 2:
		check(events[0].voice_seat == 1 and events[1].voice_seat == 2 and events[0].actor.key != events[1].actor.key, "two-seat identity")
		var lan := preload("res://Scripts/CoopLan.gd").new()
		var played: Array = []
		lan.combat.connect(func(e): played.append(e))
		lan._receive_event(events[0])
		lan._receive_event(events[0])
		lan._last_event = events[1].number
		lan._receive_event(events[1])
		check(played.size() == 1, "duplicate event and reconnect floor")
		lan.free()
	main.queue_free()
	await process_frame
	print("VOICE SOURCE QA %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)
