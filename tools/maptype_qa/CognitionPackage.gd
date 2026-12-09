extends Node
## Run the normal screens against disposable, funded profiles in a delivered private pack.
const Rewards := preload("res://Scripts/CognitionRewards.gd")
const Route := preload("res://Scripts/Cognition.gd")
const Light := preload("res://Scripts/FeedbackLight.gd")
const Store := preload("res://Scripts/ProfileStore.gd")

var main: Control
var folder: String
var lines: Array[String] = []
var failures := 0
var frames := {}

func check(ok: bool, message: String) -> bool:
	lines.append(("PASS " if ok else "FAIL ") + message)
	failures += int(not ok)
	return ok

func run(host: Control, dir: String, _flow: bool = true) -> int:
	main = host
	folder = dir
	if not is_inside_tree():
		main.add_child(self)
	DirAccess.make_dir_recursive_absolute(folder)
	var original := Profiles.store
	var old_config := Settings.config_path
	var config := "user://cognition-qa-" + Store.new_id() + ".cfg"
	Settings.config_path = config
	Settings.reload()
	if not OS.has_feature("mobile"):
		get_window().mode = Window.MODE_WINDOWED
		var desktop_size := Vector2i(960, 552) if not App.touch_ui() else Vector2i(1280, 720)
		get_window().size = desktop_size
		if "--font-150" in OS.get_cmdline_user_args():
			Settings.set_value("font_scale", 150)
	var path := "user://cognition-qa-" + Store.new_id() + ".json"
	Profiles.store = Store.new(path)
	var id: String = Profiles.store.create("认知模块验收").id
	check(Profiles.store.settle(Store.new_id(), id, 2000).ok, "fund isolated profile through a payout receipt")
	_resources()
	await _route(id)
	await _battle()
	var capture_size := str(get_viewport().get_texture().get_size())
	Profiles.store = original
	Settings.config_path = old_config
	Settings.reload()
	for file in [path, path + ".bak", config]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	var result := FileAccess.open(folder.path_join("result.json"), FileAccess.WRITE)
	result.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"),
		"platform": OS.get_name(), "touch": App.touch_ui(), "viewport": capture_size,
		"frame_stats": frames, "checks": lines, "failed": failures}, "\t"))
	result.close()
	print("COGNITION PACKAGE: %d checks, %d failed" % [lines.size(), failures])
	return int(failures > 0)

func _resources() -> void:
	var icon := Rewards.BOX.get_image()
	check(icon.get_size() == Vector2i(183, 183) and icon.detect_alpha() != Image.ALPHA_NONE
		and icon.get_used_rect().has_area(), "specified box decodes with alpha at 183 × 183")
	for texture: Texture2D in [Rewards.STAGE, Rewards.SHUTTER, Rewards.FLARE]:
		check(texture.get_image() != null and texture.get_width() > 500, "decodes " + texture.resource_path)
	for key: String in Rewards.STARS:
		var art := Rewards.operator_art(key)
		check(art != null and art.get_height() > 500 and art.get_image().detect_alpha() != Image.ALPHA_NONE,
			"pack contains transparent elite-zero portrait " + key)

func _route(id: String) -> void:
	main.show_screen("menu")
	await _frames()
	var menu: Control = main.current_screen
	var cognition := _button(menu, "认知模块")
	var coop := _button(menu, "局域网合作")
	check(coop.find_next_valid_focus() == cognition and coop.get_node(coop.focus_neighbor_bottom) == cognition,
		"menu order is LAN then cognition for Tab and directional focus")
	await _shot("01-menu")
	if not App.touch_ui():
		coop.grab_focus()
		_key(KEY_TAB)
		check(cognition.has_focus(), "keyboard Tab lands on cognition")
		await _shot("02-focus")
		coop.grab_focus()
		var joy := InputEventJoypadButton.new()
		joy.button_index = JOY_BUTTON_DPAD_DOWN
		joy.pressed = true
		get_viewport().push_input(joy, true)
		check(cognition.has_focus(), "controller D-pad lands on cognition")
		await _hover(cognition)
		await _shot("03-hover")
	await _tap(cognition)
	if not check(main.current_name == "cognition" and is_instance_valid(main.current_screen),
		"normal menu action opens cognition"):
		return
	var ui: Control = main.current_screen
	await _shot("04-route")
	for i in Route.STATIONS.size():
		var station: Dictionary = Route.STATIONS[i]
		var card: Control = ui.stations.get_child(i)
		var action := card.find_child("UnlockStation", true, false) as Button
		ui.scroll.ensure_control_visible(card)
		await _frames()
		await _tap(action)
		if not check(is_instance_valid(ui.overlay), "open station %02d through its claim button" % (i + 1)):
			return
		if station.has("operator"):
			check(ui.overlay.phase == Rewards.Phase.PREVIEW and Profiles.store.profile(id).cognition.stations == i,
				"recruitment confirmation precedes station write " + station.operator)
			await _tap(_button(ui.overlay, "确认招募"))
			if i == 0:
				await _shot("05-prelude")
				await _phase(ui.overlay, Rewards.Phase.RARITY)
				await _shot("06-rarity")
			await _reveal(ui, station.operator, "查看结果")
		check(ui.overlay.phase == Rewards.Phase.RESULT, "station receipt %02d" % (i + 1))
		await _tap(_button(ui.overlay, "确认结果"))
	await _shot("04b-box-ready")
	await _tap(ui.open_button)
	check(ui.overlay.phase == Rewards.Phase.PREVIEW and Profiles.store.profile(id).cognition.opened.is_empty(), "box preview precedes draw")
	await _shot("08-box-preview")
	await _tap(_button(ui.overlay, "开启全部 5 箱"))
	var saved: Dictionary = Store.new(Profiles.store.path).profile(id).cognition
	check(saved.boxes == 0 and saved.opened.size() == 5 and saved.opened.back() == "" and saved.unlocked.size() == 9,
		"five boxes already persisted together with four first-time recruits and one refund")
	for i in Route.BOX_POOL.size():
		check(ui.overlay.reveal_index == i, "sequential reveal %d" % (i + 1))
		await _reveal(ui, saved.opened[i], "查看结果" if i == 3 else "下一位")
	check(ui.overlay.rewards.size() == 5 and ui.overlay.rewards[4].orundum == Route.BOX_REFUND,
		"full result includes all four operators and the substitute material")
	await _shot("09-batch-result")
	await _tap(_button(ui.overlay, "确认结果"))
	check(ui.open_button.disabled and ui.inventory_count.text.contains("5 箱已开启"), "inventory depletion visible")
	await _tap(ui.history_button)
	await _shot("10-history")
	await _tap(_button(ui.overlay, "返回认知模块"))
	var skip_id: String = Profiles.store.create("跳过演出验收").id
	Profiles.store.settle(Store.new_id(), skip_id, 2000)
	for i in range(6):
		Profiles.store.unlock_cognition_station(skip_id, i)
	main.show_screen("menu")
	await _frames()
	await _tap(_button(main.current_screen, "认知模块"))
	ui = main.current_screen
	await _tap(ui.open_button)
	await _tap(_button(ui.overlay, "开启全部 2 箱"))
	await _tap(_button(ui.overlay, "跳过演出"))
	check(ui.overlay.phase == Rewards.Phase.RESULT and ui.overlay.rewards.size() == 2
		and Store.new(Profiles.store.path).profile(skip_id).cognition.opened.size() == 2,
		"skip immediately shows every saved reward")
	await _shot("11-skipped-result")
	await _tap(_button(ui.overlay, "确认结果"))

func _reveal(ui: Control, key: String, proceed: String) -> void:
	await _phase(ui.overlay, Rewards.Phase.OPERATOR)
	var btn: Button = ui.overlay.next_button
	for _i in 60:
		if btn.visible:
			break
		await get_tree().process_frame
	check(btn.visible and ui.overlay.entrants[ui.overlay.reveal_index].key == key, "on-screen elite-zero reveal " + key)
	await _shot("07-operator-" + key)
	await _tap(_button(ui.overlay, proceed))

func _battle() -> void:
	main.show_screen("battle", {"level": 1, "map_seed": 41, "official_run": true})
	var b = main.current_screen
	var game: Game = b.game
	game.begin_setup(["melan", "kroos"])
	game.phase = "play"
	game.modal = null
	game.pending = null
	game.emit_changed()
	game.enemies.clear()
	var unit: Dictionary = game.char_by_key["melan"]
	var enemy: Dictionary = game.spawn_enemy("slug", {"x": int(unit.pos.x) + 1, "y": unit.pos.y})
	enemy.hp = 2000
	enemy.shield = 2
	await _frames()
	check(not b.modal_layer.visible, "battle board is visible after deployment")
	await _tap(b.unit_nodes.get("c:melan"))
	await _shot("12-selected")
	check(b.selected != null and b.selected.ref.key == "melan", "battle unit selection enters the detail overlay")
	b._close_unit_details()
	await get_tree().create_timer(0.65).timeout
	frames["idle"] = await _sample_frames(game, unit, false)
	frames["skill_hits"] = await _sample_frames(game, unit, true)
	check(enemy.hp < 2000 and enemy.shield == 0 and frames.skill_hits.hit_frames > 0,
		"real drawn tactic hit changes authoritative HP and shield")
	var settle = b.settlement
	game.run_orundum = 20
	game.level_won = true
	game.emit_changed()
	await _shot("14-settlement")
	check(settle.result.get("ok", false) and b.find_child("SettlementStamp", true, false) != null, "paid settlement renders its reward")

func _sample_frames(game: Game, unit: Dictionary, with_hits: bool) -> Dictionary:
	var battle = main.current_screen
	var times: Array[float] = []
	var hits := 0
	var last := Time.get_ticks_usec()
	var next_hit := last
	for i in range(150):
		if with_hits and last >= next_hit:
			game.pending = null
			game.run_tactic(unit, unit.def.abilities[3])
			game.choose_tactic_dir("front")
			next_hit = last + 640000
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		if with_hits and battle.performance.canvas.effects.any(func(f): return f.kind == "hit" and f.age < Light.HIT_TIME):
			hits += 1
			if hits == 3:
				_save("13-live-skill-hit")
	times.sort()
	return {"samples": times.size(), "median_ms": snappedf(times[75], 0.01),
		"p95_ms": snappedf(times[142], 0.01), "hit_frames": hits}

func _phase(overlay: Control, expected: int) -> void:
	for _i in 120:
		if overlay.phase == expected:
			return
		await get_tree().process_frame
	check(false, "presentation phase timed out %d" % expected)

func _frames() -> void:
	for _i in 5:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	_save(file)

func _save(file: String) -> void:
	check(get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png")) == OK, file + " frame saved")

func _button(node: Node, label: String) -> Button:
	for item in node.find_children("*", "Button", true, false):
		if item.text == label and item.is_visible_in_tree():
			return item
	return null

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event, true)

func _hover(btn: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = btn.get_global_rect().get_center()
	get_viewport().push_input(motion, true)
	await _frames()

func _tap(btn: Control) -> void:
	if not check(is_instance_valid(btn) and btn.is_visible_in_tree(), "visible control available"):
		return
	await _hover(btn)
	var point := btn.get_global_rect().get_center()
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION if App.touch_ui() else 0
		mouse.position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		mouse.pressed = pressed
		get_viewport().push_input(mouse, true)
		if App.touch_ui():
			var touch := InputEventScreenTouch.new()
			touch.position = point
			touch.pressed = pressed
			get_viewport().push_input(touch, true)
	await _frames()
