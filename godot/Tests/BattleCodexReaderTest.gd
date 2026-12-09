extends "res://Tests/CodexArchiveTest.gd"
## Run with -- --role=solo|host|guest --out=<shared empty directory> [--port=34892].
## Reuses the archive suite's independent character-by-character style decoder.

var role := "solo"
var port := 34892
var battle: Control
var coop: Control
var compared := {}
var observed := []

func start() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--scale="): scale_percent = int(arg.trim_prefix("--scale="))
	DirAccess.make_dir_recursive_absolute(out)
	var settings := root.get_node("Settings")
	settings.config_path = "user://reader-%d.cfg" % OS.get_process_id()
	settings.reload()
	settings.set_value("font_scale", scale_percent)
	var size_under_test := Vector2i(900,506) if "--narrow" in OS.get_cmdline_user_args() else Vector2i(1600,920)
	root.mode = Window.MODE_WINDOWED
	root.size = size_under_test
	await settle()
	verify(root.size == size_under_test, "OS window size " + str(root.size))
	var profiles := root.get_node("Profiles")
	profiles.store = load("res://Scripts/ProfileStore.gd").new("user://reader-%d.json" % OS.get_process_id())
	profiles.store.ensure_active()
	tags.compile("\\[(/?)([a-z]+)(?:=([^\\]]*))?\\]")
	host = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(host)
	await settle()
	if role == "solo":
		await solo()
		verify(pages.size() == 13, "all solo readers checked")
	else:
		host.show_screen("coop", {"official_run": false})
		await settle()
		coop = host.current_screen
		if role == "host": await serve()
		else: await guest()
		if role == "guest":
			verify(pages.size() == 7, "all guest readers checked")
		coop.lan.close()
	var result := {"role":role, "window":str(root.size), "font_percent":scale_percent,
		"logical_viewport":str(root.get_visible_rect().size), "source_sha256":FileAccess.get_sha256("res://Scripts/NotionCodexData.gd"),
		"pages":pages, "observations":observed, "errors":errors}
	FileAccess.open(out.path_join(role + ".json"), FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("BATTLE CODEX ", role, " pages=", pages.size(), " failures=", errors.size())
	host.queue_free()
	await settle()
	quit(int(not errors.is_empty()))

func click(control: Control) -> void:
	var pos := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	var hit := root.gui_get_hovered_control()
	if control is Button and hit != control:
		print("button hit ",control.text," ",pos," -> ", hit.get_path() if hit != null else "none")
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = pos
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed = down
		root.push_input(ev, true)
	await settle()

func reveal(control: Control) -> void:
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(control)
			await settle()
		parent = parent.get_parent()

func button(parent: Node, title: String) -> Button:
	for b: Button in parent.find_children("*", "Button", true, false):
		if b.text == title and b.is_visible_in_tree():
			return b
	return null

func wait_until(condition: Callable, label: String, seconds := 30) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return verify(condition.call(), label)

func signal_file(name_: String) -> void:
	FileAccess.open(out.path_join(name_), FileAccess.WRITE).store_string(role)

func wait_file(name_: String) -> bool:
	return await wait_until(func(): return FileAccess.file_exists(out.path_join(name_)), name_, 90)

func inspect_reader(box: VBoxContainer, key: String, origin: String, screenshot := false) -> void:
	var body := box.get_node_or_null("CodexBody") as VBoxContainer
	if not verify(body != null and body.get_meta("codex_key") == key, origin + " archive identity " + key):
		return
	var def: Dictionary = GameData.DATA.CHARACTERS.filter(func(d): return d.key == key)[0]
	var item: Dictionary = Source.DATA.characters[key]
	var layout := inspect_body(box, item, def, "characters", origin + "/" + key)
	var ids := []
	var encoded := ""
	for label: RichTextLabel in body.get_children():
		ids.append(label.get_meta("codex_block"))
		encoded += label.text + "\n"
	var signature := encoded.sha256_text()
	verify(compared.get(key, signature) == signature, origin + " identical BBCode " + key)
	compared[key] = signature
	var last := body.get_child(-1) as RichTextLabel
	var scroll := box.get_parent() as ScrollContainer
	scroll.scroll_vertical += ceili(last.global_position.y - scroll.global_position.y + last.size.y)
	await settle()
	var last_line := last.get_line_count() - 1
	var top := last.global_position.y + last.get_line_offset(last_line)
	var bottom := top + last.get_line_height(last_line)
	var bounds := scroll.get_global_rect().intersection(host.get_global_rect())
	verify(top >= bounds.position.y - 1 and bottom <= bounds.end.y + 1, "%s %s last line %.1f..%.1f outside %s" % [origin, key, top, bottom, bounds])
	layout.merge({"key":key,"origin":origin,"ordered_ids":ids,"markup_sha256":signature,
		"final_text":last.get_parsed_text(),"last_line_y":[top,bottom],"visible_y":[bounds.position.y,bounds.end.y]})
	pages.append(layout)
	if screenshot and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		verify(root.get_texture().get_image().save_png(out.path_join(role+"-"+origin+"-"+key+".png")) == OK, "capture")

func pause_page(key: String) -> void:
	await settle()
	var pause_button := button(battle, "暂停")
	if not verify(pause_button != null, "pause control"): return
	await click(pause_button)
	if not verify(host.pause_screen != null, "pause opened"): return
	await click(button(host.pause_screen, "图鉴"))
	var screen: Control = host.pause_screen
	var grid := screen.find_children("*", "GridContainer", true, false)[0] as GridContainer
	var index: int = GameData.DATA.CHARACTERS.find_custom(func(d): return d.key == key)
	var card := grid.get_child(index) as Control
	await reveal(card)
	await click(card)
	await inspect_reader(screen.detail_box, key, "pause")
	host.close_pause()
	await settle()

func map_reader(key: String, shot := false) -> bool:
	if battle.map_view != null:
		battle.focus_character(key)
	await settle()
	var unit := battle.unit_nodes.get("c:" + key) as Control
	if not verify(unit != null, "map unit " + key): return false
	await reveal(unit)
	await click(unit)
	if not verify(battle.unit_layer.visible and battle.selected.ref.key == key, "map hit " + key): return false
	await inspect_reader(battle.inspector, battle.selected.ref.def_key, "map", shot)
	return true

func close_reader() -> void:
	var close := button(battle.unit_layer, "关闭")
	if verify(close != null, "close reader"):
		await click(close)
		verify(not battle.unit_layer.visible, "returned to previous UI")

func choice_reader(origin: String) -> void:
	await settle()
	var read := button(battle.modal_layer, "能力详情")
	if not verify(read != null, origin + " reader button"): return
	var key: String = read.get_meta("instance_key")
	var before := [battle.setup_picked.duplicate(), battle.game.pending_upgrades.duplicate(true), battle.game.front_chars().size()]
	await reveal(read)
	await click(read)
	if not verify(battle.unit_layer.visible and battle.selected.ref.key == key, origin + " read without confirming"): return
	await inspect_reader(battle.inspector, battle.selected.ref.def_key, origin)
	await close_reader()
	verify(before == [battle.setup_picked, battle.game.pending_upgrades, battle.game.front_chars().size()], origin + " preserves choices")

func solo() -> void:
	host.show_screen("battle", {"level":1, "official_run":false})
	battle = host.current_screen
	await choice_reader("deployment")
	host.show_screen("battle", {"level":0,"demo":true,"official_run":false})
	battle = host.current_screen
	var g: Game = battle.game
	for key in ["greyy","wayfarer","platinum","kaleido"]:
		for c in g.front_chars(): c.on_field = false
		g.recruit(key, g.room(1,1))
		var c: Dictionary = g.char_by_key[key]
		if key in ["platinum","kaleido"]:
			var cd: Dictionary = g.ability_cd(c, c.def.abilities[4])
			var cards := [{"rank":3,"suit":"S","id":1},{"rank":3,"suit":"H","id":2},{"rank":3,"suit":"C","id":3},{"rank":3,"suit":"D","id":4}]
			if key == "platinum":
				verify(not CardDB.check(cards, cd).ok, "platinum requires the fifth card")
				cards.append({"rank":4,"suit":"S","id":5})
			verify(CardDB.check(cards, cd).ok and not CardDB.check(cards.slice(1), cd).ok, key+" uses distinct physical cards")
			cards[-1].rank += 1
			verify(not CardDB.check(cards, cd).ok, key+" rejects a different rank")
			var sample := "3/3/3/3/4 ✓ · 3/3/3/3 ✗ · 3/3/3/3/5 ✗" if key == "platinum" else "3/3/3/3 ✓ · 3/3/3 ✗ · 3/3/3/4 ✗"
			observed.append([key,"⑤-S",CardDB.text(cd),sample])
		if key == "greyy":
			c.equip = g.make_relic(g._relic_def("r17"))
			c.upgrade.append(Game.make_card({"r":6}))
			g.refresh_char(c)
			var marked: Dictionary = g.spawn_enemy("slug", g.room(1,2))
			marked.arc = {"seat":0,"bonus":2}
		await pause_page(key)
		if await map_reader(key, true):
			if key == "greyy":
				var labels: Array = battle.inspector.find_children("*","Label",true,false)
				var cd_text := "当前 CD " + CardDB.text(g.ability_cd(c, c.def.abilities[0]))
				for expected in ["剑锤 · 已激活", cd_text, "回合末伤害 3", "升级区（"]:
					verify(labels.any(func(l): return l.text.contains(expected)), "greyy " + expected)
				observed.append(["greyy",cd_text,c.upgrade.size(),"弧光来源席 0，回合末伤害 3"])
			await close_reader()
	g.open_recruit_all()
	await choice_reader("training-recruit")
	g.cancel_modal()
	g.gain_upgrade_cards(1)
	await choice_reader("upgrade")
	host.show_screen("battle", {"level":1,"demo":true,"official_run":false})
	battle = host.current_screen
	battle.game.open_recruit(2)
	await choice_reader("recruit")
	host.show_screen("squads")
	var squads: Control = host.current_screen
	squads._edit("")
	await settle()
	var details := button(squads.editor.grid, "详情")
	await reveal(details)
	await click(details)
	await inspect_reader(squads.editor.detail, squads.editor.chars[0].key, "squad")

func serve() -> void:
	if not verify(coop.lan.host("127.0.0.1",port,"图鉴实测","房主",2,0).is_empty(), "ENet host"): return
	signal_file("listening")
	if not await wait_until(func(): return coop.lan.session.seats.size() == 2, "guest joined"): return
	var session = coop.lan.session
	var roster := preload("res://Scripts/CoopRules.gd").DEFAULT_ROSTER
	for slot in [1,2]: verify(session.set_roster(slot, roster), "fixture roster")
	if not verify(session.start(1,"easy",587), "start"): return
	for slot in [1,2]:
		var choices: Array = session._candidates[slot]
		verify(session.deploy(slot, [choices[0].key, choices[1].key]), "deploy")
	var g: Game = session.game
	for slot in [1,2]:
		g.set_coop_team(slot)
		var pos := g.coop_spawn(slot)
		g.recruit("%d/wayfarer" % slot, pos)
		var c: Dictionary = g.team_char("wayfarer", slot)
		c.upgrade = [{"id":-slot,"rank":3 if slot == 1 else 1,"suit":"H"}]
		g.refresh_char(c)
		g.pending = {"type":"enginePlace","char":c,"targets":g.floating_engine_targets(c)}
		if not verify(g.choose_engine_cell(pos.y,pos.x), "engine "+str(slot)): return
		var engine: Dictionary = g.team_chars(slot).filter(g.is_floating_engine)[0]
		engine.engine_age = 2 if slot == 1 else 0
		if slot == 2: c.flags.erase("usedTactics")
		if slot == 1:
			g.recruit("1/fang",pos)
		g.pending = null
		g.modal = null
		g.phase = "play"
	g.set_coop_team(1)
	coop.lan._publish(true)
	if not await wait_file("watching"): return
	var engine: Dictionary = g.team_chars(1).filter(g.is_floating_engine)[0]
	engine.engine_age = 1
	coop.lan._publish(true)
	if not await wait_file("presentation"): return
	var w: Dictionary = g.team_char("wayfarer",2)
	g._fx("s_activation",w,null,{"ability":"a5","ability_name":w.def.abilities[4].name,"activation_id":"reader-test"})
	coop.lan._publish(true)
	await wait_file("finished")

func guest() -> void:
	if not await wait_file("listening"): return
	if not verify(coop.lan.join("127.0.0.1",port,"来宾").is_empty(), "ENet join"): return
	if not await wait_until(func(): return coop.battle != null and coop.battle.game.chars.filter(coop.battle.game.is_floating_engine).size() == 2, "two engines over ENet"): return
	battle = coop.battle
	verify(battle._viewer_seat == 2 and not coop.lan.is_host, "real guest renderer")
	for slot in [1,2]:
		var c: Dictionary = battle.game.team_char("wayfarer",slot)
		await pause_page("wayfarer")
		if not await map_reader(c.key): return
		var uses := "剩余 %d 次" % (0 if slot == 1 else 1)
		var labels: Array = battle.inspector.find_children("*","Label",true,false)
		verify(labels.any(func(l): return l.text.contains("席位 %d" % slot)) and labels.any(func(l): return l.text.contains(uses)), "wayfarer owner and uses "+str(slot))
		observed.append([c.key,uses])
		await close_reader()
	if await map_reader("1/fang"):
		var command := button(battle.inspector,"发动统领")
		verify(command != null and command.disabled and command.tooltip_text.contains("席位 1"), "guest cannot command teammate")
		await close_reader()
	await pause_page("floating_engine")
	var engine: Dictionary = battle.game.team_chars(1).filter(battle.game.is_floating_engine)[0]
	if not await map_reader(engine.key, true): return
	var expected := "实例 #%d · 受损 2/3 · 剩余脉冲 1 次" % engine.serial
	verify(battle.inspector.find_children("*","Label",true,false).any(func(l): return l.text == expected), expected)
	verify(battle.inspector.find_children("*","Label",true,false).any(func(l): return l.text.contains("基础伤害 2")), "owner profile")
	observed.append([engine.key,engine.seat,expected,"基础伤害 2"])
	signal_file("watching")
	await wait_until(func(): return battle.unit_layer.visible and battle.inspector.find_children("*","Label",true,false).any(func(l): return l.text.contains("剩余脉冲 2 次")), "snapshot refresh of open engine")
	observed.append([battle.selected.ref.key,"新快照",battle.selected.ref.engine_age])
	await close_reader()
	signal_file("presentation")
	await wait_until(func(): return battle.performance.s_cut_in.visible and battle.performance.s_cut_in.is_active() and battle.performance.s_cut_in.self_modulate.a > 0.5, "guest S cut-in visible")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		verify(root.get_texture().get_image().save_png(out.path_join("guest-cut-in.png")) == OK, "guest presentation capture")
	signal_file("finished")
