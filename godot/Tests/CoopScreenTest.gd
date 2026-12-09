extends SceneTree

const Store := preload("res://Scripts/ProfileStore.gd")
const SquadRules := preload("res://Scripts/SquadRules.gd")
const DEFAULT_ROSTER := preload("res://Scripts/CoopRules.gd").DEFAULT_ROSTER
const Progression := preload("res://Tests/CognitionFixture.gd")

var checks := 0
var failures := 0
var main: Control

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL COOP SCREEN ", description)

func _frames(count := 3) -> void:
	for _i in count:
		await process_frame

func _run() -> void:
	root.size = Vector2i(1600,920)
	# Keep the lobby menus in Godot's viewport for the injected input events.
	root.gui_embed_subwindows = true
	var music: Node = root.get_node("Music")
	root.get_node("Sfx").enabled = false
	var settings := root.get_node("Settings")
	var original_settings_path: String = settings.config_path
	settings.config_path = "user://coop-screen-test-%d.cfg" % OS.get_process_id()
	settings.reload()
	var profiles := root.get_node("Profiles")
	var original_store = profiles.store
	profiles.store = Store.new("user://coop-screen-profiles-%s.json" % Store.new_id())
	profiles.store.ensure_active()
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _frames()
	_click(_find_text(main.current_screen, "局域网合作", true))
	await _frames()
	_check(main.current_name == "coop", "点击主菜单进入局域网合作")
	if main.current_name != "coop":
		_finish(profiles, original_store, settings, original_settings_path)
		return
	var screen: Control = main.current_screen
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--turn-peer="):
			var role_port := arg.trim_prefix("--turn-peer=").split(",")
			await _turn_peer(screen, role_port[0], int(role_port[1]))
			screen.lan.close()
			_finish(profiles, original_store, settings, original_settings_path)
			return
	_save_screenshot("coop-lobby")
	root.size = Vector2i(900,520)
	await _frames()
	_save_screenshot("coop-lobby-narrow")
	root.size = Vector2i(1600,920)
	await _frames()
	_check(main.current_name == "coop" and screen.lan.state == "closed", "主菜单入口载入空闲局域网面板")
	_check(screen.find_child("CoopConnectionStatus",true,false) != null and _has_text(screen,"绑定网卡 / IP") and _has_text(screen,"主持机 IPv4"),
		"房间面板提供可见绑定地址和手动加入地址")
	var port := 32000 + OS.get_process_id() % 20000
	_check(screen.slot_pick.value == 1 and screen.ai_pick.value == 0, "默认单席且无 AI")
	var bind_error: String = screen.lan.host("127.0.0.1",port,"界面烟测","Host",1,0)
	_check(bind_error.is_empty(), "单人席位主持房间在回环接口启动")
	if bind_error.is_empty():
		await _frames()
		_save_screenshot("coop-host-ready")
		_check(screen._lobby_start_button.is_visible_in_tree() and not screen._lobby_start_button.disabled, "房主开局按钮常驻可操作")
		_check(profiles.store.squads(profiles.store.active_id()).is_empty() and _roster_caption(screen) == "默认合作编队"
			and screen.roster_pick.item_count == 2, "空档案可用默认和手动编队")
		_check(screen._roster_summary.text == "每种花色最多 3 名　♠ 2/3　♥ 2/3　♣ 2/3　♦ 2/3", "合作默认队显示四种基础花色计数")
		var over_limit := ["melan", "rope", "kaleido", "platinum", "fang", "kroos", "hibisc", "glaze"]
		screen.lan.send("start", {"level":1, "difficulty":"easy", "seed":31, "roster":over_limit})
		_check(screen.lan.session.stage == "lobby" and screen.status.text.contains("♠黑桃已满"), "主机开始请求也拒绝四黑桃")
		_check(screen.level_pick.item_count == 3 and screen.level_pick.get_item_id(1) == 2
			and screen.level_pick.get_item_id(2) == Game.Longspring.ID
			and await _choose_option(screen.level_pick, 0) and screen.level_pick.get_selected_id() == 1, "关卡下拉映射切尔诺伯格、龙门外环和长泉镇")
		root.size = Vector2i(900,520)
		await _frames()
		_save_screenshot("coop-host-ready-narrow")
		_check(root.get_visible_rect().encloses(screen._lobby_start_button.get_global_rect()), "窄屏开始按钮在可视区域")
		root.size = Vector2i(1600,920)
		await _frames()
		if not await _start_and_deploy(screen, DEFAULT_ROSTER, "空档案", ""):
			_finish(profiles, original_store, settings, original_settings_path)
			return
		root.size = Vector2i(900,520)
		await _frames()
		_save_screenshot("coop-battle-narrow")
		_check(screen.lan.session.stage == "planning" and screen.battle != null and screen.battle.performance != null, "合作开局进入单人战斗视图")
		_check(screen.find_child("LevelBackdrop",true,false) != null and screen.find_child("Room_1_1",true,false) != null
			and screen.find_child("CoopRoomMap",true,false) == null, "合作战斗复用单人地图和背景")
		_check(screen.battle.game != screen.lan.session.game and screen.battle.game.hand.size() == screen.lan.session.hands[1].size(), "合作画面读取席位快照")
		_check(String(music.current_path).ends_with("chernobog.ogg"), "切尔诺伯格实际开局及 BGM")
		var profile_id: String = profiles.store.active_id()
		var other_id: String = profiles.store.create("另一个测试档案").id
		_lose_after_one_kill(screen)
		screen._settlement.retry()
		_check(screen._settlement.profile_id == profile_id and screen._settlement.result.get("ok",false) and
			profiles.store.profile(profile_id).orundum == 3 and profiles.store.profile(other_id).orundum == 0,
			"正式合作败北只为开局绑定的主持档案入账一次")
		screen._leave()
		await _frames()
		_check(screen.lan.state == "closed" and String(music.current_path).ends_with("menu.ogg"), "关闭合作房释放 ENet 并恢复主界面 BGM")
		main.show_screen("coop",{"official_run":false})
		await _frames()
		var preview: Control = main.current_screen
		_check(preview.lan.host("127.0.0.1",port,"调试验证","Host",1,0).is_empty(), "关闭后可重新监听同一端口")
		preview.lan.send("set_roster",{"roster":DEFAULT_ROSTER})
		preview.lan.send("start",{"level":2,"difficulty":"easy","seed":401})
		await create_timer(0.45).timeout
		preview.lan.send("deploy",{"keys":preview.battle.game.setup_choices.slice(0,2).map(func(c): return c.def_key)})
		await create_timer(0.45).timeout
		_lose_after_one_kill(preview)
		_check(not preview._settlement.eligible and preview._settlement.result.is_empty() and
			profiles.store.profile(other_id).orundum == 0, "调试合作完成终局也不入账")
		preview._leave()
		# The start button remains visible with unoccupied seats and AI.
		for ai_count in [1, 3]:
			_check(preview.lan.host("127.0.0.1", port, "AI房间", "Host", 4, ai_count).is_empty(), "房主与 %d AI 可主持" % ai_count)
			await _frames()
			_check(preview._lobby_start_button.is_visible_in_tree() and not preview._lobby_start_button.disabled,
				"房主与 %d AI 的开始按钮不受空席影响" % ai_count)
			var entries: GridContainer = preview.find_child("RoomSeats", true, false)
			var in_order := is_instance_valid(entries) and entries.get_child_count() == 4
			if in_order:
				for number in 4:
					in_order = in_order and _has_text(entries.get_child(number), "席 %d　" % (number + 1))
			_check(in_order, "四席以固定顺序显示，包括等待加入的空位")
			_save_screenshot("coop-ai-%d" % ai_count)
			preview._leave()
		await _saved_squad_runs(preview, profiles.store, port)
		await _guest_run(preview, port)
		await _both_levels_all_sizes(preview, port)
	else:
		printerr("COOP SCREEN LOOPBACK ", bind_error)
	_finish(profiles, original_store, settings, original_settings_path)

func _finish(profiles: Node, original_store: Store, settings: Node, original_settings_path: String) -> void:
	if is_instance_valid(main):
		main.queue_free()
	profiles.store = original_store
	settings.config_path = original_settings_path
	settings.reload()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await create_timer(0.25).timeout
	await _frames()
	print("CoopScreen: %d checks, %d failed" % [checks,failures])
	quit(int(failures > 0))

func _saved_squad_runs(screen: Control, store: Store, port: int) -> void:
	var profile_id := store.active_id()
	var keys := SquadRules.candidates().map(func(d): return d.key)
	var custom_roster := keys.slice(0, 8)
	custom_roster.reverse()
	var spare_roster := keys.slice(1, 9)
	_check(Progression.unlock_through(store, profile_id, 4), "真实路径解锁自定义编队所用的陈")
	var first := store.save_squad(profile_id, "", "测试自定义甲", custom_roster)
	var second := store.save_squad(profile_id, "", "测试自定义乙", spare_roster)
	store.reload()
	var saved := store.squads(profile_id)
	var squad_ids := saved.keys()
	_check(first.ok and second.ok and squad_ids.size() == 2, "隔离档案重新读取两支已保存编队")
	if not first.ok or not second.ok or squad_ids.size() != 2:
		return
	var selected_id: String = squad_ids[1]
	var selected_name: String = saved[selected_id]["name"]
	var selected_roster := custom_roster if selected_id == first.id else spare_roster
	_check(selected_roster != DEFAULT_ROSTER, "自定义编队与默认八人名单不同")
	for use_saved in [true, false]:
		var label := "已存档案／自定义" if use_saved else "已存档案／默认"
		screen.binding.set_item_metadata(0, "127.0.0.1")
		screen.host_port.text = str(port)
		screen.slot_pick.value = 4
		screen.ai_pick.value = 1
		await _frames()
		_click(_find_text(screen, "创建房间", true))
		await _frames()
		_check(screen.lan.state == "listening" and screen.lan.view.seats.size() == 2, label + "通过创建房间按钮以 2/4 席开房")
		var expected_items := 4 if use_saved else 3
		var list_ready: bool = is_instance_valid(screen.roster_pick) and screen.roster_pick.item_count == expected_items
		_check(list_ready and _roster_caption(screen) == "默认合作编队",
			label + "打开本席携带名单，默认项排在首位")
		if not list_ready:
			return
		var pick: OptionButton = screen.roster_pick
		_check(await _choose_option(screen.level_pick, 1), label + "通过关卡下拉菜单选择龙门外环")
		_check(await _choose_option(pick, expected_items - 2) and _roster_caption(screen) == selected_name,
			label + "通过下拉菜单选中已存编队")
		if use_saved:
			# Delete a preceding record and publish a changed seat list to rebuild the lobby.
			_check(store.delete_squad(profile_id, squad_ids[0]).ok, "移除下拉框前一支编队")
			screen.lan.session.seats[4].name = "AI 刷新"
			screen.lan._publish(true)
			await _frames()
			_check(screen.roster_pick != pick and screen.roster_pick.item_count == 3 and _roster_caption(screen) == selected_name,
				"大厅刷新后以 ID 保留已选编队")
		else:
			_check(await _choose_option(pick, 0) and _roster_caption(screen) == "默认合作编队",
				"有已存编队时仍能重新选默认合作编队")
		var suffix := "-saved-squad" if use_saved else "-saved-default"
		_save_screenshot("coop-host-ready" + suffix)
		await _start_and_deploy(screen, selected_roster if use_saved else DEFAULT_ROSTER, label, suffix)
		screen._leave()
		await _frames()

func _start_and_deploy(screen: Control, roster: Array, label: String, suffix: String) -> bool:
	_click(screen._lobby_start_button)
	var session = screen.lan.session
	var setup_ready := await _wait_until(func(): return session != null and session.stage == "setup" and is_instance_valid(screen.battle) and screen.battle.game.phase == "setup")
	_check(setup_ready, label + "点击开始游戏后进入单人部署弹窗")
	if not setup_ready:
		return false
	_save_screenshot("coop-deploy" + suffix)
	await _frames()
	var choices: Array = screen.battle.game.setup_choices
	var candidate_keys := choices.map(func(c): return c.key)
	_check(screen.battle.game.roster == roster and screen.lan.view.roster == roster, label + "本席名单和快照匹配所选八人")
	_check(candidate_keys.size() == 4 and choices.all(func(c): return roster.has(c.def_key) and c.seat == screen.lan.slot)
		and choices.all(func(c): return session.game.char_by_key[c.key].def_key == c.def_key),
		label + "四名首发候选来自所选名单，且与部署界面一致")
	var picked: Array = []
	for candidate in choices.slice(0, 2):
		_click(_find_text(screen.battle.modal_layer, candidate.def.name, false))
		picked.append(candidate.key)
		await _frames()
	var go := _find_text(screen.battle.modal_layer, "开始挑战", true) as Button
	_check(go != null and not go.disabled and screen.battle.setup_picked == picked, label + "点击两张首发卡使开始挑战可用")
	var pane: ScrollContainer = go.get_parent().get_parent().get_parent()
	pane.ensure_control_visible(go)
	await _frames()
	_click(go)
	var entered := await _wait_until(func(): return screen.lan.view.stage == "planning" and screen.battle.game.phase != "setup")
	var deployed: bool = entered and session.game.round == 1 \
		and picked.all(func(key): return session.game.char_by_key[key].on_field)
	_check(deployed, label + "点击开始挑战后主机部署所选两人并进入第 1 轮出牌")
	_save_screenshot("coop-battle" + suffix)
	return deployed

func _roster_caption(screen: Control) -> String:
	var pick: OptionButton = screen.roster_pick
	return pick.get_item_text(pick.selected) if is_instance_valid(pick) and pick.selected >= 0 else ""

func _wait_until(predicate: Callable, timeout_ms := 8000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return predicate.call()

func _both_levels_all_sizes(screen: Control, port: int) -> void:
	for level in [1, 2]:
		for size in range(1, 5):
			var label := "关卡 %d · %d 席" % [level, size]
			if not screen.lan.host("127.0.0.1", port, label, "甲", size, size - 1).is_empty():
				_check(false, label + "主持失败")
				return
			await _frames()
			screen.level_pick.select(screen.level_pick.get_item_index(level))
			screen.difficulty_pick.select(1)
			var suffix := "-level%d-seats%d" % [level, size]
			if await _start_and_deploy(screen, DEFAULT_ROSTER, label, suffix):
				var g: Game = screen.battle.game
				_check(g.level_id == level and g.difficulty == "normal" and g.core_max == 20 * size,
					label + "实际关卡、难度和共享核心正确")
				for seat in screen.lan.view.seats:
					var team := g.chars.filter(func(c): return c.on_field and c.seat == seat and not g.is_summon(c))
					_check(team.size() == 2 and team.all(func(c): return c.pos == g.coop_spawn(seat)),
						label + "本区可见席位 %d 的两名首发" % seat)
				if level == 1 and size == 4:
					await _two_rounds([screen])
			screen._leave()
			await _frames()

func _guest_run(host: Control, port: int) -> void:
	_check(host.lan.host("127.0.0.1", port, "双人编队", "甲", 2, 0).is_empty(), "双真人开房")
	var store: Store = root.get_node("Profiles").store
	var host_id := store.active_id()
	var guest_profile := store.create("来宾独立档案")
	_check(Progression.unlock_through(store, guest_profile.id, 10, true), "仅来宾账号解锁镜匠和白金")
	var keys := ["melan", "rope", "kaleido", "kroos", "fang", "greyy", "hibisc", "glaze"]
	store.save_squad(guest_profile.id, "", "乙的本机预设", keys)
	var guest: Control = load("res://Scripts/CoopScreen.gd").new()
	root.add_child(guest)
	guest.setup(main, {"official_run":false})
	guest.lan.join("127.0.0.1", port, "乙")
	var joined := await _wait_until(func(): return guest.lan.state == "connected" and is_instance_valid(guest.roster_pick) and host.lan.view.seats.size() == 2)
	_check(joined, "来宾经 ENet 进入自己设备的编队页")
	if joined:
		_check(host._lobby_start_button.disabled and not guest._lobby_start_button.visible, "房主等待来宾编队")
		var captions := range(host.roster_pick.item_count).map(func(i): return host.roster_pick.get_item_text(i))
		_check(guest.roster_pick.get_item_text(1) == "乙的本机预设" and not captions.has("乙的本机预设"), "来宾预设来自本机账号，房主刷新后仍用自己的预设")
		var invalid := keys.duplicate()
		invalid[7] = "platinum"
		var notices := []
		guest.lan.notice.connect(notices.append)
		guest.lan.send("set_roster", {"roster": invalid})
		var denied := await _wait_until(func(): return notices.any(func(n): return n.contains("♠黑桃已满")))
		_check(denied and not host.lan.session.seats[2].roster_ready and host._lobby_start_button.disabled,
			"来宾经 ENet 提交第四名黑桃白金，主机拒收并回传具体原因")
		print("ENet guest roster reply: ", notices)
		var manual: int = guest.roster_pick.item_count - 1
		guest.roster_pick.select(manual)
		guest.roster_pick.item_selected.emit(manual)
		for key in keys.slice(0, 7):
			guest._manual_picker.card_buttons[key].pressed.emit()
		guest._manual_picker.card_buttons.platinum.pressed.emit()
		_check(guest._manual_picker.status.text.contains("♠黑桃已满") and guest._roster_confirm.disabled,
			"来宾本地手选同样拦截第四名黑桃")
		guest._manual_picker.card_buttons.glaze.pressed.emit()
		_check(not guest._roster_confirm.disabled and guest._chosen_roster() == keys, "来宾可独立手动选择八名不同干员")
		guest._roster_confirm.pressed.emit()
		var ready := await _wait_until(func(): return not host._lobby_start_button.disabled)
		_check(ready, "房主收到来宾的编队进度")
		if ready:
			host._lobby_start_button.pressed.emit()
			var setup := await _wait_until(func(): return is_instance_valid(host.battle) and is_instance_valid(guest.battle))
			_check(setup, "两席收到独立部署界面")
			if setup:
				_check(host.battle.game.roster == DEFAULT_ROSTER and guest.battle.game.roster == keys, "房主和来宾各自收到已选名单")
				for screen in [guest, host]:
					var picks: Array = screen.battle.game.setup_choices
					_check(picks.size() == 4 and picks.all(func(c): return c.seat == screen.lan.slot), "候选只包含本席的实例")
					screen.battle.setup_picked = picks.slice(0,2).map(func(c): return c.key)
					screen.battle._refresh_modal()
					var go := _find_text(screen.battle.modal_layer, "开始挑战", true) as Button
					if is_instance_valid(go):
						go.pressed.emit()
					if screen == guest:
						_check(await _wait_until(func(): return _has_text(guest.battle.modal_layer, "本席首发已确认") and _has_text(host.battle.modal_layer, "首发已确认")), "先确认的一席等待，房主可见首发进度")
				_check(await _wait_until(func(): return host.lan.view.stage == "planning" and guest.lan.view.stage == "planning"), "双端部署完成后同时进入第一轮")
				await _two_rounds([host, guest])
	guest.lan.close()
	guest.queue_free()
	store.select_profile(host_id)
	host._leave()
	await _frames()

func _two_rounds(humans: Array) -> void:
	var host: Control = humans[0]
	for number in [1, 2]:
		for screen in humans:
			var ready := await _wait_until(func(): return screen.lan.view.round == number and screen.lan.view.current_slot == screen.lan.slot and not screen.battle.end_btn.disabled, 45000)
			_check(ready, "第 %d 轮席位 %d 获得输入权" % [number, screen.lan.slot])
			if not ready:
				return
			for id in screen.lan.view.seats:
				var draw: Dictionary = screen.lan.view.round_draws[id]
				_check(draw.base == 4 and draw.extra >= 0, "各席可查本轮基础四张与额外补牌张数")
			var turn: int = screen.lan.view.turn_id
			screen.battle.end_btn.pressed.emit()
			while screen.lan.view.turn_id == turn and screen.lan.view.current_slot == screen.lan.slot:
				var progressed := await _wait_until(func(): return screen.lan.view.turn_id != turn or screen.lan.view.current_slot != screen.lan.slot or screen.battle.game.phase == "discard")
				if not progressed:
					_check(false, "结束个人回合后应交棒或进入弃牌步骤")
					return
				if screen.lan.view.turn_id != turn or screen.lan.view.current_slot != screen.lan.slot:
					break
				var revision: int = screen.lan.view.choice_revision
				screen.battle._on_card_clicked(0)
				if not await _wait_until(func(): return screen.lan.view.choice_revision != revision):
					_check(false, "本席手动弃牌得到受理")
					return
	var complete := await _wait_until(func(): return host.lan.view.round >= 3 and host.lan.view.current_slot == 1, 45000)
	_check(complete and host.lan.session.enemy_rounds == 2, "两轮后恰好两个敌方回合，第三轮交给一席")
	print("round UI: seats=", host.lan.view.seats.size(), " humans=", humans.size(), " round=", host.lan.view.round, " enemy rounds=", host.lan.session.enemy_rounds)

func _choose_option(pick: OptionButton, index: int) -> bool:
	_click(pick)
	await _frames()
	var popup := pick.get_popup()
	if not popup.visible:
		return false
	for _i in popup.item_count:
		var focused := popup.get_focused_item()
		if focused == index:
			break
		_press_key(KEY_DOWN if focused < index else KEY_UP)
	_press_key(KEY_ENTER)
	await _frames()
	return not popup.visible and pick.selected == index

func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func _click(control: Control) -> void:
	if not is_instance_valid(control):
		return
	var point := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)

func _find_text(node: Node, value: String, button: bool) -> Control:
	if (node is Button if button else node is Label) and node.is_visible_in_tree() and node.text == value:
		return node
	for child in node.get_children():
		var found := _find_text(child, value, button)
		if found != null:
			return found
	return null

func _lose_after_one_kill(screen: Control) -> void:
	var game: Game = screen.lan.session.game
	var actor: Dictionary = game.frontline_roles()[0]
	var enemy: Dictionary = game.spawn_enemy("slug",actor.pos)
	game.damage_enemy(enemy,999,{"source":actor})
	game.lose_hp(actor,game.core_hp)
	game.emit_changed()

func _save_screenshot(name: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			var path := arg.trim_prefix("--shots=").path_join(name + ".png")
			root.get_viewport().get_texture().get_image().save_png(path)
			return

func _has_text(node: Node, value: String) -> bool:
	if (node is Label or node is Button or node is LineEdit) and String(node.get("text")).contains(value):
		return true
	for child in node.get_children():
		if _has_text(child,value):
			return true
	return false

# Launch two instances with -- --turn-peer=host,PORT and --turn-peer=guest,PORT.
func _turn_peer(screen: Control, role: String, port: int) -> void:
	var host := role == "host"
	var lines: Array = []
	screen.lan.danmaku_line.connect(lines.append)
	print("turn UI ", role, " pid=", OS.get_process_id(), " port=", port)
	if host:
		_check(screen.lan.host("127.0.0.1", port, "个人回合", "甲", 2, 0).is_empty(), "房主监听")
		if not await _arrived(func(): return screen.lan.view.seats.get(2, {}).get("roster_ready", false), "来宾已确认编队"):
			return
		screen.lan.send("start", {"level":1, "difficulty":"easy", "seed":712, "roster":DEFAULT_ROSTER})
	else:
		screen.lan.join("127.0.0.1", port, "乙")
		if not await _arrived(func(): return screen.lan.state == "connected", "来宾连入房间"):
			return
		screen.lan.send("set_roster", {"roster":DEFAULT_ROSTER})
	if not await _arrived(func(): return is_instance_valid(screen.battle), "进入部署"):
		return
	screen.lan.send("deploy", {"keys":screen.battle.game.setup_choices.slice(0, 2).map(func(c): return c.def_key)})
	if not await _arrived(func(): return screen.lan.view.stage == "planning", "进入第一席回合"):
		return
	if host:
		await _turn_host(screen, lines)
	else:
		await _turn_guest(screen, port)

func _arrived(predicate: Callable, label: String) -> bool:
	var ok := await _wait_until(predicate)
	_check(ok, label)
	if ok:
		print("OK ", label)
	return ok

func _cover(screen: Control) -> ColorRect:
	var cover := ColorRect.new()
	cover.name = "InputBlockingPresentationFixture"
	cover.color = Color(0.06, 0.14, 0.24, 0.82)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.battle.banner_layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	title.text = "强制演出遮挡测试"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return cover

func _turn_host(screen: Control, lines: Array) -> void:
	var session = screen.lan.session
	if not await _arrived(func(): return lines.any(func(line): return line.contains("旁观席就绪")), "旁观席弹幕抵达"):
		return
	var cover := _cover(screen)
	if not await _arrived(func(): return not screen.lan.view.timer_running, "房主当前席实际遮罩暂停"):
		return
	_click(screen.battle.end_btn)
	_check(session.current_slot == 1, "遮罩拦下真实结束按钮点击")
	cover.hide()
	if not await _arrived(func(): return screen.lan.view.timer_running, "房主撤下遮罩恢复"):
		return
	_click(screen.battle.end_btn)
	if not await _arrived(func(): return session.current_slot == 2, "真实按钮交棒"):
		return
	# Set up the seven-second point without waiting thirteen real seconds.
	session.remaining_ms = 7000
	screen.lan._publish(true)
	cover.show()
	if not await _arrived(func(): return not screen.lan.view.timer_running, "来宾已有遮罩，交棒后立即上报"):
		return
	var paused: int = session.remaining_ms
	cover.hide()
	await create_timer(0.48).timeout
	print("host clear, guest covered: ", paused, " -> ", session.remaining_ms, " ms")
	_check(not screen.lan.view.timer_running and session.remaining_ms == paused and paused >= 6000,
		"房主先播完，来宾遮罩仍保留约七秒")
	if not await _arrived(func(): return lines.any(func(line): return line.contains("查阅完成")), "收到来宾查阅记录"):
		return
	var actor: Dictionary = session.game.frontline_roles()[0]
	actor.flags.dispatching = true
	session.game.pending = {"type":"shieldPick", "char":actor, "amount":2}
	session.game.phase = "dispatch"
	var rev: int = session.choice_revision
	screen.lan._publish(true)
	if not await _arrived(func(): return session.choice_revision > rev, "房主受理来宾选目标"):
		return
	print("accepted target: ", session.remaining_ms, " ms")
	_check(session.remaining_ms >= 19000, "目标选择回满")
	screen.lan._publish(true)
	await create_timer(0.65).timeout
	session.remaining_ms = 2600
	screen.lan._publish(true)
	if not await _arrived(func(): return not session.seats[2].online, "来宾按剩余时间断开"):
		return
	if not await _arrived(func(): return session.seats[2].takeover, "来宾掉线托管"):
		return
	if not await _arrived(func(): return session.seats[2].online and not session.seats[2].takeover, "重连点击停止托管已受理"):
		return
	session.game.coop_rewards[2] = [{"card":Game.make_card({"r":4}), "assigned":null}]
	session.game.level_won = true
	if not await _arrived(func(): return screen.lan.view.stage == "over", "来宾领完后进入结算单"):
		return
	_check(session.game.coop_rewards.get(2, []).is_empty(), "房主确认席位奖励已领完")
	await create_timer(0.65).timeout

func _click_own_actor(screen: Control) -> void:
	var actor: Dictionary = screen.battle.game.chars.filter(func(c): return c.on_field and c.seat == screen.lan.slot)[0]
	screen.battle.focus_character(actor.key)
	await _frames()
	_click(screen.battle.unit_nodes["c:" + actor.key])
	await _frames()

func _turn_guest(screen: Control, port: int) -> void:
	var bar = screen._turn_bar
	_check(bar.caption.text.contains("甲") and screen.battle.end_btn.disabled and not screen.battle.hand_box._interactive,
		"来宾看到当前玩家名，手牌和结束键只读")
	await _frames()
	_click(bar.draw_button)
	await _frames()
	_check(screen.battle.map_info_layer.visible and screen.lan.view.round_draws[1].base == 4 and screen.lan.view.round_draws[2].base == 4,
		"旁观席可查看两席轮初基础与额外牌数")
	screen.battle.close_info_overlay()
	await _click_own_actor(screen)
	_check(screen.battle.unit_layer.visible, "旁观席可点开角色详情")
	screen.battle.close_info_overlay()
	var cover := _cover(screen)
	screen._danmaku.open_editor()
	await _frames()
	screen._danmaku._edit.text = "旁观席就绪"
	_click(_find_text(screen._danmaku, "发送", true))
	if not await _arrived(func(): return screen.lan.view.current_slot == 2 and not screen.lan.view.timer_running and screen.lan.view.remaining_ms <= 7000, "来宾看到权威暂停"):
		return
	var frozen: float = bar.progress.value
	await create_timer(0.9).timeout
	_save_screenshot("guest-covered")
	print("guest covered: ", frozen, " -> ", bar.progress.value, " ms")
	_check(bar.progress.value == frozen and frozen >= 6000, "来宾遮罩期间烧条冻结")
	cover.hide()
	if not await _arrived(func(): return screen.lan.view.timer_running, "来宾撤下实际遮罩"):
		return
	await _click_own_actor(screen)
	var before: int = screen.lan.view.remaining_ms
	var revision: int = screen.lan.view.choice_revision
	await create_timer(1.1).timeout
	print("guest reading: ", before, " -> ", screen.lan.view.remaining_ms, " ms")
	_check(screen.battle.unit_layer.visible and screen.lan.view.timer_running and screen.lan.view.choice_revision == revision
		and before - screen.lan.view.remaining_ms > 600, "当前席读图鉴继续扣时")
	_save_screenshot("guest-inspector")
	screen.battle.close_info_overlay()
	screen.lan.send_danmaku("查阅完成")
	if not await _arrived(func(): return screen.battle.game.pending != null and screen.battle.game.pending.get("type") == "shieldPick", "收到合法目标步骤"):
		return
	await _click_own_actor(screen)
	if not await _arrived(func(): return screen.lan.view.choice_revision > revision and screen._turn_bar.progress.value > 19000, "合法目标后的来宾烧条回满"):
		return
	if not await _arrived(func(): return screen.lan.view.choice_revision > revision and screen.lan.view.remaining_ms <= 2600, "受理后再次消耗部分时间"):
		return
	screen._leave()
	await create_timer(3.2).timeout
	screen.lan.join("127.0.0.1", port, "乙", true)
	if not await _arrived(func(): return is_instance_valid(screen.battle) and screen._turn_bar.stop_button.is_visible_in_tree(), "原席重连显示停止托管"):
		return
	print("stop auto: viewer=", screen.lan.slot, " current=", screen.lan.view.current_slot)
	await _frames()
	_save_screenshot("guest-takeover")
	_click(screen._turn_bar.stop_button)
	if not await _arrived(func(): return screen.lan.view.stage == "settlement" and screen.battle.modal_layer.visible, "对应席看到结算奖励"):
		return
	await _frames()
	_save_screenshot("guest-settlement-reward")
	var claim := _find_text(screen.battle.modal_layer, "全部分配给随机角色", true)
	_check(claim != null, "结算可领取")
	if claim != null:
		var pane: ScrollContainer = claim.get_parent().get_parent().get_parent()
		pane.ensure_control_visible(claim)
		await _frames()
		_click(claim)
	_check(await _wait_until(func(): return screen.lan.view.stage == "over"), "领完奖励才显示终局")
