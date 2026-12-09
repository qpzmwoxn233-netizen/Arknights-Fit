extends SceneTree

const Store := preload("res://Scripts/ProfileStore.gd")
const Route := Store.Cognition
const Rules := preload("res://Scripts/SquadRules.gd")
const STARTERS := preload("res://Scripts/CoopRules.gd").DEFAULT_ROSTER
var path := "user://cognition-test-%s.json" % Store.new_id()
var checks := 0
var failures := 0
var touch := false
var dimensions := Vector2i(1600, 920)
var shot := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, caption: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", caption)

func _frames() -> void:
	for _i in 6:
		await process_frame

func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_move(point)
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
		mouse.position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		mouse.pressed = pressed
		root.push_input(mouse, true)
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = pressed
			root.push_input(finger, true)
	await _frames()

func _drag_route(scroll: ScrollContainer) -> void:
	var start := scroll.get_global_rect().get_center()
	_move(start)
	var press := InputEventScreenTouch.new()
	press.position = start
	press.pressed = true
	root.push_input(press, true)
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse.pressed = true
	mouse.position = start
	root.push_input(mouse, true)
	for i in range(1, 5):
		var drag := InputEventScreenDrag.new()
		drag.position = start - Vector2(35 * i, 0)
		drag.relative = Vector2(-35, 0)
		_move(drag.position, drag.relative, true)
		root.push_input(drag, true)
		await process_frame
	press = InputEventScreenTouch.new()
	press.position = start - Vector2(140, 0)
	root.push_input(press, true)
	mouse = InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = press.position
	root.push_input(mouse, true)
	await _frames()

func _move(point: Vector2, relative := Vector2.ZERO, down := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
	motion.position = point
	motion.relative = relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(motion, true)

func _overlay_button(ui: Control, label: String) -> Button:
	for node in ui.overlay.find_children("*", "Button", true, false):
		if node.text == label and node.is_visible_in_tree():
			return node
	return null

func _run() -> void:
	var Rewards = load("res://Scripts/CognitionRewards.gd")
	var keep_fixture := false
	var reopen := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--cognition-reopen":
			reopen = true
		elif arg.begins_with("--cognition-case="):
			var id := arg.trim_prefix("--cognition-case=")
			if not Store._id_ok(id):
				printerr("Invalid cognition case ID")
				quit(1)
				return
			path = "user://cognition-test-%s.json" % id
			keep_fixture = true
	if reopen:
		_check_restart()
		return
	var profiles := root.get_node("Profiles")
	var original: Store = profiles.store
	var settings := root.get_node("Settings")
	var config: String = settings.config_path
	settings.config_path = path + ".cfg"
	settings.set_value("font_scale", 100)
	touch = root.get_node("App").touch_ui()
	Input.emulate_touch_from_mouse = touch
	root.notify_mouse_entered()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			dimensions = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.begins_with("--evidence-shot="):
			shot = arg.trim_prefix("--evidence-shot=")
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = dimensions
	var accounts := Store.new(path)
	var a: String = accounts.create("长泉镇甲").id
	var saved_id := Store.new_id()
	var legacy_keys := STARTERS.duplicate()
	legacy_keys[6] = "chen"
	var run_id := Store.new_id()
	accounts.settle(run_id, a, 45)
	var legacy := accounts._data.duplicate(true)
	legacy.version = 3
	legacy.revision += 1
	legacy.profiles[a].erase("cognition")
	legacy.profiles[a].squads[saved_id] = {"name": "旧陈编队", "keys": legacy_keys}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	accounts = Store.new(path)
	profiles.store = accounts
	_check(accounts.warning.is_empty() and accounts.profile(a).orundum == 45 and accounts.squad(a, saved_id).keys == legacy_keys, "V3 migrates without changing balance or stored lineup")
	_check(accounts.profile(a).cognition.seed == Store.new(path).profile(a).cognition.seed, "migration seed stays stable before first commit")
	_check(Rules.candidates([]).size() == 8 and Rules.valid(STARTERS, []), "eight starter candidates form a valid roster")
	for i in range(8, 20):
		var key: String = GameData.DATA.CHARACTERS[i].key
		_check(Route.is_locked(key, []) == (i < 17), "lock is correct for position %d (%s)" % [i + 1, key])
	_check(not accounts.save_squad(a, "", "试图绕过", legacy_keys).ok, "store rejects a new locked roster")
	_check(not accounts.unlock_cognition_station(a, 1).ok and accounts.profile(a).orundum == 45, "cannot skip a station")
	var b: String = accounts.create("长泉镇乙").id
	_check(not accounts.unlock_cognition_station(b, 0).ok and not accounts.open_cognition_box(b, 0).ok, "empty account cannot purchase or draw")
	accounts.select_profile(a)
	var blocked_slot := (path + ".bak" if accounts._slot == path else path) + ".tmp"
	DirAccess.make_dir_absolute(blocked_slot)
	_check(not accounts.unlock_cognition_station(a, 0).ok and accounts.profile(a).orundum == 45
		and Store.new(path).profile(a).cognition.stations == 0, "failed disk commit rolls back station and debit together")
	DirAccess.remove_absolute(blocked_slot)
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("team", {"preset_id": saved_id})
	_check(main.current_screen.go_btn.disabled, "legacy preset is visible and blocked in solo")
	main.current_screen._start()
	_check(main.current_name == "team", "solo action rechecks a locked preset")
	main.current_screen._mode(true)
	_check(not main.current_screen.picker.card_buttons.has("chen"), "locked operator absent from solo picker")
	main.show_screen("coop", {"official_run": false})
	var coop: Control = main.current_screen
	var port := 32000 + OS.get_process_id() % 20000
	_check(coop.lan.host("127.0.0.1", port, "认知测试", "房主", 2, 1).is_empty(), "local lobby starts")
	coop.roster_pick.select(1)
	coop.roster_pick.item_selected.emit(1)
	_check(coop._roster_confirm.disabled and coop._lobby_start_button.disabled and coop._roster_summary.text.contains("尚未解锁"), "LAN shows and blocks the locked legacy preset")
	coop.lan.close()

	main.show_screen("cognition")
	var ui: Control = main.current_screen
	await _frames()
	var action: Button = ui.stations.get_child(0).find_child("UnlockStation", true, false)
	_check(ui.scroll.get_global_rect().encloses(action.get_global_rect()), "first station action fits inside the horizontal route")
	_check(ui.get_global_rect().encloses(ui.open_button.get_global_rect()) and ui.get_global_rect().encloses(ui.following.get_global_rect()), "inventory and scroll controls fit inside the viewport")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(shot) == OK, "source viewport screenshot")
	await _click(action)
	_check(ui.overlay.phase == Rewards.Phase.PREVIEW and accounts.profile(a).orundum == 45, "direct recruit waits for confirmation")
	await _click(_overlay_button(ui, "取消"))
	_check(accounts.unlocked_operators(a).is_empty() and ui.overlay == null, "cancelling direct recruit leaves the roster untouched")
	await _click(action)
	await _click(_overlay_button(ui, "确认招募"))
	_check(accounts.profile(a).orundum == 5 and accounts.unlocked_operators(a) == ["platinum"], "UI purchase debits 40 and unlocks Platinum once")
	await create_timer(Rewards.PRELUDE + 0.10).timeout
	_check(ui.overlay.phase == Rewards.Phase.RARITY, "rarity is revealed before the operator name")
	await create_timer(Rewards.RARITY_HOLD + 0.23).timeout
	_check(ui.overlay.phase == Rewards.Phase.OPERATOR, "operator is revealed after rarity")
	await _click(_overlay_button(ui, "查看结果"))
	await _click(_overlay_button(ui, "确认结果"))
	_check(accounts.unlock_cognition_station(a, 0).get("repeat", false) and accounts.profile(a).orundum == 5, "station retry is idempotent")
	_check(accounts.settle(run_id, a, 45).ok and accounts.profile(a).orundum == 5, "legacy settlement retry preserves signed balance")
	if touch:
		ui.scroll.scroll_horizontal = 0
		await _drag_route(ui.scroll)
		_check(ui.scroll.scroll_horizontal > 0 and accounts.profile(a).cognition.stations == 1, "touch drag scrolls the route without unlocking a station")
	else:
		await _click(ui.following)
		_check(ui.scroll.scroll_horizontal > 0, "mouse can navigate to later stations")
	var revision := int(accounts._data.revision)
	var dev: Button = ui.find_child("DevOrundum", true, false)
	if OS.has_feature("editor"):
		_check(dev != null and accounts.profile(a).orundum == 5, "DEV action available in editor")
		await _click(dev)
		_check(ui.confirm.visible and accounts._data.revision == revision, "DEV shows confirmation before writing")
		ui.confirm.hide()
		ui.confirm.confirmed.emit()
		_check(accounts.profile(a).orundum == 105, "confirmed DEV grant uses signed receipts")
		var adj := Store.new_id()
		_check(accounts.grant_orundum(a, -6, "QA debit", adj).ok and accounts.grant_orundum(a, -6, "QA debit", adj).get("repeat", false), "DEV debit is idempotent by receipt")
		_check(not accounts.grant_orundum(a, -100, "QA floor").ok and accounts.profile(a).orundum == 99, "DEV debit cannot lower the balance below zero")
		_check(accounts._data.receipts[adj].kind == "dev" and accounts._data.receipts[adj].reason == "QA debit", "DEV receipt stores source and reason")

	var funding := Store.new_id()
	accounts.settle(funding, a, 1500)
	ui._refresh()
	await _frames()
	action = ui.stations.get_child(1).find_child("UnlockStation", true, false)
	ui.scroll.ensure_control_visible(action)
	await _frames()
	await _click(action)
	_check(accounts.profile(a).cognition.boxes == 1, "station adds a box without opening it")
	await _click(_overlay_button(ui, "确认结果"))
	var before_box: Dictionary = accounts.profile(a).cognition
	var expected := Route.draw_box(before_box.duplicate(true))
	await _click(ui.open_button)
	_check(accounts.profile(a).cognition.opened.is_empty(), "box preview does not consume inventory")
	await _click(_overlay_button(ui, "开启 1 箱"))
	_check(accounts.profile(a).cognition.opened == [expected] and accounts.profile(a).cognition.boxes == 0 and ui.status.text.contains(ui.defs[expected].name), "UI opens one seeded box and names the reward")
	await _click(_overlay_button(ui, "跳过演出"))
	_check(ui.overlay.phase == Rewards.Phase.RESULT and ui.overlay.rewards.size() == 1, "skipping preserves the result")
	await _click(_overlay_button(ui, "确认结果"))
	_check(accounts.open_cognition_box(a, 0).get("repeat", false) and accounts.profile(a).cognition.pool.size() == 3, "box retry leaves pool unchanged")
	var balance_before: int = accounts.profile(a).orundum
	var net := 0
	for i in range(2, Route.STATIONS.size()):
		var station: Dictionary = Route.STATIONS[i]
		net += int(station.get("refund", 0)) - int(station.cost)
		_check(accounts.unlock_cognition_station(a, i).ok, "unlock route station %d" % (i + 1))
	_check(accounts.profile(a).orundum == balance_before + net, "refund stations debit price and return the listed amount")
	_check(Rules.valid(legacy_keys, accounts.unlocked_operators(a)) and accounts.squad(a, saved_id).keys == legacy_keys, "direct unlock restores original preset without editing")
	var pending := (path + ".bak" if accounts._slot == path else path) + ".tmp"
	DirAccess.make_dir_absolute(pending)
	_check(not accounts.open_cognition_boxes(a, 1, 3).ok and accounts.profile(a).cognition.opened == [expected]
		and Store.new(path).profile(a).cognition.boxes == 4, "batch failure commits no draw or receipt")
	DirAccess.remove_absolute(pending)
	_check(accounts.open_cognition_boxes(a, 1, 3).operators.size() == 3, "three boxes commit in one write")
	_check(accounts.open_cognition_boxes(a, 1, 3).get("repeat", false)
		and not accounts.open_cognition_boxes(a, 2, 3).ok, "batch retry and partial overlap do not consume inventory")
	var drained: Dictionary = accounts.profile(a).cognition
	_check(drained.pool.is_empty() and drained.opened.all(func(key): return drained.opened.count(key) == 1) and drained.unlocked.size() == 9, "all nine unlocked once, box pool exhausted")
	var balance_after: int = accounts.profile(a).orundum
	ui._refresh()
	await _frames()
	await _click(ui.open_button)
	await _click(_overlay_button(ui, "开启 1 箱"))
	_check(accounts.profile(a).cognition.opened.back() == ""
		and accounts.profile(a).orundum == balance_after + Route.BOX_REFUND
		and ui.status.text.contains("箱池已空，返还 %d 合成玉" % Route.BOX_REFUND), "empty pool pays and displays the substitute")
	_check(ui.overlay.phase == Rewards.Phase.RESULT and ui.overlay.rewards[0].orundum == Route.BOX_REFUND, "material-only results do not play recruitment")
	await _click(_overlay_button(ui, "确认结果"))
	await _click(ui.history_button)
	var labels: Array[Node] = ui.overlay.find_children("*", "Label", true, false)
	_check(ui.overlay.phase == Rewards.Phase.HISTORY and labels.any(func(label): return label.text == "材料")
		and labels.any(func(label): return label.text == "合成玉　+%d" % Route.BOX_REFUND),
		"history distinguishes redeemed materials from operators")
	await _click(_overlay_button(ui, "返回认知模块"))
	_check(accounts.profile(b).orundum == 0 and accounts.unlocked_operators(b).is_empty(), "other account receives no rewards")
	var final := Store.new(path)
	var expected_profile := accounts.profile(a)
	var reloaded := final.profile(a)
	_check(final.warning.is_empty() and final.profile(b).orundum == 0 and reloaded.orundum == expected_profile.orundum
		and final.squad(a, saved_id).keys == legacy_keys, "reopen retains balances, accounts and the original preset")
	var expected_state: Dictionary = expected_profile.cognition
	var reloaded_state: Dictionary = reloaded.cognition
	_check(reloaded_state.stations == expected_state.stations and reloaded_state.boxes == expected_state.boxes
		and reloaded_state.seed == expected_state.seed and reloaded_state.opened == expected_state.opened
		and reloaded_state.pool == expected_state.pool and reloaded_state.unlocked == expected_state.unlocked,
		"reopen retains inventory, seed, draw history and remaining pool")
	var tampered := final._data.duplicate(true)
	tampered.profiles[a].cognition.pool.append("yunji")
	_check(not final._valid(tampered), "validator rejects a tampered remaining pool")
	tampered = final._data.duplicate(true)
	tampered.receipts.erase(Route.receipt_id(a, "box", 0))
	_check(not final._valid(tampered), "validator requires even zero-value draw receipts")
	var game := Game.new()
	game.cognition_unlocked = []
	game.choose_relic("r3")
	var choices := STARTERS.duplicate()
	game._extra_recruit(choices)
	_check(choices.size() == 8, "Baize cannot recruit a locked operator outside the roster")
	game.cognition_unlocked = ["chen"]
	game._extra_recruit(choices)
	_check(choices.size() == 9 and choices.back() == "chen", "Baize can recruit the unlocked operator outside the roster")

	profiles.store = original
	main.queue_free()
	settings.config_path = config
	settings.reload()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await _frames()
	DirAccess.remove_absolute(path + ".cfg")
	if not keep_fixture:
		_remove_fixture()
	print("Cognition %s %s: %d checks, %d failed" % [dimensions, "touch" if touch else "mouse", checks, failures])
	quit(int(failures > 0))

func _check_restart() -> void:
	var store := Store.new(path)
	var player := store.profile(store.active_id())
	_check(store.warning.is_empty() and store.ids().size() == 2 and not player.is_empty(), "new process reads the previous profile slots")
	if not player.is_empty():
		var progress: Dictionary = player.cognition
		_check(progress.stations == 12 and progress.boxes == 0 and progress.unlocked.size() == 9
			and progress.opened.size() == 5 and progress.opened.back() == "" and progress.pool.is_empty(),
			"new process reads completed route, five opening records and empty inventory")
		var balance: int = player.orundum
		_check(store.open_cognition_box(store.active_id(), 4).get("repeat", false)
			and store.profile(store.active_id()).orundum == balance, "new process cannot repeat the fallback payout")
	_remove_fixture()
	print("Cognition restart: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))

func _remove_fixture() -> void:
	for target in [path, path + ".bak"]:
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
