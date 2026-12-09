extends "res://Tests/TouchUiTest.gd"
## Run from a source checkout with -- --touch-ui --avatar-dir=<existing directory>.

var output := ""
var presses: Array[String] = []

func shot(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, label)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--avatar-dir="):
			output = arg.trim_prefix("--avatar-dir=")
	Input.emulate_touch_from_mouse = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1120, 760)
	root.notify_mouse_entered()
	var settings := root.get_node("Settings")
	settings.config_path = "user://avatar-touch-%d.cfg" % OS.get_process_id()
	settings.set_value("font_scale", 150)
	var g := Game.new()
	var roster := ["platinum","wayfarer","folivo","melan","kroos","hibisc","fang","rope"]
	g.setup_coop(1, 3, "easy", 2, roster)
	for seat in [1,2]:
		_check(g.deploy_coop_team(seat, roster, ["wayfarer","folivo"]), "deployment")
	g.set_coop_team(1)
	g.recruit(g.team_char("platinum").key)
	g.recruit(g.team_char("melan").key)
	var owner: Dictionary = g.team_char("wayfarer")
	owner.upgrade = [Game.make_card({"r":1})]
	g.refresh_char(owner)
	g.phase = "dispatch"
	g.pending = {"type":"action","char":owner}
	g.do_action("tactic")
	g.choose_tactic("a1")
	_check(g.choose_engine_cell(1,2), "place seat 1 floating engine in 1-2")
	var folivo: Dictionary = g.team_char("folivo")
	for i in 2:
		g.run_tactic(folivo, folivo.def.abilities[0])
	g.pending = {"type":"moveTarget","char":owner,"targets":[{"y":1,"x":2}]}
	var pending = g.pending
	var intents := []
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("battle", {"game":g,"your_slot":1,"action_sink":func(i): intents.append(i)})
	var b = main.current_screen
	b.set_coop_teammate(g.team_char("wayfarer",2).key, "South")
	await _frames(12)
	var scroll: ScrollContainer = b.map_roster.get_parent()
	var clip := scroll.get_global_rect()
	var map: Control = b.map_view
	var map_controls: Control = b._map_roster_dock.get_node("MapControls")
	print("window=", root.size, " font=",settings.value("font_scale"), " roster=",clip," total=",b.map_roster.size," controls=",map_controls.get_global_rect())
	_check(clip.size.x < b.map_roster.size.x and clip.size.x >= 64, "narrow scrollable roster")
	for button: Button in b.map_roster.get_children():
		var unit: Dictionary = g.char_by_key[button.get_meta("unit_key")]
		var expected = root.get_node("App").avatar_texture(unit.def.avatar)
		_check(expected != null and button.icon == expected and button.text.is_empty()
			and button.size == Vector2(64,64) and button.expand_icon, "square portrait " + unit.key)
		_check(button.accessibility_name.contains(b._field_unit_label(unit))
			and button.accessibility_name == button.tooltip_text, "accessible identity " + unit.key)
		button.pressed.connect(func(): presses.append(unit.key))
	var peer: Button = b.map_roster.get_node("LocateTeammate")
	_tap(peer.get_global_rect().get_center())
	await _frames()
	_check(map._focused_cell == Vector2i(6,1) and presses == ["2/wayfarer"], "tap same-definition teammate")
	await shot("narrow-peer")
	var engine: Dictionary = g._floating_engines()[0]
	var last: Button = b.map_roster.get_node(("Locate_" + String(engine.key)).validate_node_name())
	for i in 8:
		if clip.encloses(last.get_global_rect()):
			break
		var start := Vector2(clip.end.x - 12, peer.get_global_rect().get_center().y)
		var end := Vector2(clip.position.x + 12, start.y)
		_touch(0, start, true)
		_drag(0, start, end)
		_touch(0, end, false)
		await _frames()
	var offset := scroll.scroll_horizontal
	_check(offset > 0 and clip.encloses(last.get_global_rect()) and presses.size() == 1
		and map._focused_cell == Vector2i(6,1), "swipe without activation")
	g.changed.emit()
	await _frames()
	_check(is_instance_valid(last) and scroll.scroll_horizontal == offset, "snapshot preserves position and button")
	for key in ["1/camera_2", String(engine.key)]:
		var target: Button = b.map_roster.get_node(("Locate_" + key).validate_node_name())
		# A tap must reach the unobscured part of the button.
		var visible_rect := clip.intersection(target.get_global_rect())
		_check(visible_rect.has_area(), "visible " + key)
		var at := visible_rect.get_center()
		_tap(at)
		await _frames()
		var unit: Dictionary = g.char_by_key[key]
		print("tap=",at," button=",target.get_global_rect()," key=",key," focused=",map._focused_cell," scroll=",scroll.scroll_horizontal)
		_check(map._focused_cell == Vector2i(unit.pos.x,unit.pos.y) and presses.back() == key, "tap summon " + key)
	await shot("narrow-summons")
	_check(intents.is_empty() and is_same(g.pending, pending) and not b.unit_layer.visible, "locator leaves selection pending")
	print("presses=", presses," intents=",intents," checks=",checks," failures=",fails)
	main.queue_free()
	await _frames()
	quit(0 if fails == 0 else 1)
