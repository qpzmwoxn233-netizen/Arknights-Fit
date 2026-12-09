extends SceneTree
## --script res://Tests/MapRowLayoutTest.gd [-- --evidence] (evidence needs a renderer)

const Session := preload("res://Scripts/CoopSession.gd")
var output_dir := "res://docs/evidence/maptype/map"
const UPPER := Vector2i(1, 1)
const LOWER := Vector2i(1, 2)

var viewport: Viewport
var main: Control
var battle: Control
var settings: Node
var checks := 0
var failures := 0
var evidence := false
var records := []
var scenario := ""
var finished_cases := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", scenario, " ", label)
	return ok

func frames(n := 5) -> void:
	for i in n:
		await process_frame

func snap(file: String) -> void:
	if evidence:
		RenderingServer.force_draw(false)
		var img := viewport.get_texture().get_image()
		check(img != null and img.save_png(output_dir.path_join(file + ".png")) == OK, file)

func values(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]

func geometry(stage: String) -> void:
	var map: Control = battle.map_view
	var gap: int = 42 if map else battle.board.get_theme_constant("separation")
	var floors := {}
	var actual := {}
	for cell: Vector2i in battle._fx_rooms:
		var tile: Control = battle._fx_rooms[cell]
		var r := tile.get_global_rect()
		var logical := tile.get_rect() if map else Rect2(r.position - battle.board.global_position, r.size)
		if map:
			check(logical.is_equal_approx(map._rects[cell]), "%s panel/drawing %s" % [stage, cell])
			check((map._rects[cell] as Rect2).size.y >= tile.get_combined_minimum_size().y, "visible content minimum")
		check(battle._fx_project(cell, Vector2(0.5, 0.5)).distance_to(r.get_center()) < 0.2, "FX center")
		var row: Array = floors.get(cell.y, [])
		row.append(logical)
		floors[cell.y] = row
		actual["%d-%d" % [cell.y, cell.x]] = {"layout":values(logical), "viewport":values(r)}
	var ys := floors.keys()
	ys.sort()
	var next_top := -INF
	for y in ys:
		var top: float = floors[y][0].position.y
		if next_top != -INF:
			check(absf(top - next_top) < 0.1, "%s floor %d gap; expected %s got %s" % [stage,y,next_top,top])
		var bottom := top
		for r: Rect2 in floors[y]:
			check(is_equal_approx(top, r.position.y), "same floor aligned")
			bottom = maxf(bottom, r.end.y)
		next_top = bottom + gap
	if evidence:
		records.append({"case":scenario, "stage":stage, "font_percent":settings.value("font_scale"),
			"zoom":map.zoom_factor if map else 1.0, "gap":gap, "viewport_size":[viewport.size.x, viewport.size.y],
			"clip":values(map.get_global_rect() if map else battle._board_scroll.get_global_rect()), "rooms":actual})

func pointer(point: Vector2, touch: bool, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.position = point
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	click.pressed = down
	click.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
	viewport.push_input(click, true)
	if touch:
		var tap := InputEventScreenTouch.new()
		tap.position = point
		tap.pressed = down
		viewport.push_input(tap, true)

func point_input(point: Vector2, touch: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	viewport.push_input(motion, true)
	pointer(point, touch, true)
	pointer(point, touch, false)

func scroll_to_target(scroll: ScrollContainer, control: Control, touch: bool) -> void:
	var clip := scroll.get_global_rect().grow(-12)
	for attempt in 45:
		var target := control.get_global_rect().get_center()
		if clip.has_point(target):
			return
		var delta := clampf(target.y - clip.get_center().y, -180, 180)
		var start := Vector2(clip.position.x + 5, clip.get_center().y)
		if touch:
			pointer(start, true, true)
			var drag := InputEventScreenDrag.new()
			drag.relative = Vector2(0, -delta)
			drag.position = start + drag.relative
			var motion := InputEventMouseMotion.new()
			motion.device = InputEvent.DEVICE_ID_EMULATION
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.position = drag.position
			motion.relative = drag.relative
			viewport.push_input(motion, true)
			viewport.push_input(drag, true)
			pointer(drag.position, true, false)
		else:
			var wheel := InputEventMouseButton.new()
			wheel.position = start
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN if delta > 0 else MOUSE_BUTTON_WHEEL_UP
			wheel.pressed = true
			viewport.push_input(wheel, true)
			wheel.pressed = false
			viewport.push_input(wheel, true)
		await frames(2)

func hit(control: Control, touch: bool) -> void:
	var map: Control = battle.map_view
	var clip: Control = map if map else battle._board_scroll
	if not map:
		await scroll_to_target(battle._board_scroll, control, touch)
	elif not clip.get_global_rect().has_point(control.get_global_rect().get_center()):
		# Pan a visible blank patch to bring the target inside the map viewport.
		var mid := clip.get_global_rect().get_center()
		var delta := mid - control.get_global_rect().get_center()
		var down := InputEventMouseButton.new()
		down.position = mid
		down.button_index = MOUSE_BUTTON_LEFT
		down.button_mask = MOUSE_BUTTON_MASK_LEFT
		down.pressed = true
		viewport.push_input(down, true)
		var drag := InputEventMouseMotion.new()
		drag.position = mid + delta
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		viewport.push_input(drag, true)
		down.pressed = false
		down.button_mask = 0
		down.position = drag.position
		viewport.push_input(down, true)
		await frames()
	var p := control.get_global_rect().get_center()
	if check(clip.get_global_rect().has_point(p) and viewport.get_visible_rect().has_point(p), "reachable " + str(control.name)):
		if control.name == "TaskDetails":
			print(scenario, " ", "touch" if touch else "mouse", " viewport=", viewport.get_visible_rect(), " clip=", clip.get_global_rect(), " button=", control.get_global_rect(), " tap=", p)
			if settings.value("font_scale") == 150:
				snap(scenario + "-lower-button")
		point_input(p, touch)
	await frames()

func map_case(continuous: bool) -> void:
	main.show_screen("battle", {"level":2 if continuous else 0, "map_seed":41, "roster":["melan","kroos","greyy","fang"]})
	battle = main.current_screen
	var g: Game = battle.game
	g.begin_setup(["melan","kroos"])
	var sample: Dictionary
	for room in g.rooms:
		if not room.tasks.is_empty():
			sample = room.tasks[0].duplicate(true)
			break
	if not continuous:
		g.enter_challenge_domain({"depth":2,"width":5}, null)
	var upper: Dictionary = g.room(UPPER.y, UPPER.x)
	var lower: Dictionary = g.room(LOWER.y, LOWER.x)
	upper.tasks.clear()
	lower.tasks.clear()
	var task := sample.duplicate(true)
	task.merge({"id":"lower-test","name":"下层补给","guardLocked":false}, true)
	lower.tasks.append(task)
	var lower_enemy: Dictionary = g.spawn_enemy("slug", {"y":LOWER.y,"x":LOWER.x})
	battle.banner_layer.hide()
	var map: Control = battle.map_view
	var moved: Dictionary = g.front_chars()[0]
	for percent in [100,125,150]:
		scenario = ("continuous" if continuous else "ordinary") + "-%d" % percent
		settings.set_value("font_scale", percent)
		check(settings.value("font_scale") == percent, "actual setting")
		if percent > 100:
			var existing: Control = battle._fx_rooms[LOWER]
			await frames()
			check(is_same(existing, battle._fx_rooms[LOWER]), "live font change on existing controls")
			geometry("font-only")
		g.emit_changed()
		await frames()
		if map:
			map.center_on(LOWER)
			await frames()
		var baseline: float = battle._fx_rooms[UPPER].size.y
		for title in ["清理路障", "将应急电源送到本层另一端的补给站", "启动备用终端"]:
			var extra := sample.duplicate(true)
			extra.merge({"id":"row-%s" % upper.tasks.size(), "name":title}, true)
			upper.tasks.append(extra)
		var home: Dictionary = moved.pos.duplicate()
		moved.pos = {"y":UPPER.y, "x":UPPER.x}
		g.emit_changed()
		await frames(8)
		if map:
			var target: Rect2 = battle._fx_rooms[LOWER].get_global_rect()
			var clip: Rect2 = map.get_global_rect()
			check(clip.has_point(target.get_center()) and absf(map.world.global_position.x - clip.position.x) < 1, "lower left room stays in view on insertion")
		geometry("added")
		var upper_tile: Control = battle._fx_rooms[UPPER]
		check(upper_tile.size.y > baseline, "added tasks + unit enlarge floor")
		var wrapped := false
		for label: Label in upper_tile.find_children("*", "Label", true, false):
			if label.text == "将应急电源送到本层另一端的补给站":
				wrapped = label.get_line_count() > 1 and label.size.y >= label.get_minimum_size().y
				check(label.get_theme_font_size("font_size") == roundi((19.0 if continuous else 24.0) * percent / 100), "actual task font px")
		check(wrapped, "task name wraps at final column width")
		var settled := upper_tile.get_rect()
		await frames(5)
		check(settled.is_equal_approx(upper_tile.get_rect()), "settled across additional frames")
		if map:
			map.center_on(UPPER)
			await frames()
			while map.zoom_factor / 1.16 >= map.COMPACT_ZOOM and upper_tile.get_global_rect().size.y > map.size.y - 24:
				map.step_zoom(-1)
				await frames()
		else:
			battle._board_scroll.scroll_vertical = 0
			await frames()
		snap(scenario + "-tasks")
		if map:
			map.fit_board()
			await frames()
			geometry("fit")
			check(map._schematic and map.get_global_rect().grow(1).encloses(map.world.get_global_rect()), "whole board incl. last floor")
			map.center_on(LOWER)
			await frames()
			check(not map._schematic, "near detail restored")
		var lower_tile: Control = battle._fx_rooms[LOWER]
		var touch: bool = root.get_node("App").touch_ui()
		await hit(lower_tile.find_child("TaskDetails", true, false), touch)
		check(battle.task_detail_layer.visible and battle.task_detail_layer.get_meta("task", {}).get("id") == "lower-test", "lower task detail")
		print(scenario, " opened=", battle.task_detail_layer.visible, " id=", battle.task_detail_layer.get_meta("task", {}).get("id"))
		if percent == 150:
			snap(scenario + "-lower-open")
		battle.close_task_detail()
		await hit(battle.unit_nodes["e:" + str(lower_enemy.uid)], touch)
		check(battle.unit_layer.visible and battle.selected.ref.uid == lower_enemy.uid, "lower enemy id")
		battle._close_unit_details()
		upper.tasks.clear()
		moved.pos = home
		g.emit_changed()
		await frames(8)
		geometry("removed")
		check(is_equal_approx(battle._fx_rooms[UPPER].size.y, baseline), "original height restored")
		if percent == 150:
			var extras := []
			for i in 12:
				extras.append(g.spawn_enemy("slug", {"y":UPPER.y, "x":UPPER.x}))
			g.emit_changed()
			await frames(8)
			check(battle._fx_rooms[UPPER].size.y > baseline, "unit-only wrap enlarges row")
			geometry("units-only")
			for enemy in extras:
				g.enemies.erase(enemy)
			g.emit_changed()
			await frames(8)
			check(is_equal_approx(battle._fx_rooms[UPPER].size.y, baseline), "unit-only height restored")
	if map:
		scenario = "continuous-resize"
		var width: float = battle._fx_rooms[UPPER].size.x
		viewport.size = Vector2i(1320, 880)
		await frames(8)
		check(battle._fx_rooms[UPPER].size.x < width, "window resize updates column width")
		geometry("narrow")
		viewport.size = Vector2i(1920, 1080)
		await frames()
	finished_cases += 1

func coop_case() -> void:
	scenario = "coop-3-seats"
	var session := Session.new()
	for seat in range(1, 4):
		session.add_seat(seat, "地图席%d" % seat)
		check(session.set_roster(seat, Session.Rules.DEFAULT_ROSTER), "confirm roster")
	check(session.start(1, "easy", 402), "start")
	for seat in range(1, 4):
		var choices: Array = session.view(seat).setup
		check(session.deploy(seat, [choices[0].key, choices[1].key]), "deploy")
	main.show_screen("coop", {"official_run":false})
	main.current_screen._render(session.view(1))
	battle = main.current_screen.battle
	await frames(8)
	var map: Control = battle.map_view
	map.fit_board()
	await frames(8)
	geometry("fit")
	check(map.world.get_child_count() == 15 and map._rects.size() == 15, "15 rooms")
	check(map._links == session.game.map_links(), "exact authoritative links")
	var seams := []
	for edge in map._links:
		if edge[0].y != edge[1].y:
			seams.append(edge[0].x)
	seams.sort()
	check(seams == [1,5], "two L seam stairs")
	for x in range(6,11):
		check(not map._rects.has(Vector2i(x,2)), "empty fourth region")
	check(map.get_global_rect().grow(1).encloses(map.world.get_global_rect()), "all three regions fit")
	snap("coop-three-fit")
	map.center_on(LOWER)
	await frames()
	geometry("near")
	var tile: Control = battle._fx_rooms[LOWER]
	var task: Dictionary = battle.game.room(2,1).tasks[0]
	await hit(tile.find_child("TaskDetails", true, false), true)
	check(battle.task_detail_layer.visible and battle.task_detail_layer.get_meta("task", {}).get("id") == task.id, "C region task identity")
	battle.close_task_detail()
	var enemies: Array = battle.game.enemies.filter(func(e): return e.pos.y == LOWER.y)
	if check(not enemies.is_empty(), "C region enemy present"):
		var enemy: Dictionary = enemies[0]
		map.center_on(Vector2i(enemy.pos.x, enemy.pos.y))
		await frames()
		await hit(battle.unit_nodes["e:" + str(enemy.uid)], false)
		check(battle.unit_layer.visible and battle.selected.ref.uid == enemy.uid, "C region enemy identity")
	finished_cases += 1

func small_board() -> void:
	var map: Control = load("res://Scripts/TacticalMap.gd").new()
	viewport.add_child(map)
	map.size = Vector2(1200, 450)
	map.configure([{"x":1,"y":1}, {"x":2,"y":1}], [])
	for x in [1,2]:
		var tile := PanelContainer.new()
		for key in ["detail","summary"]:
			var label := Label.new()
			label.text = "房间 1-%d" % x
			tile.add_child(label)
			tile.set_meta(key, label)
		map.add_room(Vector2i(x,1), tile)
	map.center_on(Vector2i(2,1))
	await frames()
	var clip := map.get_global_rect()
	var world: Rect2 = map.world.get_global_rect()
	check(clip.encloses(world) and clip.get_center().distance_to(world.get_center()) < 0.1, "two-room board centered on both short axes")
	map.size.x = 500
	await frames()
	world = map.world.get_global_rect()
	check(absf(world.end.x - map.get_global_rect().end.x) < 1, "resize right edge focus")
	map.center_on(Vector2i(1,1))
	check(absf(map.world.global_position.x - map.global_position.x) < 1, "left edge focus")
	map.fit_board()
	await frames()
	check(map.get_global_rect().encloses(map.world.get_global_rect()), "small map fits after edge focus")
	map.queue_free()

func _run() -> void:
	Input.emulate_touch_from_mouse = root.get_node("App").touch_ui()
	settings = root.get_node("Settings")
	settings.config_path = "user://map-row-test-%d.cfg" % OS.get_process_id()
	root.get_node("Sfx").enabled = false
	evidence = OS.get_cmdline_user_args().has("--evidence")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence-dir="):
			output_dir = arg.trim_prefix("--evidence-dir=")
	if evidence and DisplayServer.get_name() == "headless":
		printerr("Capture requires a rendering display")
		quit(1)
		return
	if evidence:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	if DisplayServer.get_name() == "headless":
		var sub := SubViewport.new()
		root.add_child(sub)
		viewport = sub
	else:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		viewport = root
	viewport.size = Vector2i(1920, 1080)
	viewport.notify_mouse_entered()
	await small_board()
	main = load("res://Scenes/Main.tscn").instantiate()
	viewport.add_child(main)
	await frames()
	await map_case(true)
	await map_case(false)
	await coop_case()
	check(finished_cases == 3, "continuous, ordinary and three-seat cases reached completion")
	if evidence and failures == 0:
		var output := FileAccess.open(output_dir.path_join("rectangles.json"), FileAccess.WRITE)
		output.store_string(JSON.stringify(records, "\t"))
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	main.queue_free()
	if viewport != root:
		viewport.queue_free()
	await create_timer(0.4).timeout
	print("MapRowLayout: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
