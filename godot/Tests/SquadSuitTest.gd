extends SceneTree
## Optional -- --case-id=<32 hex digits> then --case-id=<same> --reopen in a second process.
const Rules := preload("res://Scripts/SquadRules.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
const Progression := preload("res://Tests/CognitionFixture.gd")
const DEFAULT := Progression.HISTORICAL_ROSTER
const SAVED := ["melan", "rope", "kaleido", "kroos", "fang", "greyy", "hibisc", "glaze"]
const LEGACY := ["melan", "rope", "kaleido", "kroos", "fang", "greyy", "hibisc", "platinum"]

var checks := 0
var failures := 0
var shots := ""

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func screenshot(name_: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 3:
		await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(shots.path_join(name_ + ".png")) == OK, name_)

func _run() -> void:
	var case_id := Store.new_id()
	var reopen := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case-id="):
			case_id = arg.trim_prefix("--case-id=")
		elif arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg == "--reopen":
			reopen = true
	if not Store._id_ok(case_id):
		quit(1)
		return
	var path := "user://squad-suit-%s.json" % case_id
	var store := Store.new(path)
	if reopen:
		var account := store.active_id()
		var records := store.squads(account)
		check(records.size() == 2 and store.profile(account).get("orundum") == 45 and store.warning.is_empty(), "新进程从双槽载入余额 45 和两支编队")
		check(records.values().any(func(e): return e.name == "旧黑桃队" and e.keys == SAVED), "新进程读回原队名及修复名单")
		check(records.values().any(func(e): return e.name == "常备队" and e.keys == DEFAULT), "新进程读回另一支队原名单")
	else:
		if not await _exercise(store):
			check(false, "编队流程未运行到结束")
	print("SquadSuitTest PID %d: %d checks, %d failed" % [OS.get_process_id(), checks, failures])
	quit(int(failures > 0))

func _exercise(store: Store) -> bool:
	check(Rules.inspect_roster(DEFAULT).counts == {"S": 3, "H": 2, "C": 2, "D": 1} and Rules.valid(DEFAULT), "默认及 AI 名单 ♠3 ♥2 ♣2 ♦1")
	var four_hearts := ["hibisc", "snakek", "makiri", "wayfarer", "rope", "fang", "glaze", "kroos"]
	check(not Rules.valid(four_hearts) and Rules.invalid_slots(four_hearts) == [3], "红桃第 4 名同样超限")
	var account: String = store.ensure_active().id
	check(Progression.unlock_through(store, account, 10, true), "通过路径领取白金、旅骨和镜匠")
	store.settle(Store.new_id(), account, 45)
	var old_id: String = store.save_squad(account, "", "旧黑桃队", SAVED).id
	var good_id: String = store.save_squad(account, "", "常备队", DEFAULT).id
	var snapshot := store._data.duplicate(true)
	snapshot.revision += 1
	snapshot.profiles[account].squads[old_id].keys = LEGACY
	var file := FileAccess.open(store._slot, FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshot))
	file.close()
	store = Store.new(store.path)
	check(store.squad(account, old_id).keys == LEGACY and store.profile(account).orundum == 45 and store.warning.is_empty(), "旧档四黑桃八人原样载入，余额 45")
	check(store.squad(account, good_id).keys == DEFAULT, "同档另一支合法预设可读")
	var rejected := store.save_squad(account, old_id, "旧黑桃队", LEGACY)
	check(not rejected.ok and rejected.error.contains("第 8 槽 · 白金") and Rules.invalid_slots(LEGACY) == [7], "保存边界拒绝超限，标记白金所在第 8 槽")
	var profiles := root.get_node("Profiles")
	var original: Store = profiles.store
	profiles.store = store
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("team", {"preset_id": old_id})
	var team: Control = main.current_screen
	check(team.go_btn.disabled, "旧编队的预设出战按钮禁用")
	team._start()
	check(main.current_name == "team", "出战回调再次校验旧编队")
	await screenshot("legacy-preset")
	main.show_screen("team", {"preset_id": good_id})
	team = main.current_screen
	check(not team.go_btn.disabled, "同档另一支合法旧预设可直接选用")
	team.go_btn.pressed.emit()
	check(main.current_name == "battle" and main.current_screen.game.roster == DEFAULT, "同档常备队可独立开局")
	main.show_screen("coop")
	var lobby: Control = main.current_screen
	var port := 32000 + OS.get_process_id() % 20000
	if lobby.lan.host("127.0.0.1", port, "编队测试", "房主", 2, 1).is_empty():
		for i in lobby.roster_pick.item_count:
			if lobby.roster_pick.get_item_metadata(i).id == old_id:
				lobby.roster_pick.select(i)
				lobby.roster_pick.item_selected.emit(i)
		check(lobby._chosen_roster() == LEGACY and lobby._roster_confirm.disabled and lobby._lobby_start_button.disabled
			and lobby._roster_summary.text.contains("♠ 4/3") and lobby._roster_summary.text.contains("白金"), "合作选择旧预设显示四黑桃和白金，确认及开始按钮禁用")
		await screenshot("coop-legacy-preset")
		lobby._leave()
	else:
		check(false, "编队 UI 用例未能建立本地 ENet 房间")
	main.show_screen("squads")
	var archive: Control = main.current_screen
	archive._edit(old_id)
	var picker: Control = archive.editor
	check(archive.save_btn.disabled and picker.picked == LEGACY and picker.status.text.contains("白金"), "修复页可查看原来的八人和超限成员")
	check(picker.suit_label.text.contains("♠ 4/3") and picker.suit_label.text.contains("♦ 1/3"), "旧队四花色显示实数")
	await screenshot("legacy-editor")
	picker.card_buttons.platinum.pressed.emit()
	picker.card_buttons.platinum.pressed.emit()
	check(picker.picked == LEGACY.slice(0, 7) and picker.status.text.contains("♠黑桃已满"), "移除白金后再次点选第四名黑桃仍被拒绝")
	picker.card_buttons.glaze.pressed.emit()
	check(picker.picked == SAVED and not archive.save_btn.disabled, "换入方片安比尔恢复保存")
	archive.save_btn.pressed.emit()
	await process_frame
	store.reload()
	check(store.squad(account, old_id).keys == SAVED and store.squad(account, good_id).keys == DEFAULT, "按原 ID 保存并重载，只改变修复的队伍")
	main.show_screen("team", {"preset_id": old_id})
	team = main.current_screen
	check(not team.go_btn.disabled, "修复后的预设可直接出战")
	team.go_btn.pressed.emit()
	check(main.current_name == "battle" and main.current_screen.game.roster == SAVED, "预设进入实际战斗的名单匹配")
	var battle_game: Game = main.current_screen.game
	var mirror: Dictionary = battle_game.char_by_key.kaleido
	mirror._active.a5 = true
	check(battle_game.char_suits(mirror).size() == 4 and Rules.inspect_roster(battle_game.roster).counts == {"S": 3, "H": 1, "C": 2, "D": 2}, "镜匠响应四种花色，编队仍只计一名黑桃")
	main.show_screen("team", {"manual": true})
	team = main.current_screen
	for key in SAVED.slice(0, 7):
		team.picker.card_buttons[key].pressed.emit()
	var white: Button = team.picker.card_buttons.platinum
	var sc: ScrollContainer = team.picker.grid.get_parent()
	for _frame in 3:
		await process_frame
	sc.ensure_control_visible(white)
	for _frame in 3:
		await process_frame
	check(sc.get_global_rect().encloses(white.get_global_rect()), "第四名黑桃的加入按钮已滚入可点击区域")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = white.get_global_rect().get_center()
		root.push_input(click, true)
	check(team.go_btn.disabled and team.picker.picked == SAVED.slice(0, 7) and team.picker.status.text.contains("♠黑桃已满"), "手选玫兰莎、暗索、镜匠后拒绝第四名黑桃白金")
	await process_frame
	sc.ensure_control_visible(white)
	await screenshot("manual-fourth-spade")
	team.picker.card_buttons.melan.pressed.emit()
	team.picker.card_buttons.platinum.pressed.emit()
	check(team.picker.picked.has("platinum") and not team.picker.picked.has("melan"), "满花色时可移除已有成员，白金可替代玫兰莎")
	team.picker.card_buttons.glaze.pressed.emit()
	var manual_keys: Array = team.picked.duplicate()
	check(not team.go_btn.disabled and Rules.valid(manual_keys), "手选补入方片恢复出战")
	team.go_btn.pressed.emit()
	check(main.current_name == "battle" and main.current_screen.game.roster == manual_keys and main.current_screen.game.setup_choices.all(func(c): return c.def_key in manual_keys), "手选开局和首发候选均来自已确认的八人")
	main.queue_free()
	profiles.store = original
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await create_timer(0.25).timeout
	return true
