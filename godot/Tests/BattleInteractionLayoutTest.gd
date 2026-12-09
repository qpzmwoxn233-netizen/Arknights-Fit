extends SceneTree
## Godot 4.5 --resolution 960x540 --script res://Tests/BattleInteractionLayoutTest.gd
## Optional -- --shots=<directory> --scale=125

var battle: Control
var game: Game
var checks := 0
var failures := 0
var shots := ""
var percent := 100
var touch := false

func _initialize() -> void:
	run.call_deferred()

func frames(count := 5) -> void:
	for i in count:
		await process_frame

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("[FAIL] ", label)

func click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)

func wheel(point: Vector2, direction: MouseButton, count: int) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for i in count:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = direction
		for down in [true, false]:
			event.pressed = down
			root.push_input(event, true)

func scroll_reader(scroll: ScrollContainer, to_end := false) -> void:
	var rect := scroll.get_global_rect()
	if not touch:
		wheel(rect.get_center(), MOUSE_BUTTON_WHEEL_DOWN, 100 if to_end else 2)
		await frames()
		return
	var bar := scroll.get_v_scroll_bar()
	for i in (20 if to_end else 1):
		if bar.value + bar.page >= bar.max_value - 1:
			break
		var start := rect.position + rect.size * Vector2(0.45, 0.80)
		var point := start
		for down in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.device = InputEvent.DEVICE_ID_EMULATION
			mouse.position = point
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			mouse.pressed = down
			root.push_input(mouse, true)
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			root.push_input(finger, true)
			if down:
				for step in 6:
					var delta := Vector2(0, -rect.size.y * 0.07)
					point += delta
					var motion := InputEventMouseMotion.new()
					motion.device = InputEvent.DEVICE_ID_EMULATION
					motion.button_mask = MOUSE_BUTTON_MASK_LEFT
					motion.position = point
					motion.relative = delta
					root.push_input(motion, true)
					var drag := InputEventScreenDrag.new()
					drag.position = point
					drag.relative = delta
					root.push_input(drag, true)
					await process_frame
		await frames()
	await frames(24)

func shot(label: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	var path := shots.path_join("%d-%s%s.jpg" % [percent, "touch-" if touch else "", label])
	check(root.get_texture().get_image().save_jpg(path, 0.90) == OK, path)

func camera() -> Array:
	return [battle.map_view.center, battle.map_view.zoom_factor, battle.map_view.size]

func reader(actor: Dictionary) -> void:
	var original := camera()
	click(battle.unit_nodes["c:" + actor.key])
	await frames()
	if not battle.unit_layer.visible:
		check(false, "map reader opens")
		return
	var body: ScrollContainer = battle.inspector_scroll
	var keys: ScrollContainer = battle.keyword_list.get_parent()
	var toggle: Button = battle.unit_layer.find_child("ToggleUnitKeywords", true, false)
	check(body.is_visible_in_tree() and toggle.is_visible_in_tree() and not keys.is_visible_in_tree(), "narrow reader opens on body")
	await scroll_reader(body)
	var offset := body.scroll_vertical
	check(offset > 0, "scroll enters body")
	click(toggle)
	await frames()
	check(keys.is_visible_in_tree() and not body.is_visible_in_tree(), "keywords replace body")
	await scroll_reader(keys, true)
	var bar := keys.get_v_scroll_bar()
	check(keys.scroll_vertical + bar.page >= bar.max_value - 1, "keyword last entry reachable")
	shot("keywords")
	click(toggle)
	await frames()
	check(body.scroll_vertical == offset and body.is_visible_in_tree(), "return to same body paragraph")
	await scroll_reader(body, true)
	bar = body.get_v_scroll_bar()
	check(body.scroll_vertical + bar.page >= bar.max_value - 1, "body last line reachable")
	shot("body-tail")
	print("body offset ", offset, " -> keywords ", keys.scroll_vertical, " -> body ", body.scroll_vertical, " / ", bar.max_value - bar.page)
	click(battle.unit_layer.find_child("CloseUnitDetails", true, false))
	await frames()
	check(not battle.unit_layer.visible and camera() == original, "reader leaves camera alone")

func ordered_cut_ins(actor: Dictionary) -> void:
	var fx = battle.performance
	fx.set_process(false)
	fx.cut_in.cue = {}
	fx.kills.clear()
	fx.s_cut_in.clear()
	fx.activations.clear()
	var events := []
	var record := func(event): events.append(event)
	game.presentation.connect(record)
	game._fx("kill", actor, null)
	game._fx("s_activation", actor, null, {"ability_name":"顺序检查"})
	game.presentation.disconnect(record)
	for event in events:
		fx.receive(event)
	check(fx.kills.size() == 1 and fx.activations.size() == 1, "duplicate snapshot does not duplicate cut-ins")
	fx._process(0.01)
	check(not fx.s_cut_in.is_active(), "S waits for the preceding kill coalescing window")
	fx._process(0.06)
	check(not fx.cut_in.cue.is_empty() and not fx.s_cut_in.is_active(), "preceding kill begins first")
	fx._process(0.02)
	check(fx.s_cut_in.is_active() and fx.activations.is_empty(), "later S starts exactly once")

func check_danmaku_band(level: int) -> void:
	var host := Control.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var overlay = load("res://Scripts/CoopDanmakuOverlay.gd").new()
	host.add_child(overlay)
	var screen = load("res://Scripts/BattleScreen.gd").new()
	host.add_child(screen)
	screen.danmaku = overlay
	var model := Game.new()
	model.set_level(level, 41)
	model.begin_setup(["platinum", "melan"])
	if level == 2:
		# Stress the locator with sixteen actual unit records, distributed across the board.
		for unit in model.chars:
			unit.on_field = false
		for i in 16:
			var unit: Dictionary = model.chars[i]
			unit.on_field = true
			var room: Dictionary = model.rooms[i % model.rooms.size()]
			unit.pos = {"x":room.x, "y":room.y}
	screen.setup(host, {"game": model})
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var band: Control = screen.danmaku_band
	host.move_child(overlay, -1)
	overlay.attach_entry(screen.danmaku_space, Callable(), band, false, screen.performance)
	overlay.receive_line("席位 1 · 集中当前目标")
	await frames(85)
	var region: Control = screen.map_view if level == 2 else screen._board_scroll
	check(is_instance_valid(band) and band.is_visible_in_tree() and band.size.x >= 160 and band.size.y >= 58, "measurable band on board %d" % level)
	check(not region.get_global_rect().intersects(band.get_global_rect()), "band outside map")
	check(overlay._waiting.is_empty() and overlay._band.get_child_count() > 0 and overlay._band.get_global_rect().is_equal_approx(band.get_global_rect()), "line moves inside dedicated HUD region")
	if percent == 125 and not touch:
		shot("danmaku-board-%d" % level)
	if level == 2:
		var roster: HBoxContainer = screen.map_roster
		var scroll := roster.get_parent() as ScrollContainer
		scroll.ensure_control_visible(roster.get_child(-1))
		await frames()
		check(roster.get_child_count() >= 16 and scroll.scroll_horizontal > 0 and scroll.get_global_rect().encloses(roster.get_child(-1).get_global_rect()), "sixteen locators scroll through final avatar")
		check(not scroll.get_global_rect().intersects(band.get_global_rect()), "band never covers locator hits")
		print("roster=", roster.get_child_count(), " scroll=", scroll.scroll_horizontal, " band=", band.get_global_rect())
	else:
		screen._board_scroll.scroll_vertical = 9000
		await frames()
		check(band.global_position.y < region.global_position.y, "fixed map scroll leaves band above it")
	model.enter_challenge_domain({"depth":2, "width":5, "carryEnemies":false}, null)
	await frames(8)
	check(screen.danmaku_band == band and band.is_visible_in_tree() and band.size.x >= 160, "same live band after domain change")
	print("band after domain, level ", level, " ", band.get_global_rect())
	host.queue_free()
	await frames()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--scale="): percent = int(arg.trim_prefix("--scale="))
	touch = "--touch-ui" in OS.get_cmdline_user_args()
	Input.emulate_touch_from_mouse = touch
	var settings := root.get_node("Settings")
	settings.config_path = "user://battle-interaction-%s.cfg" % OS.get_process_id()
	settings.reload()
	settings.set_value("font_scale", percent)
	root.size = Vector2i(960, 540)
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("battle", {"level":2, "map_seed":41, "official_run":false})
	battle = main.current_screen
	game = battle.game
	game.begin_setup(["platinum", "melan"])
	var actor: Dictionary = game.char_by_key.platinum
	actor.pos = {"y":2,"x":3}
	var enemy: Dictionary = game.spawn_enemy("slug", {"y":2,"x":4})
	var other: Dictionary = game.spawn_enemy("slug", enemy.pos.duplicate())
	for i in 100: game.log_line("行动记录 %d" % i, "play")
	actor.flags.dispatching = true
	game.phase = "dispatch"
	game.pending = {"type":"action", "char":actor}
	game.do_action("attack")
	await frames(15)
	check(game.pending.type == "attackTarget" and game.pending.targets.has(enemy), "actual legal attack choice")
	var pending: Dictionary = game.pending
	var map: Control = battle.map_view
	click(battle.board.find_child("FitTacticalMap", true, false))
	await frames()
	var fit := camera()
	var toggle: Button = battle.find_child("ToggleBattleLog", true, false)
	check(not battle.log_panel.is_visible_in_tree() and map._schematic, "narrow starts with full map available")
	click(toggle)
	await frames()
	check(battle.log_panel.is_visible_in_tree() and camera() == fit, "opening log preserves camera")
	var sc: ScrollContainer = battle.log_scroll
	wheel(sc.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP, 5)
	await frames()
	var at := sc.scroll_vertical
	check(at < sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page - 1 and camera() == fit, "log wheel stays in log")
	shot("log-open")
	click(toggle)
	await frames()
	click(toggle)
	await frames()
	check(sc.scroll_vertical == at, "log history offset survives folding")
	click(toggle)
	await frames()
	check(not battle.log_panel.is_visible_in_tree() and camera() == fit and is_same(game.pending, pending), "log close keeps choice and camera")
	shot("overview")
	print("log open/close camera ", fit, " -> ", camera(), " choice=", pending.type, " history=", at)
	# Distinguish two legal entities in one overview cell by their actual uid.
	var tile: Control = map._tiles[Vector2i(4, 2)]
	var choices: Array = tile.get_meta("summary").find_children("Overview_*", "Label", true, false)
	check(choices.size() >= 2, "co-located enemies have independent overview hits")
	click(tile.get_meta("summary").get_child(0))
	await frames()
	check(battle.map_info_layer.visible and is_same(pending, game.pending), "room opens an enlarged target list without committing")
	var cancel: Button = battle.map_info_layer.find_children("*", "Button", true, false).back()
	click(cancel)
	await frames()
	check(not battle.map_info_layer.visible and camera() == fit, "cancel enlarged targets retains overview")
	var hp_other: int = other.hp
	for choice: Label in choices:
		if choice.text.ends_with("#%d" % other.uid):
			click(choice)
			break
	await frames()
	check(other.hp < hp_other and is_equal_approx(map.zoom_factor, fit[1]) and map._schematic, "overview selects exact enemy without focusing")
	actor.flags.dispatching = true
	game.phase = "dispatch"
	game.pending = {"type":"action", "char":actor}
	game.do_action("attack")
	pending = game.pending
	var hp: int = enemy.hp
	click(battle.map_roster.get_node("Locate_platinum"))
	await frames()
	check(map.zoom_factor >= map.FOCUS_ZOOM and is_same(pending, game.pending) and enemy.hp == hp, "locator focuses without attacking")
	game.on_ability_activated(actor, actor.def.abilities[0])
	await frames(8)
	var target: Control = battle.unit_nodes["e:" + str(enemy.uid)]
	var notice: Control = battle._ability_panel
	check(is_instance_valid(notice) and not notice.get_global_rect().intersects(target.get_global_rect()), "ability clears target")
	shot("ability-target")
	var hits := []
	var count_attack := func(event):
		if event.kind == "attack": hits.append(event.number)
	game.presentation.connect(count_attack)
	click(target)
	await frames()
	check(enemy.hp < hp and hits.size() == 1 and not battle.unit_layer.visible, "one real attack during notice")
	print("focused attack hp ", hp, " -> ", enemy.hp, " attack events ", hits.size(), " zoom ", map.zoom_factor)
	game.presentation.disconnect(count_attack)
	await reader(actor)
	wheel(map.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN, 1)
	check(map.zoom_factor < map.FOCUS_ZOOM, "bare map wheel resumes")
	ordered_cut_ins(actor)
	root.size = Vector2i(1600, 920)
	await frames(12)
	click(battle.board.find_child("FitTacticalMap", true, false))
	await frames()
	var wide := camera()
	click(toggle)
	await frames()
	check(not battle.log_panel.is_visible_in_tree() and map.center.is_equal_approx(wide[0]) and is_equal_approx(map.zoom_factor, wide[1]) and map.size.x > Vector2(wide[2]).x, "wide fold gains width and preserves overview camera")
	click(toggle)
	await frames()
	check(camera() == wide, "wide dock restores identical camera and geometry")
	print("wide camera ", wide, " -> ", camera())
	main.queue_free()
	await frames()
	root.size = Vector2i(960, 540)
	await frames()
	await check_danmaku_band(1)
	await check_danmaku_band(2)
	print("BattleInteractionLayout ", root.size, " font ", percent, "%: ", checks, " checks, ", failures, " failed")
	quit(int(failures > 0))
