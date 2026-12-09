extends "LanViewport.gd"
## The runner copies the shared input driver beside this script before launch.
const ROSTER := ["melan", "fang", "kroos", "makiri", "rope", "greyy", "platinum", "wayfarer"]
var phase := ""
var raw_events: Array = []
var ui := {}
var active := {}
var receipts: Array = []
var recorder := {}
var frames := {}
var authority_batch: Array = []
var previous_batch: Array = []

func battle_view():
	return main.current_screen if main.current_name == "battle" else main.current_screen.get("battle")

func execute(cmd: Array) -> void:
	var screen = main.current_screen
	var b = battle_view()
	match cmd[0]:
		"solo_roster":
			for key in ROSTER:
				screen.picker.toggle(key)
		"pick_front":
			var picks: Array = b.game.setup_choices.filter(func(c): return c.def_key != "makiri").slice(0, 2)
			for c in picks:
				await click(locate(b.modal_layer, c.def.name, "Label"))
				await process_frame
		"roster":
			screen.lan.send("set_roster", {"roster": ROSTER})
		"seed_start":
			screen.lan.send("start", {"level":1, "difficulty":"easy", "seed":4, "roster":ROSTER})
		"prepare":
			var solo: bool = main.current_name == "battle"
			var g: Game = b.game if solo else screen.lan.session.game
			if solo and g._rules_rng == null:
				g._rules_rng = RandomNumberGenerator.new()
			for slot in ([0] if solo else [1, 2, 3]):
				if not solo:
					g.set_coop_team(slot)
				var key := "platinum" if slot == 3 else "makiri"
				var actor: Dictionary = g.char_by_key[key] if solo else g.team_char(key)
				# Fix recruitment's core-card roll to avoid an unrelated first S in setup.
				if not actor.on_field:
					g.makiri_first_paid = true
					if key == "makiri":
						for seed_value in range(1, 100):
							g._rules_rng.seed = seed_value
							if Game.pick([1, 2, 3], g._rules_rng) == 1:
								g._rules_rng.seed = seed_value
								break
					g.recruit(actor.key)
				# Zero is an even sum. An odd non-six rank actually turns off both Makiri CDs.
				actor.upgrade = [Game.make_card({"r":5,"suit":"S"})] if key == "makiri" else []
				g.refresh_char(actor)
			if not solo:
				screen.lan._publish()
		"monitor":
			install_probe(b)
		"arm":
			phase = cmd[1]
			active.clear()
			ui.clear()
			receipts.clear()
			frames.clear()
			for effect in recorder.values():
				effect.set_recording_active(true)
		"trigger":
			var solo: bool = main.current_name == "battle"
			var g: Game = b.game if solo else screen.lan.session.game
			var slot := int(cmd[1])
			if not solo:
				g.set_coop_team(slot)
			var key := "platinum" if slot == 3 else "makiri"
			var actor: Dictionary = g.char_by_key[key] if solo else g.team_char(key)
			raw_events.clear()
			var ordinary: bool = cmd[2] == "ordinary"
			if key == "platinum":
				actor.upgrade = [Game.make_card({"r":1,"suit":"S"})] if ordinary else []
				if not ordinary:
					for i in 4:
						actor.upgrade.append(Game.make_card({"r":3,"suit":"H"}))
			else:
				actor.upgrade = [Game.make_card({"r":2 if ordinary else 6,"suit":"S"})]
			g.refresh_char(actor)
			if not ordinary:
				if key == "makiri":
					g.run_tactic(actor, actor.def.abilities[2])
				var enemy: Dictionary = g.spawn_enemy("longmen_patrol", actor.pos)
				enemy.hp = 1
				enemy.shield = 0
				g.perform_attack(actor, enemy)
			authority_batch = raw_events.duplicate(true)
			if not solo:
				var session = screen.lan.session
				previous_batch = session.events.duplicate(true)
				session.events.clear()
				for e in previous_batch:
					session.events.append(e)
					session.events.append(e.duplicate(true))
				screen.lan._publish()
		"refresh":
			# Replay the batch on the wire after a full snapshot. Logs come from the authority.
			screen.lan.session.events.append_array(previous_batch)
			screen.lan._publish(true)
		"finish":
			for key in recorder:
				var effect: AudioEffectRecord = recorder[key]
				effect.set_recording_active(false)
				var recording := effect.get_recording()
				if recording == null or recording.save_to_wav(evidence.path_join("%s-%s-%s.wav" % [role, phase, key])) != OK:
					action_error = "录音未保存 " + key
			await RenderingServer.frame_post_draw
			for key in frames:
				frames[key].save_jpg(evidence.path_join("%s-%s-%s.jpg" % [role, phase, key]), 0.93)
			if frames.is_empty():
				root.get_texture().get_image().save_jpg(evidence.path_join("%s-%s-quiet.jpg" % [role, phase]), 0.93)
			phase = ""
		"stop_audio":
			root.get_node("Music").player.stop()
			root.get_node("Sfx").clear_operator_voice_queue()
		_:
			await super.execute(cmd)

func install_probe(b) -> void:
	var solo: bool = main.current_name == "battle"
	var source: Game = b.game if solo else main.current_screen.lan.session.game if main.current_screen.lan.is_host else null
	if source != null:
		source.presentation.connect(func(e): raw_events.append(e))
	b.game.presentation.connect(func(e):
		if not phase.is_empty():
			receipts.append({"event_id":e.event_id,"kind":e.kind,"ms":Time.get_ticks_msec()}))
	for key in ["upgrade", "kill", "effects"]:
		var bus: StringName = root.get_node("Settings").EFFECTS_BUS
		if key != "effects":
			var player: AudioStreamPlayer = b.performance.activation_player if key == "upgrade" else b.performance.kill_player
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			bus = "QA-" + key
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, player.bus)
			player.bus = bus
		var effect := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), effect)
		recorder[key] = effect
	root.get_node("Sfx").enabled = true

func sample_presentation() -> void:
	if phase.is_empty():
		return
	var b = battle_view()
	var fx = b.performance
	var label: Label = b.banner_layer.find_child("AbilityCredit", true, false)
	var banner: bool = is_instance_valid(label) and label.is_visible_in_tree() and b._ability_panel == label.get_parent().get_parent() and b._ability_panel.modulate.a > 0.75
	var cut = fx.s_cut_in
	var k = fx.cut_in
	mark("banner", banner, label.text if banner else "")
	mark("portrait", cut.is_active() and cut.is_visible_in_tree() and cut.self_modulate.a > 0.75, Game.credit_text(cut.cue.get("credit", {})))
	mark("kill_card", not k.cue.is_empty() and k.is_visible_in_tree() and k.age > 0.16, Game.credit_text(k.cue.get("credit", {})))
	for pair in [["upgrade_sound", fx.activation_player], ["kill_sound", fx.kill_player]]:
		var p: AudioStreamPlayer = pair[1]
		mark(pair[0], p.playing, p.stream.resource_path if p.playing else "")
	for effect in fx.canvas.effects:
		if effect.kind in ["attack", "hit", "tactic"]:
			var key: String = effect.kind + "/" + effect.result.event_id
			if not ui.has(key):
				ui[key] = [{"ms":Time.get_ticks_msec()}]
	if not fx.activations.is_empty() or cut.is_active():
		ui["occupied_s_queue"] = true

func mark(key: String, on: bool, value: String) -> void:
	if on and not active.get(key, false):
		if not ui.has(key):
			ui[key] = []
		ui[key].append({"ms":Time.get_ticks_msec(), "value":value})
		if key in ["banner", "portrait", "kill_card"]:
			capture_frame.call_deferred(key, phase)
	active[key] = on

func capture_frame(key: String, tag: String) -> void:
	await RenderingServer.frame_post_draw
	if phase == tag:
		frames[key] = root.get_texture().get_image()

func observe() -> Dictionary:
	var result := {"screen":main.current_name, "pid":OS.get_process_id(), "version":ProjectSettings.get_setting("application/config/version"),
		"audio_driver":AudioServer.get_driver_name(),"renderer":DisplayServer.get_name(),"ui":ui,"events":receipts}
	result["authority"] = authority_batch.map(func(e): return {"id":e.event_id,"kind":e.kind,"credit":e.get("credit",{}),"ability":e.get("ability","")})
	if main.current_name == "coop":
		var lan = main.current_screen.lan
		result.merge({"seat":lan.slot,"stage":lan.view.get("stage",""),"seats":lan.view.get("seats",{}),"revision":lan._revision,
			"transport":lan.peer.get_class() if lan.peer else ""})
	var b = battle_view()
	if is_instance_valid(b):
		result["idle"] = not b.banner_active and b.performance.activations.is_empty() and not b.performance.s_cut_in.is_active() and b.performance.kills.is_empty() and b.performance.cut_in.cue.is_empty() and not b.performance.activation_player.playing and not b.performance.kill_player.playing
		result["phase"] = b.game.phase
		result["logs"] = b.game.logs.filter(func(l): return l.has("event_id"))
		result["visible_log"] = b.log_label.get_parsed_text()
	return result
