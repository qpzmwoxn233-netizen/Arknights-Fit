extends SceneTree
## Run: godot --path godot --script res://Tests/BattleUiTest.gd
## Optional -- --screenshots-dir=<absolute dir> saves the rendered checkpoints.
## --require-round-six-icon / --require-elite-zero-avatars check local PRTS art in all views.
const PortraitAssets := preload("res://Scripts/SPortraitAssets.gd")

var checks := 0
var require_round_six_icon := false
var require_elite_zero_avatars := false
var fails := 0
var viewport: SubViewport
var shot_dir := ""
var settings: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		fails += 1
		printerr("[FAIL] ", description)

func _wait(frames: int = 4) -> void:
	for i in frames:
		await process_frame

func _shot(name: String) -> void:
	if shot_dir == "" or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	var image := viewport.get_texture().get_image()
	_check(image != null and image.save_png(shot_dir.path_join(name + ".png")) == OK, "render " + name)

func _button(point: Vector2, pressed: bool, which: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = which
	event.pressed = pressed
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if which == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if pressed else 0
	viewport.push_input(event, true)

func _move(point: Vector2, dragging: bool = false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if dragging else 0
	viewport.push_input(event, true)

func _click(point: Vector2, which: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_move(point)
	_button(point, true, which)
	_button(point, false, which)

func _task_tiles(node: Node) -> Array[Control]:
	var found: Array[Control] = []
	if node is Control and node.tooltip_text == "右击查看详情":
		found.append(node)
	for child in node.get_children():
		found.append_array(_task_tiles(child))
	return found

func _card_point(fan: Control, slot: int) -> Vector2:
	return fan.get_global_transform() * (fan.get("_slots")[slot] * Vector2(24, 72))

func _has_texture(node: Node, texture: Texture2D) -> bool:
	if node is TextureRect and node.texture == texture:
		return true
	if node.name == &"RecruitPortrait" and node.get("texture") == texture:
		return true
	for child in node.get_children():
		if _has_texture(child, texture):
			return true
	return false

func _has_text(node: Node, text: String) -> bool:
	if (node is Label or node is Button) and node.text.contains(text):
		return true
	if node is RichTextLabel and node.get_parsed_text().contains(text):
		return true
	for child in node.get_children():
		if _has_text(child, text):
			return true
	return false

func _rich_with_text(node: Node, text: String) -> RichTextLabel:
	if node is RichTextLabel and node.get_parsed_text().contains(text):
		return node
	for child in node.get_children():
		var label := _rich_with_text(child, text)
		if label != null:
			return label
	return null

func _label_with_text(node: Node, text: String) -> Label:
	if node is Label and node.text.contains(text):
		return node
	for child in node.get_children():
		var label := _label_with_text(child, text)
		if label != null:
			return label
	return null

func _find_button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption and node.is_visible_in_tree():
		return node
	for child in node.get_children():
		var hit := _find_button(child, caption)
		if hit != null:
			return hit
	return null

func _escape() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	viewport.push_input(ev, true)

func _test_settings(main: Control, battle: Control, game: Game, audio: Node) -> void:
	game.recruit("fang", game.rooms[0])
	game.discard = [{"id": -50, "rank": 2, "suit": "C"}]
	game.hand = [{"id": -51, "rank": 3, "suit": "H"}]
	game.emit_changed()
	await _wait()
	_click(battle.unit_nodes["c:fang"].get_global_rect().get_center())
	await _wait()
	_check(battle.unit_layer.visible and battle.inspector_scroll.is_visible_in_tree() and battle.keyword_panel.is_visible_in_tree(), "单位弹层同时展示资料与关键词")
	_escape()
	await _wait()
	var round_before := game.round
	var pause_button := battle.top_right.get_node("PauseBattle") as Button
	_click(pause_button.get_global_rect().get_center())
	_check(main.pause_screen != null and paused, "顶栏暂停按钮无需键盘即可暂停")
	await _wait()
	var btn := _find_button(main.pause_screen, "设置")
	_check(btn != null, "暂停菜单设有设置入口")
	if btn == null:
		main.close_pause()
		return
	_click(btn.get_global_rect().get_center())
	await _wait()
	var pause_panel: Control = main.pause_screen
	_check(pause_panel.view == "settings" and paused and main.current_screen == battle, "从暂停打开设置，存活场景不替换、不解冻")
	if pause_panel.view != "settings":
		main.close_pause()
		return
	var form: Control = pause_panel.page.get_child(0)
	var font_slider: HSlider = form.controls["font_scale"]
	var button_font := pause_button.get_theme_font_size("font_size")
	var log_font: int = battle.log_label.get_theme_font_size("normal_font_size")
	font_slider.value = 125
	await _wait()
	_check(pause_button.get_theme_font_size("font_size") == roundi(button_font * 1.25) and battle.log_label.get_theme_font_size("normal_font_size") == roundi(log_font * 1.25), "暂停设置即时调整已有战场按钮和富文本字号")
	_check(not form.controls.has("unit_sidebar") and not form.controls.has("keyword_sidebar") and battle.log_panel.is_visible_in_tree(), "设置已撤下两项旧开关，独立战报仍可查看")
	font_slider.value = 85
	_check(pause_button.get_theme_font_size("font_size") == button_font and font_slider.value == 100, "滑杆下限为 100%，恢复基准字号")
	font_slider.value = 125
	_shot("settings-paused")
	_click(form.controls["fast_mode"].get_global_rect().get_center())
	_click(form.controls["shake"].get_global_rect().get_center())
	form.controls["music"].value = 0
	var music_bus := AudioServer.get_bus_index(settings.MUSIC_BUS)
	_check(AudioServer.is_bus_mute(music_bus) and AudioServer.get_bus_send(music_bus) == &"Master", "背景音乐由独立总线静音，并受总音量控制")
	form.controls["music"].value = 40
	_check(not AudioServer.is_bus_mute(music_bus) and is_equal_approx(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.4)), "调整背景音乐音量即时生效")
	form.controls["voice"].value = 35
	form.controls["effects"].value = 0
	form.controls["master"].value = 75
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(settings.EFFECTS_BUS)) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(settings.VOICE_BUS)), "音效与语音可独立调节")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(settings.VOICE_BUS)), linear_to_db(0.35)) and audio.get("_voice_player").bus == settings.VOICE_BUS and audio.get("_click_player").bus == settings.EFFECTS_BUS, "语音分轨与音量即时生效")
	_click(form.controls["mute"].get_global_rect().get_center())
	_check(AudioServer.is_bus_mute(0), "静音开关作用在总线")
	var disk := ConfigFile.new()
	_check(disk.load(settings.config_path) == OK and disk.get_value("settings", "voice") == 35 and disk.get_value("settings", "font_scale") == 125 and disk.get_value("settings", "music") == 40 and not disk.has_section_key("settings", "unit_sidebar"), "设置即时写入本地文件")
	settings.reload()
	_check(settings.value("mute") and settings.value("fast_mode") and not settings.value("shake") and settings.value("font_scale") == 125, "重新读配置后保留设置")
	_escape()
	_check(paused and pause_panel.view == "menu", "设置内 ESC 只返回暂停菜单")
	await _wait()
	_escape()
	await _wait()
	_check(not paused and main.pause_screen == null and main.current_screen == battle and game.round == round_before and game.pending == null, "再次 ESC 恢复原局，回合未变化")
	battle._board_scroll.ensure_control_visible(battle.unit_nodes["c:fang"])
	await _wait()
	_click(battle.unit_nodes["c:fang"].get_global_rect().get_center())
	await _wait()
	var command := _find_button(battle.unit_layer, "发动统领")
	_check(command != null and not command.disabled, "字号放大后单位弹层仍保留可用统领")
	if command != null:
		battle.inspector_scroll.ensure_control_visible(command)
		await _wait()
		_click(command.get_global_rect().get_center())
		await _wait()
		_check(not battle.unit_layer.visible and game.pending != null and game.pending["type"] == "wildPick", "从单位弹层发动统领后关闭资料并进入选牌")
		if game.pending != null:
			game.cancel()
	battle._shake(10, 1)
	_check(battle.shake_left == 0.0, "关闭震动后不触发画面位移")
	main.show_screen("menu")
	await _wait()
	btn = _find_button(main.current_screen, "设置")
	_check(btn != null, "主菜单同样提供设置入口")
	if btn != null:
		_click(btn.get_global_rect().get_center())
		await _wait()
		_check(main.current_name == "settings" and not paused, "主菜单设置无需暂停战斗")
		_shot("settings-menu")
		btn = _find_button(main.current_screen, "恢复默认")
		if btn != null:
			_click(btn.get_global_rect().get_center())
		_check(settings.value("voice") == 100 and settings.value("music") == settings.DEFAULTS["music"] and settings.value("font_scale") == 100 and not AudioServer.is_bus_mute(0), "恢复默认按钮恢复音量和字号")
		_escape()
		_check(main.current_name == "menu", "主菜单设置 ESC 返回主菜单")

func _test_ability_choices(main: Control) -> void:
	main.show_screen("battle", {"demo": true, "level": 0})
	var battle = main.current_screen
	var g: Game = battle.game
	battle.banner_layer.hide()
	g.recruit("yanyou", g.room(1, 1))
	var yanyou: Dictionary = g.char_by_key["yanyou"]
	yanyou["upgrade"] = g.craft_cards({"tokens": [{"r": 3}, {"r": 3}, {"r": 3}]})
	g.refresh_char(yanyou)
	var a: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	var b: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	a["shield"] = 4
	g.pending = {"type": "action", "char": yanyou}
	g.do_action("attack")
	await _wait()
	var confirm := _find_button(battle.action_bar, "确认攻击")
	_check(confirm != null and confirm.disabled, "照烛未选目标时确认按钮禁用")
	_click(battle.unit_nodes["e:" + str(a["uid"])].get_global_rect().get_center())
	await _wait()
	var first: Control = battle.unit_nodes["e:" + str(a["uid"])]
	_check(first.tooltip_text.begins_with("已选中"), "照烛敌人被选中后显示选中提示")
	_click(battle.unit_nodes["e:" + str(b["uid"])].get_global_rect().get_center())
	await _wait()
	confirm = _find_button(battle.action_bar, "确认攻击")
	_check(confirm != null and not confirm.disabled and _has_text(battle.action_panel, "已选 2 名"), "点击两名敌人后行动条显示数量并可确认")
	if confirm != null:
		_click(confirm.get_global_rect().get_center())
		await _wait()
	_check(a["burn"] == 1 and b["burn"] == 1 and a["shield"] == 3 and g.pending == null, "界面多选确认后结算双方点燃和防护")

	g.recruit("greyy", g.room(1, 1))
	var greyy: Dictionary = g.char_by_key["greyy"]
	greyy["upgrade"].append_array(g.craft_cards({"count": 3, "color": "black"}))
	g.refresh_char(greyy)
	g.damage_enemy(b, 1, {"source": greyy})
	g.after_action(greyy)
	await _wait()
	var tiles := _task_tiles(battle.board)
	_check(tiles.size() == 6 and _has_text(battle.action_panel, "电流互感"), "电流互感显示远程占领提示")
	if tiles.size() == 6:
		var spawn_tile: Control = tiles[3]
		_click(spawn_tile.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _wait()
		_check(battle.task_detail_layer.visible and g.pending != null and g.pending["type"] == "remoteOccupy", "远程占领期间右键只读，不消耗选择")
		_escape()
		_click(spawn_tile.get_global_rect().get_center())
		await _wait()
		_check(g.pending == null and g.modal != null and g.modal.get("at") == {"y": 1, "x": 2}, "点击另一房间任务后，奖励正确定位到该房间")
	g.cancel_modal()

	g.recruit("fang", g.room(1, 1))
	var fang: Dictionary = g.char_by_key["fang"]
	fang["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 1}, {"r": 3}, {"r": 6}]}))
	g.refresh_char(fang)
	g.dispatch_queue.append(fang)
	g.phase = "dispatch"
	g.next_dispatch()
	g.do_action("skip")
	await _wait()
	var support := _find_button(battle.action_bar, "玫兰莎")
	_check(_find_button(battle.action_bar, "芬") == null and support != null and _has_text(battle.action_panel, "支援号令"), "支援号令界面只能选择另一名角色")
	if support != null:
		var size: int = g.char_by_key["melan"]["upgrade"].size()
		_click(support.get_global_rect().get_center())
		await _wait()
		_check(g.pending == null and g.char_by_key["melan"]["upgrade"].size() == size + 1, "在行动条选择接收者并返回出牌")

func _test_rules_and_log(main: Control) -> void:
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	var map: Control = battle.map_view
	map.step_zoom(1)
	var center: Vector2 = map.center
	var zoom: float = map.zoom_factor
	var c: Dictionary = g.char_by_key["melan"]
	g.pending = {"type": "moveTarget", "char": c, "targets": [c["pos"]]}
	var pending = g.pending
	var before := [g.hand.duplicate(true), g.core_hp, g.round, g.phase]
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	viewport.push_input(key, true)
	await _wait()
	_check(main.pause_screen != null and main.pause_screen.view == "rules" and paused and Engine.time_scale == 0.0, "H 在战斗上方打开规则速查并冻结")
	_check(main.current_screen == battle and battle.game == g, "H 不替换战斗或 Game 实例")
	_escape()
	await _wait()
	_check(main.pause_screen == null and not paused and Engine.time_scale == 1.0 and is_same(g.pending, pending), "Esc 只关闭速查，不取消待选目标")
	_check(before == [g.hand, g.core_hp, g.round, g.phase] and map.center == center and map.zoom_factor == zoom, "速查保留手牌、HP、轮次、阶段及地图镜头")

	var wheel: Button = battle.top_right.get_node("TimeWheelDetails")
	_click(wheel.get_global_rect().get_center())
	await _wait()
	_check(battle.map_info_layer.visible and _has_text(battle.map_info_layer, "警报试鸣"), "左键打开时间之轮排程")
	_escape()
	await _wait()
	_check(not battle.map_info_layer.visible and is_same(g.pending, pending) and map.center == center, "关闭地图详情不取消目标或移动镜头")
	g.pending = null
	g.phase = "enemy"
	battle._pump_enemy()
	viewport.push_input(key, true)
	await create_timer(0.65, true, false, true).timeout
	_check(g.round == before[2] and g.phase == "enemy", "敌方已排队的计时器不会在查阅中推进")
	viewport.push_input(key, true)
	await create_timer(0.65).timeout
	_check(g.round > before[2] or g.phase != "enemy", "关闭规则后敌方流程恢复")

	main.show_screen("battle", {"level": 0, "demo": true})
	await _wait()
	battle = main.current_screen
	g = battle.game
	wheel = battle.top_right.get_node("TimeWheelDetails")
	_click(wheel.get_global_rect().get_center())
	await _wait()
	_check(_has_text(battle.map_info_layer, "本关无时间之轮"), "训练室详情明确没有时间之轮")
	_escape()
	for i in 410:
		g.log_line("战报样本 %d" % i)
	await _wait()
	var log: RichTextLabel = battle.log_label
	var scroll: ScrollContainer = battle.log_scroll
	var bar := scroll.get_v_scroll_bar()
	var parsed := log.get_parsed_text().split(char(10), false)
	_check(g.logs.size() == 400 and parsed.size() == 400 and parsed[0].strip_edges() == "战报样本 10" and parsed[-1].strip_edges() == "战报样本 409", "战报同帧合并，只保留引擎的最后 400 条")
	_check(is_equal_approx(bar.value, bar.max_value - bar.page) and battle.log_latest_button.disabled, "首次填满时跟随最新")
	var point := scroll.get_global_rect().get_center()
	for i in 8:
		_click(point, MOUSE_BUTTON_WHEEL_UP)
	await _wait()
	var at := bar.value
	var removed_height := log.get_paragraph_offset(4)
	for i in 4:
		g.log_line("新增记录 %d" % i)
	await _wait()
	_check(at < bar.max_value - bar.page and absf(bar.value - (at - removed_height)) <= 2.0 and not battle.log_latest_button.disabled, "滚轮回看期间，新增并淘汰旧条目仍保持原可见行")
	_check(battle.log_latest_button.text.contains("（新）"), "回看旧战报时提示已有新行")
	# A hit can briefly make all history fit before the normal battle layout returns.
	var old_page := bar.page
	var reading := bar.value
	bar.page = bar.max_value
	bar.page = old_page
	_check(is_equal_approx(bar.value, reading), "战报范围短暂归零后，恢复主动回看的位置")
	_click(battle.log_latest_button.get_global_rect().get_center())
	await _wait()
	_check(is_equal_approx(bar.value, bar.max_value - bar.page), "回到最新跳回末尾")
	bar.page = bar.max_value
	bar.page = old_page
	_check(is_equal_approx(bar.value, bar.max_value - bar.page) and battle.log_latest_button.text == "回到最新", "跟随时范围短暂归零后仍在最新行，已读提示清除")
	g.log_line("正在查看最新")
	await _wait()
	_check(is_equal_approx(bar.value, bar.max_value - bar.page) and log.get_parsed_text().contains("正在查看最新"), "原本在末尾时继续跟随")

	g.hand = [{"rank": 2, "suit": "D", "id": -551}]
	g.discard = [{"rank": 3, "suit": "H", "id": -552}]
	g.phase = "play"
	g.pending = null
	battle._refresh_hand()
	_check(battle.hint_label.text.contains("弃 1 张并结束出牌阶段"), "卡手时明示弃牌会结束出牌阶段")
	g.pending = {"type": "wildPick"}
	battle._refresh_hand()
	_check(battle.hint_label.text.contains("当作 ♣"), "芬选牌提示按梅花打出")
	g.pending = {"type": "cameraDiscard"}
	battle._refresh_hand()
	_check(battle.hint_label.text.contains("稀音") and battle.hint_label.text.contains("弃置"), "稀音选牌明确是弃置")
	g.pending = null
	g.phase = "discard"
	for i in Game.HAND_LIMIT + 1:
		g.hand.append({"rank": 2, "suit": "D", "id": -560 - i})
	battle._refresh_hand()
	_check(battle.hint_label.text.contains("弃至 %d 张" % Game.HAND_LIMIT) and battle.hint_label.text.contains("还需弃 2 张"), "普通弃牌显示限额和剩余数量")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots-dir="):
			shot_dir = arg.trim_prefix("--screenshots-dir=")
		elif arg == "--require-round-six-icon":
			require_round_six_icon = true
		elif arg == "--require-elite-zero-avatars":
			require_elite_zero_avatars = true
	settings = root.get_node("Settings")
	var profiles := root.get_node("Profiles")
	var prior_store = profiles.store
	var fixture := "user://battle-ui-profiles-%d.json" % OS.get_process_id()
	profiles.store = preload("res://Scripts/ProfileStore.gd").new(fixture)
	var user_settings: String = settings.config_path
	settings.config_path = "user://settings-ui-test-%d.cfg" % OS.get_process_id()
	settings.reload()
	viewport = SubViewport.new()
	viewport.size = Vector2i(1600, 920)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.notify_mouse_entered()
	var main = load("res://Scenes/Main.tscn").instantiate()
	viewport.add_child(main)
	await _wait()
	main.show_screen("battle", {"demo": true, "level": 0})
	var battle = main.current_screen
	var game: Game = battle.game
	battle.banner_layer.hide()
	game.discard = [{"rank": 2, "suit": "H", "id": -10}]
	game.hand = [{"rank": 2, "suit": "S", "id": -1}, {"rank": 3, "suit": "H", "id": -2}, {"rank": 2, "suit": "D", "id": -3}, {"rank": 2, "suit": "C", "id": -4}]
	game.emit_changed()
	await _wait()
	# A hit during a temporary minimum-size change used to persist the
	# oversized HUD's bottom offset, leaving a nonempty hand offscreen.
	var hud: Control = battle.root_box
	var initial_height := hud.size.y
	hud.custom_minimum_size.y = initial_height + 2200
	await _wait()
	battle._shake(5, 0.13)
	battle._process(0.016)
	hud.custom_minimum_size.y = 0
	await _wait(20)
	_check(is_equal_approx(hud.size.y, initial_height) and is_zero_approx(hud.offset_bottom),
		"受击期间布局暂时撑高，震动后战斗区恢复到视口高度")
	_check(viewport.get_visible_rect().has_point(battle.hand_box.get_global_rect().get_center()),
		"布局回落后手牌栏仍在屏内")
	var ally: Control = battle.unit_nodes["c:melan"]
	_click(ally.get_global_rect().get_center())
	await _wait()
	_check(battle.keyword_panel.visible and _has_text(battle.keyword_list, "高能战术"), "点击干员显示能力关键词")
	_check_fixed_backdrop(battle, "rhodes_training.png")
	_check_ability_fonts(battle.inspector)
	_shot("battle-keywords")
	var close_unit := battle.unit_layer.find_child("CloseUnitDetails", true, false) as Button
	_click(close_unit.get_global_rect().get_center())
	await _wait()
	_check(not battle.unit_layer.visible and battle.selected == null and main.pause_screen == null, "关闭按钮只关闭单位弹层")

	var tiles := _task_tiles(battle.board)
	_check(tiles.size() == 6, "为六个训练任务挂上右键提示")
	if tiles.size() >= 3:
		var task: Dictionary = game.room(1, 1)["tasks"][2]
		var progress: int = task["progress"]
		_click(tiles[2].get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _wait()
		_check(battle.task_detail_layer.visible and _has_text(battle.task_detail_layer, "抽 10 张调度牌") and _has_text(battle.task_detail_layer, "0 / 1"), "右击后显示任务条件、当前进度与完整后勤奖励")
		_check(task["progress"] == progress and game.modal == null, "查看详情不推进任务，也不触发奖励")
		_shot("battle-task")
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = true
		viewport.push_input(escape, true)
		_check(not battle.task_detail_layer.visible and main.pause_screen == null, "ESC 只关闭任务详情而不触发暂停")
		var details := tiles[2].find_child("TaskDetails", true, false) as Button
		_click(details.get_global_rect().get_center())
		await _wait()
		_check(battle.task_detail_layer.visible and _has_text(battle.task_detail_layer, "抽 10 张调度牌") and task["progress"] == progress, "触屏详情按钮打开相同只读任务说明")
		_escape()
		await _wait()

	var e: Dictionary = game.spawn_enemy("slug", {"y": 1, "x": 2})
	await _wait()
	var enemy: Control = battle.unit_nodes["e:" + str(e["uid"])]
	_click(enemy.get_global_rect().get_center())
	await _wait()
	_check(battle.unit_layer.visible and _has_text(battle.keyword_list, "终止") and not _has_text(battle.keyword_list, "高能战术"), "点击敌人打开详情，只展示当前单位关键词")
	_click(Vector2(20, 75))
	await _wait()
	_check(not battle.unit_layer.visible, "点击遮罩关闭单位弹层")

	var fan: Control = battle.hand_box
	var cards: Array = fan.get("_cards")
	_check(cards.size() == 4 and cards[0].rotation < 0 and cards[3].rotation > 0, "手牌两翼有相反角度形成扇形")
	var point := _card_point(fan, 3)
	_move(point)
	await _wait(10)
	_check(cards[3].picked, "悬停提升选中的牌")
	_shot("battle-cards")
	_button(point, true)
	var across := point + Vector2(32, -200)
	_move(across, true)
	await _wait()
	_check(fan.get("_grabbed") == 3 and fan.get("_dragged"), "拖出手牌区后仍跟踪鼠标")
	_shot("battle-drag")
	_move(point + Vector2(15, -4), true)
	_button(point + Vector2(15, -4), false)
	_check(game.hand.size() == 4 and fan.get("_grabbed") == -1, "拖回手牌区放开时取消，不出牌")
	_button(point, true)
	_move(across, true)
	_button(across, false)
	await _wait()
	_check(game.hand.size() == 3 and game.discard.back()["id"] == -4, "向上拖到桌面释放时打出合法牌")
	_click(_card_point(fan, 2))
	await _wait()
	_check(game.hand.size() == 2 and game.discard.back()["id"] == -3, "单击出牌仍然有效")

	if game.phase == "dispatch":
		game.end_dispatch_char()
	var c: Dictionary = game.char_by_key["melan"]
	game.pending = {"type": "action", "char": c}
	game.do_action("occupy")
	await _wait()
	var pending_before = game.pending
	_click(battle.unit_nodes["c:melan"].get_global_rect().get_center())
	await _wait()
	_check(battle.unit_layer.visible and is_same(game.pending, pending_before), "点击非待选单位打开资料，不消耗占领选择")
	_escape()
	await _wait()
	_check(not battle.unit_layer.visible and main.pause_screen == null and is_same(game.pending, pending_before), "ESC 仅关闭单位弹层，保留选择")
	var task_tile := _task_tiles(battle.board)[0]
	_click(task_tile.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _wait()
	_check(battle.task_detail_layer.visible and is_same(game.pending, pending_before), "占领选目标时仍能右击查看详情，不消耗待选行动")
	var close_event := InputEventKey.new()
	close_event.keycode = KEY_ESCAPE
	close_event.pressed = true
	viewport.push_input(close_event, true)
	_check(not battle.task_detail_layer.visible and is_same(game.pending, pending_before), "关闭任务详情保留原占领目标")
	_click(task_tile.get_global_rect().get_center())
	await _wait()
	_check(game.pending == null and game.modal != null and game.modal.get("type") == "pickAll", "关掉详情后，左击仍可占领并领取招募奖励")
	game.cancel_modal()
	await _wait()

	var audio := root.get_node("Sfx")
	_check(audio.has_sound("click"), "已载入全局点击音效")
	var click_player: AudioStreamPlayer = audio.get("_click_player")
	main.open_pause()
	for mouse_button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_DOWN]:
		click_player.stop()
		var ev := InputEventMouseButton.new()
		ev.position = Vector2(4, 4)
		ev.button_index = mouse_button
		ev.pressed = true
		root.push_input(ev, true)
		_check(click_player.playing == (mouse_button != MOUSE_BUTTON_WHEEL_DOWN), "暂停时鼠标按键有音效，滚轮无音效：%d" % mouse_button)
	main.close_pause()
	for unit in game.chars:
		if unit.def.get("token", false) or unit.def_key == "yanyou":
			continue
		if unit["key"] in ["platinum", "wayfarer"]:
			_check(audio.presentation_clip(unit["key"], "kill") != null, "%s 有原创击杀短乐句" % unit["key"])
			if not require_elite_zero_avatars:
				continue
		for kind in ["select", "deploy", "damage"]:
			_check(audio.voice_clip_count(unit["key"], kind) > 0, "%s 有 %s 语音" % [unit["key"], kind])

	await _test_settings(main, battle, game, audio)
	await _test_ability_choices(main)
	await _test_mirror_tactic(main)
	await _test_level_art_and_codex(main)
	await _test_roster_camera(main, audio)
	await _test_play_glow(main)
	await _test_longmen(main)
	await _test_rules_and_log(main)
	await _test_recruitment_portraits(main)
	await _test_difficulty_flow(main)
	await _test_profile_flow(main)
	await _test_squad_flow(main)
	await _test_broken_squad(main)
	await _test_round_six(main)
	await _test_enemy_attack_readouts(main)
	await _test_music(main)
	for bus in [audio, root.get_node("Music")]:
		for player: AudioStreamPlayer in bus.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
	viewport.queue_free()
	await create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	profiles.store = prior_store
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(fixture + suffix):
			DirAccess.remove_absolute(fixture + suffix)
	settings.config_path = user_settings
	settings.reload()
	print("Battle UI: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)

func _check_fixed_backdrop(battle: Control, image: String) -> void:
	var art: TextureRect = battle.map_backdrop
	_check(art != null and art.texture != null and art.texture.resource_path == "res://Assets/Backgrounds/" + image, "使用指定关卡背景：" + image)
	_check(art != null and art.mouse_filter == Control.MOUSE_FILTER_IGNORE and art.get_index() < battle.board.get_index() and art.get_global_rect().is_equal_approx(battle.board.get_global_rect()), "固定棋盘背景铺在房间控件后，不遮挡输入")

func _check_ability_fonts(details: Control) -> void:
	var body := details.get_node_or_null("CodexBody")
	_check(body != null, "单位说明采用图鉴富文本正文")
	if body != null:
		_check_codex_fonts(body)

func _check_codex_fonts(details: Control) -> void:
	var title := _rich_with_text(details, "①【制式拔刀剑】")
	var body := _rich_with_text(details, "攻击力")
	var a5 := _rich_with_text(details, "⑤-S【跃步连环斩】")
	_check(title != null and title.get_theme_font("normal_font") == root.get_node("App").ability_title_font(), "图鉴分段标题使用优设标题黑")
	_check(body != null and body.get_theme_font("normal_font").resource_path.ends_with("SourceHanSerifCN-Regular.otf"), "图鉴分段效果使用思源宋体正文")
	_check(a5 != null, "图鉴第五项沿用统一标号")

func _test_level_art_and_codex(main: Control) -> void:
	main.show_screen("battle", {"demo": true, "level": 1})
	await _wait()
	var battle: Control = main.current_screen
	_check_fixed_backdrop(battle, "chernobog.png")
	_shot("battle-chernobog")
	var g: Game = battle.game
	g.enter_challenge_domain({"depth": 1, "width": 5}, null)
	await _wait()
	_check_fixed_backdrop(battle, "chernobog.png")
	main.open_pause()
	main.pause_screen.show_codex("chars")
	main.pause_screen._show_char(g.char_by_key["melan"]["def"])
	await _wait()
	_check_codex_fonts(main.pause_screen.detail_box)
	main.close_pause()
	main.show_screen("codex", {"sel": "melan"})
	await _wait()
	_check_codex_fonts(main.current_screen.detail_box)
	_shot("codex-abilities")

func _test_roster_camera(main: Control, audio: Node) -> void:
	main.show_screen("battle", {"level": 0, "roster": ["folivo", "makiri", "melan", "kroos"]})
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	g.begin_setup(["folivo", "makiri"])
	await _wait()
	_check(g.pending_upgrades.size() == 2 and battle.modal_layer.visible, "松桐开局升级奖励出现在真实界面")
	g.assign_upgrade("folivo")
	g.assign_upgrade("folivo")
	battle.banner_layer.hide()
	g.hand = [Game.make_card({"r": 2, "suit": "C"})]
	g.discard = [Game.make_card({"r": 2, "suit": "D"})]
	g.emit_changed()
	await _wait()
	_click(_card_point(battle.hand_box, 0))
	await _wait()
	var tactics := _find_button(battle.action_bar, "战术")
	_check(tactics != null, "稀音上场后能从实际调度打开核心战术")
	if tactics == null:
		return
	_click(tactics.get_global_rect().get_center())
	await _wait()
	var summon := _find_button(battle.action_bar, "摄影小队")
	_check(summon != null, "摄影小队能点击")
	if summon == null:
		return
	_click(summon.get_global_rect().get_center())
	await _wait()
	var car: Control = battle.unit_nodes.get("c:camera")
	_check(car != null and (car.get_child(0) as TextureRect).texture.resource_path.ends_with("camera.png"), "摄影小车使用指定 PRTS 原图")
	if car == null:
		return
	_click(car.get_global_rect().get_center())
	await _wait()
	_check(_has_text(battle.inspector, "摄影小车") and _has_text(battle.inspector, "实体召唤物") and _has_text(battle.keyword_list, "实体召唤物"), "摄影小车详情和词栏均显示实体召唤物")
	for key in ["folivo", "makiri"]:
		for kind in ["select", "deploy", "damage"]:
			_check(audio.voice_clip_count(key, kind) > 0, "%s 的 %s 中文语音已导入" % [key, kind])
	_shot("battle-camera")
	_escape()
	await _wait()
	var f: Dictionary = g.char_by_key["folivo"]
	f["upgrade"].append(Game.make_card({"r": 6}))
	g.refresh_char(f)
	g.hand = [Game.make_card({"r": 5, "suit": "H"})]
	var enemy: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	await _wait()
	_click(battle.unit_nodes["c:folivo"].get_global_rect().get_center())
	await _wait()
	var command := _find_button(battle.inspector, "发动统领")
	_check(command != null and not command.disabled, "稀音⑤的统领按钮可用")
	if command == null:
		return
	battle.inspector_scroll.ensure_control_visible(command)
	await _wait()
	_click(command.get_global_rect().get_center())
	await _wait()
	_check(g.pending != null and g.pending["type"] == "cameraDiscard", "统领通过真实界面进入弃牌状态")
	_check(_active_glows(battle.hand_box).is_empty(), "稀音统领可拖弃置，但不亮可出泛光")
	_click(_card_point(battle.hand_box, 0))
	await _wait()
	var attack := _find_button(battle.action_bar, "攻击")
	_check(attack != null and g.hand.is_empty() and _find_button(battle.action_bar, "占领") == null, "弃牌后操控小车且只允许攻击")
	if attack != null:
		_click(attack.get_global_rect().get_center())
		await _wait()
		_click(battle.unit_nodes["e:" + str(enemy["uid"])].get_global_rect().get_center())
		await _wait()
		_check(enemy["hp"] == 14 and g.pending == null, "点击敌人后完成小车攻击并恢复出牌")

func _active_glows(fan: Control) -> Array:
	var lit := []
	for i in fan._cards.size():
		var glow = fan._cards[i].play_glow
		if glow != null and glow.visible:
			lit.append(i)
	return lit

func _test_play_glow(main: Control) -> void:
	main.show_screen("battle", {"demo": true, "level": 0})
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	var fan: Control = battle.hand_box
	battle.banner_layer.hide()
	g.hand = [Game.make_card({"r": 2, "suit": "D"}), Game.make_card({"r": 4, "suit": "C"}),
		Game.make_card({"r": 2, "suit": "S"}), Game.make_card({"r": 6, "suit": "H"})]
	g.discard = [Game.make_card({"r": 2, "suit": "H"})]
	g.emit_changed()
	await _wait()
	_check(_active_glows(fan) == [0, 2, 3], "仅真实同点或同花色牌泛光（扇形重叠中仍逐张区分）")
	fan.set_process(false)
	var glow: Control = fan._cards[0].play_glow
	var card_node: Control = fan._cards[0]
	fan._glow_age = 0.0
	fan._process(0.0)
	var trough := glow.self_modulate.a
	await _wait()
	_shot("手牌-呼吸低点")
	fan._process(0.90)
	_check(glow.self_modulate.a > trough + 0.35 and trough > 0.35 and is_same(card_node, fan._cards[0]), "呼吸高低相位明显，低点可见，不重建手牌")
	await _wait()
	_shot("手牌-呼吸高点")
	fan.set_process(true)
	battle._open_unit_details("char", g.char_by_key["melan"])
	_check(_active_glows(fan).is_empty(), "单位详情打开时隐藏泛光")
	battle._close_unit_details()
	_check(_active_glows(fan) == [0, 2, 3], "关闭弹层恢复且不重新发牌")
	main.open_pause()
	_check(_active_glows(fan).is_empty(), "暂停时隐藏泛光")
	main.close_pause()
	g.gain_upgrade_cards(1, "泛光回归")
	_check(battle.modal_layer.visible and _active_glows(fan).is_empty(), "升级奖励阻挡出牌时不发光")
	g.assign_upgrade("kroos")
	g.phase = "discard"
	g.emit_changed()
	_check(_active_glows(fan).is_empty(), "纯弃牌状态不发光")
	await _wait()
	_shot("手牌-四花色弃牌")
	g.phase = "play"
	g.pending = {"type": "action", "char": g.char_by_key["melan"]}
	g.emit_changed()
	_check(_active_glows(fan).is_empty(), "等待其他行动时不发光")
	g.pending = null
	g.hand.remove_at(1) # No club remains to follow the new top.
	g.discard = [Game.make_card({"r": 3, "suit": "C"})]
	g.emit_changed()
	var no_glow_age: float = fan._glow_age
	await _wait()
	_check(not g.has_legal_play() and _active_glows(fan).is_empty() and fan._glow_age == no_glow_age, "卡手可过牌但无泛光，也不推进呼吸")
	_shot("手牌-行动栏卡手提示")
	g.recruit("fang")
	var fang: Dictionary = g.char_by_key["fang"]
	g.hand = [Game.make_card({"r": 2, "suit": "D"}), Game.make_card({"r": 4, "suit": "H"})]
	g.discard = [Game.make_card({"r": 4, "suit": "D"})]
	g.emit_changed()
	_check(_active_glows(fan) == [0, 1], "准备芬测试：原花色或同点都可出")
	_check(g.use_command(fang, fang["def"]["abilities"][0]) and _active_glows(fan) == [1], "芬选当♣时只亮按♣合法的牌，不亮原花色匹配")
	g.discard = [Game.make_card({"r": 5, "suit": "C"})]
	g.emit_changed()
	_check(_active_glows(fan) == [0, 1], "弃牌顶是梅花时芬可以把两张都当♣使用")

func _test_mirror_tactic(main: Control) -> void:
	main.show_screen("battle", {"level":0, "roster":["kaleido", "kroos", "melan", "fang"]})
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	g.begin_setup(["kaleido", "kroos"])
	battle.banner_layer.hide()
	var c: Dictionary = g.char_by_key["kaleido"]
	c["upgrade"] = [{"id": -10, "rank": 1, "suit": "S"}, {"id": -11, "rank": 2, "suit": "C"}, {"id": -12, "rank": 3, "suit": "H"}]
	g.refresh_char(c)
	g.discard = [{"id": -20, "rank": 1, "suit": "S"}]
	g.hand = [{"id": -21, "rank": 2, "suit": "S"}]
	g.emit_changed()
	await _wait()
	_click(battle.unit_nodes["c:kaleido"].get_global_rect().get_center())
	await _wait()
	var skill := _label_with_text(battle.inspector, "⑤-S【“多面镜”】")
	_check(skill != null and skill.get_theme_color("font_color") == RuleText.ABILITY_FIVE_COLOR, "场上角色的能力五使用紫色 ⑤-S 标题，未激活也能看到")
	var style = root.get_node("App")
	_check(style.head_font().resource_path.ends_with("SourceHanSerifCN-Bold.otf") and style.NUMERIC_FONT.resource_path.ends_with("Bender.otf") and style.LATIN_FONT.resource_path.ends_with("NovecentoWide.otf"), "保留通用标题、数字与英文铭牌的字体")
	_escape()
	await _wait()
	_click(_card_point(battle.hand_box, 0))
	await _wait()
	var tactics := _find_button(battle.action_bar, "战术")
	_check(tactics != null and not tactics.disabled, "真实出牌后镜匠可以点击战术入口")
	if tactics == null:
		return
	_click(tactics.get_global_rect().get_center())
	await _wait()
	var mirror := _find_button(battle.action_bar, "半璀璨加工")
	_check(mirror != null, "已激活的镜匠③列在战术选择中")
	if mirror == null:
		return
	_click(mirror.get_global_rect().get_center())
	await _wait()
	_check(g.core_hp == 19 and _has_text(battle.action_panel, "半璀璨加工：选择 1-1"), "③启动后扣一次血并提示第一格")
	var tiles := _task_tiles(battle.board)
	_click(tiles[1].get_global_rect().get_center())
	await _wait()
	_check(g.modal != null and g.modal.get("kind") == "relic" and g.pending != null and g.pending["origin"]["x"] == 2, "点非首个任务打开藏品奖励，后续房间未被覆盖")
	_escape()
	await _wait()
	_check(g.modal == null and _has_text(battle.action_panel, "半璀璨加工：选择 1-2"), "ESC 先关闭奖励，不跳过后面的占领")
	tiles = _task_tiles(battle.board)
	_click(tiles[4].get_global_rect().get_center())
	await _wait()
	_check(g.core_hp == 20 and _find_button(battle.action_bar, "待机") != null, "第二格占领并结算恢复，再回到内心投影的第二次行动")
	_shot("mirror-tactic")

func _test_recruitment_portraits(main: Control) -> void:
	main.show_screen("battle", {"level": 1, "demo": true})
	var b: Control = main.current_screen
	var g: Game = b.game
	g.open_recruit(2)
	g.modal.choices = ["fang", "chen", "folivo"]
	g.emit_changed()
	await _wait()
	var pics: Array[Node] = b.modal_layer.find_children("RecruitPortrait", "Control", true, false)
	_check(pics.size() == 3 and pics.all(func(p): return p.size == Vector2(124, 124) and p.texture != null and is_equal_approx(p.region.size.aspect(), 1.0)), "普通招募三张透明边界不同的头像同框、等比采样")
	_shot("recruit-normal")
	var missing: Control = b.RecruitArt.new("", "missing", Color.WHITE)
	_check(missing.custom_minimum_size == Vector2(124, 124) and missing.texture == null, "缺图保留相同大小占位")
	missing.free()
	g.recruit("hibisc", g.room(1, 1))
	g.recruit("rope", g.room(1, 1))
	g.choose_recruit("fang")
	await _wait()
	_check(g.modal.type == "retire" and b.modal_layer.find_children("RecruitPortrait", "Control", true, false).size() == 4, "前线满员的替换弹窗同样使用固定干员头像框")
	settings.set_value("font_scale", 125)
	main.show_screen("battle", {"level": 0, "demo": true})
	b = main.current_screen
	g = b.game
	g.open_recruit_all()
	await _wait()
	pics = b.modal_layer.find_children("RecruitPortrait", "Control", true, false)
	_check(pics.size() == g.modal.choices.size() and pics.all(func(p): return p.size == Vector2(124, 124)), "训练室全量招募在 125% 字号仍保持头像框一致")
	_shot("recruit-training-125")
	_escape()
	await _wait()
	_check(g.modal == null and g.frontline_roles().size() == 2, "取消全量招募保持原流程")
	settings.set_value("font_scale", 100)

func _press_caption(node: Node, caption: String) -> bool:
	var button := _find_button(node, caption)
	_check(button != null and not button.disabled, "可点击：" + caption)
	if button == null or button.disabled:
		return false
	_click(button.get_global_rect().get_center())
	return true

func _test_profile_flow(main: Control) -> void:
	var store = root.get_node("Profiles").store
	main.show_screen("menu")
	await _wait()
	if not _press_caption(main.current_screen, "玩家账号"):
		return
	await _wait()
	_check(main.current_name == "profiles", "主菜单进入本机档案页")
	if main.current_name != "profiles":
		return
	var page: Control = main.current_screen
	page.form.text = "账号甲"
	if not _press_caption(page, "创建并启用"):
		return
	await _wait()
	var a: String = store.active_id()
	_check(store.profile(a).get("nick") == "账号甲", "创建甲档案并自动切换")
	page.form.text = "账号乙"
	_press_caption(page, "创建并启用")
	await _wait()
	var b: String = store.active_id()
	_check(a != b and store.profile(b).get("nick") == "账号乙", "创建乙档案，ID 独立")
	page.form.text = "账号甲"
	_press_caption(page, "当前档案改名")
	await _wait()
	_check(page.status.text.contains("同名") and store.profile(b).get("nick") == "账号乙", "改名冲突在界面明确提示")
	page.form.text = "账号乙（改）"
	_press_caption(page, "当前档案改名")
	await _wait()
	_check(store.active_id() == b and store.profile(b).get("nick") == "账号乙（改）", "点击改名保留原 ID")
	if not _press_caption(page, "切换 · 账号甲　·　合成玉 0"):
		return
	await _wait()
	_check(store.active_id() == a, "点击档案行切换当前账号")
	_shot("round4-profiles")
	_press_caption(page, "返回主菜单")
	await _wait()
	_check(_has_text(main.current_screen, "账号甲 · 合成玉 0"), "主菜单显示当前档案和余额")
	if not _press_caption(main.current_screen, "开始挑战"):
		return
	await _wait()
	var mission: Control = main.current_screen.find_child("Mission_02", true, false)
	var scroll := mission.get_parent().get_parent() as ScrollContainer
	var difficulty: Button = mission.find_child("Difficulty_normal", true, false)
	scroll.ensure_control_visible(difficulty)
	await _wait()
	_click(difficulty.get_global_rect().get_center())
	var enter := _find_button(mission, "进入")
	scroll.ensure_control_visible(enter)
	await _wait()
	_click(enter.get_global_rect().get_center())
	await _wait()
	_check(main.current_name == "team", "从账号切换回正式选队入口")
	if main.current_name != "team":
		return
	var team: Control = main.current_screen
	for idx in 8:
		team._toggle(team.chars[idx]["key"])
	await _wait()
	_click(team.go_btn.get_global_rect().get_center())
	await _wait()
	_check(main.current_name == "battle", "正式选队进入战斗")
	if main.current_name != "battle":
		return
	var battle: Control = main.current_screen
	var g: Game = battle.game
	_check(battle.settlement.eligible and battle.settlement.profile_id == a and battle.lmd_value.text == "0" and battle.orundum_value.text == "0", "开局绑定当前档案，HUD 两币为零")
	_check(g.difficulty == "normal" and not _has_text(battle, "玩家账号"), "战斗使用普通难度，不提供切换账号入口")
	g.begin_setup(["melan", "kroos"])
	battle.banner_layer.hide()
	for i in 2:
		var enemy: Dictionary = g.spawn_enemy("longmen_patrol", g.char_by_key.melan.pos)
		g.true_damage_enemy(enemy, 999)
	await _wait()
	_check(battle.lmd_value.text == "300" and battle.orundum_value.text == "30" and store.profile(a).orundum == 0, "两次真实击杀更新 HUD，不提前入账")
	var temp: String = (store.path + ".bak" if store._slot == store.path else store.path) + ".tmp"
	_check(DirAccess.make_dir_absolute(temp) == OK, "用真实文件系统冲突模拟写入失败")
	g.lose_hp(g.char_by_key.melan, 20)
	await _wait()
	_check(_has_text(battle.modal_layer, "本局获得合成玉") and _has_text(battle.modal_layer, "30%") and _has_text(battle.modal_layer, "应入账") and _has_text(battle.modal_layer, "未入账"), "写入失败时结算页显示应入 9、明确未入账")
	_shot("receipt-unpaid")
	g.emit_changed()
	await _wait()
	_check(store.profile(a).orundum == 0 and _has_text(battle.modal_layer, "未入账"), "重复刷新结算不擅自写入")
	DirAccess.remove_absolute(temp)
	_press_caption(battle.modal_layer, "重试入账")
	await _wait()
	_check(store.profile(a).orundum == 9 and store.profile(b).orundum == 0 and _has_text(battle.modal_layer, "实际入账 9") and _has_text(battle.modal_layer, "合成玉余额 9"), "点击重试后正常显示实入与余额，仅甲档案收款")
	_shot("round4-settlement")
	g.emit_changed()
	await _wait()
	_check(store.profile(a).orundum == 9, "结算成功后再次刷新不会重复入账")
	var old_run_id: String = battle.settlement.run_id
	if not _press_caption(battle.modal_layer, "再玩一次"):
		return
	await _wait()
	var again: Control = main.current_screen
	var next_game: Game = again.game
	_check(again.settlement.run_id != old_run_id and again.settlement.profile_id == a and again.lmd_value.text == "0" and again.orundum_value.text == "0", "再玩一次分配新对局 ID，两币清零")
	next_game.begin_setup(["melan", "kroos"])
	var abort_enemy: Dictionary = next_game.spawn_enemy("longmen_patrol", next_game.char_by_key.melan.pos)
	next_game.true_damage_enemy(abort_enemy, 999)
	var revision: int = store._data.revision
	main.open_pause()
	main.pause_screen.ask_quit()
	await _wait()
	_check(next_game.run_orundum == 15 and _has_text(main.pause_screen, "本局合成玉不会带出"), "已获待结算合成玉时，确认放弃前有明确提示")
	_press_caption(main.pause_screen, "确定放弃")
	await _wait()
	_check(main.current_name == "menu" and store._data.revision == revision and store.profile(a).orundum == 9, "确认放弃不产生新结算或变更余额")

func _test_broken_squad(main: Control) -> void:
	var store = root.get_node("Profiles").store
	var account: String = store.active_id()
	var keys: Array = preload("res://Scripts/SquadRules.gd").candidates().slice(0, 8).map(func(c): return c.key)
	var record: Dictionary = store.save_squad(account, "", "失效队验收", keys)
	var snapshot: Dictionary = store._data.duplicate(true)
	snapshot.revision += 1
	snapshot.profiles[account].squads[record.id].keys[2] = "obsolete_roster_key"
	var file := FileAccess.open(store._slot, FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshot))
	file.close()
	store.reload()
	main.show_screen("team", {"level": 2, "difficulty": "normal"})
	await _wait()
	var team: Control = main.current_screen
	_check(_has_text(team, "编队需修复") and team.go_btn.disabled, "失效编队保留原位置提示，但不可出战")
	team._start()
	_check(main.current_name == "team", "即使直接调用出战回调也不能绕过失效校验")
	_press_caption(team, "管理编队")
	await _wait()
	var scene: Control = main.current_screen
	_press_caption(scene, "修复编队")
	await _wait()
	_check(_has_text(scene, "失效位置：3") and scene.save_btn.disabled, "修复页标出第 3 槽并要求补齐")
	_shot("squad-repair")
	scene.editor.toggle(keys[2])
	await _wait()
	_press_caption(scene, "保存编队")
	await _wait()
	_press_caption(scene, "返回出战准备")
	await _wait()
	_check(main.current_name == "team" and not main.current_screen.go_btn.disabled and main.current_screen.difficulty == "normal", "修复后原队 ID 可直接出战，普通难度不变")
	store.delete_squad(account, record.id)

func _test_squad_flow(main: Control) -> void:
	var store = root.get_node("Profiles").store
	var a: String = store.active_id()
	main.show_screen("profiles")
	await _wait()
	_press_caption(main.current_screen, "预设编队")
	await _wait()
	if main.current_name != "squads":
		_check(false, "玩家账号可进入编队管理")
		return
	var screen: Control = main.current_screen
	_press_caption(screen, "创建第一支编队")
	await _wait()
	_check(_has_text(screen, "已选 0 / 8") and screen.save_btn.disabled, "空档案直达首支队的 0/8 草稿")
	var settings_scale: int = settings.value("font_scale")
	settings.set_value("font_scale", 125)
	var long_name := "[b]龙门北线补给机动作战队一号[/b]"
	var keys: Array = []
	for i in 8:
		keys.append(screen.editor.chars[i].key)
	for i in 7:
		var btn: Button = screen.editor.card_buttons[keys[i]]
		var sc: ScrollContainer = screen.editor.grid.get_parent()
		sc.ensure_control_visible(btn)
		await _wait()
		_click(btn.get_global_rect().get_center())
		await _wait()
	screen.form.text = long_name
	screen.form.text_changed.emit(long_name)
	_check(_has_text(screen, "已选 7 / 8") and screen.save_btn.disabled and screen.editor.strip.get_child(0).get_child_count() == 8, "7/8 不可保存，名单八槽固定")
	_shot("team-seven")
	var first_card: Control = screen.editor.grid.get_child(0)
	var detail := _find_button(first_card, "详情")
	var sc := screen.editor.grid.get_parent() as ScrollContainer
	sc.ensure_control_visible(detail)
	await _wait()
	_click(detail.get_global_rect().get_center())
	await _wait()
	_check(screen.editor.report.visible and _has_text(screen.editor.report, "⑤-S") and screen.editor.picked.size() == 7, "单击查看五条能力不会选中或移除成员")
	_press_caption(screen.editor.report, "关闭详情")
	await _wait()
	var eighth: Button = screen.editor.card_buttons[keys[7]]
	sc.ensure_control_visible(eighth)
	await _wait()
	_click(eighth.get_global_rect().get_center())
	await _wait()
	_check(_has_text(screen, "已选 8 / 8") and not screen.save_btn.disabled, "八名不同干员才允许保存")
	_shot("squad-editor-125")
	_press_caption(screen, "保存编队")
	await _wait()
	var records: Dictionary = store.squads(a)
	_check(records.size() == 1 and _label_with_text(screen, long_name) != null, "长队名按普通文本显示，不解析 BBCode")
	if records.is_empty():
		settings.set_value("font_scale", settings_scale)
		return
	var id: String = records.keys()[0]
	_press_caption(screen, "查看 / 编辑")
	await _wait()
	screen.editor.toggle(keys[0])
	screen.form.text = "废弃改名"
	_press_caption(screen, "取消编辑")
	await _wait()
	_check(store.squad(a, id).keys == keys and store.squad(a, id).name == long_name, "取消既不改名也不改成员")
	_press_caption(screen, "删除")
	await _wait()
	_check(_find_button(screen, "确认删除编队") != null and store.squads(a).size() == 1, "删除需确认")
	_press_caption(screen, "取消删除")
	await _wait()
	_check(store.squads(a).size() == 1, "取消删除保留队伍")
	_press_caption(screen, "返回账号")
	await _wait()
	var profiles: Control = main.current_screen
	profiles.form.text = "仅用于隔离验收"
	_press_caption(profiles, "创建并启用")
	await _wait()
	var b: String = store.active_id()
	_press_caption(profiles, "预设编队")
	await _wait()
	_check(_has_text(main.current_screen, "创建第一支编队") and not _has_text(main.current_screen, long_name), "切换档案立即隔离预设列表")
	store.select_profile(a)
	main.show_screen("levels")
	await _wait()
	_shot("levels-125")
	var mission: Control = main.current_screen.find_child("Mission_03", true, false)
	var scroll := mission.get_parent().get_parent() as ScrollContainer
	var hard: Button = mission.find_child("Difficulty_hard", true, false)
	scroll.ensure_control_visible(hard)
	await _wait()
	_click(hard.get_global_rect().get_center())
	await _wait()
	var enter := _find_button(mission, "进入")
	scroll.ensure_control_visible(enter)
	await _wait()
	_click(enter.get_global_rect().get_center())
	await _wait()
	if main.current_name != "team":
		_check(false, "首次点击进入关卡成功进入编队")
		settings.set_value("font_scale", settings_scale)
		return
	var team: Control = main.current_screen
	_check(not team.manual and team.picked.is_empty() and _has_text(team, "难度 · 困难"), "关卡选择保留困难，直接展示预设八人，无需逐一点选")
	_shot("preset-deploy-125")
	_press_caption(team, "管理编队")
	await _wait()
	_press_caption(main.current_screen, "返回出战准备")
	await _wait()
	team = main.current_screen
	_check(team.level == 2 and team.difficulty == "hard" and team.official_run, "往返编队管理保留关卡、难度及正式标记")
	# Compare RNG from both actual TeamScreen launch buttons. Only the test fixes the seed.
	team.map_seed = 41
	seed(5130)
	_press_caption(team, "使用此编队出战")
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	var choices: Array = g.setup_choices.map(func(c): return c.key)
	_check(g.roster == keys and choices.size() == 4 and g.frontline_roles().is_empty() and g.setup_pick == 2 and battle.settlement.profile_id == a, "实际正式出战固定档案，开局仅随机四选二")
	var start_pair := choices.slice(0, 2)
	g.begin_setup(start_pair)
	g.open_recruit(10)
	var offer: Array = g.modal.choices.duplicate()
	_check(g.frontline_roles().size() == 2 and offer.all(func(k): return k in keys and k not in start_pair), "两人部署后正常只从携带名单招募")
	var order := keys.duplicate(); order.reverse()
	main.show_screen("team", {"level": 2, "difficulty": "hard", "map_seed": 41, "official_run": false, "manual": true, "pick": order})
	await _wait()
	seed(5130)
	_press_caption(main.current_screen, "开始挑战")
	await _wait()
	var manual_game: Game = main.current_screen.game
	_check(manual_game.roster == order and manual_game.setup_choices.map(func(c): return c.key) == choices and manual_game.landing_pos == g.landing_pos, "同种子同八人手选、预设一致，队列次序不改变四选二概率")
	manual_game.begin_setup(start_pair)
	manual_game.open_recruit(10)
	_check(manual_game.modal.choices == offer, "同种子同八人的后续招募顺序一致")
	main.show_screen("team", {"level": 1, "difficulty": "normal", "official_run": false})
	await _wait()
	_press_caption(main.current_screen, "管理编队")
	await _wait()
	_press_caption(main.current_screen, "返回出战准备")
	await _wait()
	_press_caption(main.current_screen, "使用此编队出战")
	await _wait()
	_check(main.current_screen.game.difficulty == "normal" and not main.current_screen.settlement.eligible, "普通难度保持且调试局不变正式")
	# Remove the definition after a formal launch; the run has an immutable roster snapshot.
	main.show_screen("team", {"level": 2, "difficulty": "hard"})
	await _wait()
	_press_caption(main.current_screen, "使用此编队出战")
	await _wait()
	battle = main.current_screen
	g = battle.game
	main.current_screen.game.begin_setup(g.setup_choices.slice(0,2).map(func(c): return c.key))
	g.round = 13
	g.start_round()
	var before_balance: int = store.profile(a).orundum
	store.select_profile(b)
	g.true_damage_enemy(g.enemies[0], 999)
	await _wait()
	_check(g.level_won and store.profile(a).orundum == before_balance + 20 and store.profile(b).orundum == 0 and _has_text(battle.modal_layer, "实际入账 20"), "胜利最后一杀入账开局绑定的账号，不跟随此刻选择")
	_shot("receipt-win")
	store.select_profile(a)
	main.show_screen("squads")
	await _wait()
	_press_caption(main.current_screen, "删除")
	await _wait()
	_press_caption(main.current_screen, "确认删除编队")
	await _wait()
	_check(store.squads(a).is_empty(), "确认删除仅移除预设")
	# Capture the replay handler on a real terminal screen, then delete the selected preset before clicking it.
	var copy: Dictionary = store.save_squad(a, "", "临时快照", keys)
	main.show_screen("team", {"level": 2, "difficulty": "hard"})
	await _wait()
	_press_caption(main.current_screen, "使用此编队出战")
	await _wait()
	battle = main.current_screen
	g = battle.game
	g.begin_setup(g.setup_choices.slice(0,2).map(func(c): return c.key))
	g.lose_hp(g.frontline_roles()[0], 20)
	await _wait()
	store.delete_squad(a, copy.id)
	_press_caption(battle.modal_layer, "再玩一次")
	await _wait()
	_check(main.current_screen.game.roster == keys and main.current_screen.game.difficulty == "hard", "预设删除后再玩一次仍使用旧局八人快照")
	settings.set_value("font_scale", settings_scale)

func _test_difficulty_flow(main: Control) -> void:
	main.show_screen("levels")
	await _wait()
	var screen: Control = main.current_screen
	var training: Control = screen.find_child("Mission_01", true, false)
	var chapter_one: Control = screen.find_child("Mission_02", true, false)
	var chapter_two: Control = screen.find_child("Mission_03", true, false)
	_check(training.find_child("Difficulty_easy", true, false) == null, "训练室无难度选择")
	_check(chapter_one.find_child("Difficulty_easy", true, false).button_pressed and chapter_two.find_child("Difficulty_easy", true, false).button_pressed, "切尔诺伯格、龙门外环各自默认简单")
	var scroll := chapter_two.get_parent().get_parent() as ScrollContainer
	var hard: Button = chapter_two.find_child("Difficulty_hard", true, false)
	scroll.ensure_control_visible(hard)
	await _wait()
	_click(hard.get_global_rect().get_center())
	await _wait()
	_check(hard.button_pressed and _has_text(chapter_two, "清场基础伤害 +1") and chapter_one.find_child("Difficulty_easy", true, false).button_pressed, "点选困难更新龙门说明，不影响切尔诺伯格")
	_shot("difficulty-longmen-hard")
	var enter := _find_button(chapter_two, "进入")
	scroll.ensure_control_visible(enter)
	await _wait()
	_click(enter.get_global_rect().get_center())
	await _wait()
	_check(main.current_name == "team" and main.current_screen.difficulty == "hard" and _has_text(main.current_screen, "难度 · 困难"), "选队页保留并显示选中的难度")
	if main.current_name != "team":
		return
	var team: Control = main.current_screen
	for i in 8:
		team._toggle(team.chars[i]["key"])
	await _wait()
	_click(team.go_btn.get_global_rect().get_center())
	await _wait()
	_check(main.current_name == "battle", "选队完成后用真实按钮开始挑战")
	if main.current_name != "battle":
		return
	var battle: Control = main.current_screen
	var g: Game = battle.game
	_check(g.difficulty == "hard" and _has_text(battle, "难度 · 困难") and g.enemies[0]["hp"] == 11, "战斗应用并显示龙门困难难度")
	g.begin_setup(["melan", "kroos"])
	battle.banner_layer.hide()
	g.lose_hp(g.char_by_key["melan"], 20)
	await _wait()
	var retry := _find_button(battle.modal_layer, "再玩一次")
	_check(retry != null, "失败时可在结算页重开")
	if retry != null:
		_click(retry.get_global_rect().get_center())
		await _wait()
		_check(main.current_screen.game != g and main.current_screen.game.difficulty == "hard" and main.current_screen.game.roster == g.roster, "真实重开保留关卡难度和携带阵容")

func _test_longmen(main: Control) -> void:
	main.show_screen("battle", {"level":1, "roster":["melan", "kroos", "greyy", "fang"]})
	await _wait()
	var chernobog: Control = main.current_screen
	var chernobog_rows := {}
	for room in chernobog.game.rooms:
		chernobog_rows[room.y] = true
	_check(not _has_text(chernobog.board, chernobog.game.battlefield_name()) and chernobog.board.get_child_count() == chernobog_rows.size(),
		"切尔诺伯格棋盘不再占用标题条高度，每层房间直接进入地图")
	_shot("chernobog-map-without-title")

	main.show_screen("levels")
	await _wait()
	var card: Control = main.current_screen.find_child("Mission_03", true, false)
	var scroll := card.get_parent().get_parent() as ScrollContainer
	scroll.ensure_control_visible(card)
	await _wait()
	var enter := _find_button(card, "进入")
	_check(enter != null and not enter.disabled, "龙门外环从关卡列表开放进入")
	if enter == null:
		return
	_click(enter.get_global_rect().get_center())
	await _wait()
	_check(main.current_name == "team" and main.current_screen.level == 2, "龙门外环进入选队界面")

	main.show_screen("battle", {"level":2, "map_seed":41, "roster":["melan","kroos","glaze","greyy"]})
	await _wait()
	var battle: Control = main.current_screen
	var g: Game = battle.game
	var map = battle.map_view
	_check(map != null and map.world.get_child_count() == 25 and g.map_links().size() == 28, "同一棋盘含 25 格与 28 条实际相邻边")
	_check(battle.map_backdrop != null and battle.map_backdrop.texture != null and battle.map_backdrop.modulate.a < 0.6, "指定 B 站原图导入并保留半透明暗化处理")
	_check(_has_text(battle.modal_layer, g.pos_name(g.landing_pos)) and _has_text(battle.modal_layer, "招募位域"), "开局部署提示实际随机落点")
	_shot("longmen-landing")
	g.begin_setup(["melan", "kroos"])
	battle.banner_layer.hide()
	await _wait()
	_check(_has_text(battle.top_right, "T7 警报试鸣"), "时间之轮初始提示 T7")
	var progress: Control = battle.top_right.get_node("DispatchProgress")
	_check(_has_text(progress, "调度进度") and _has_text(progress, "0/3") and progress.tooltip_text.contains("跨轮"), "战斗顶栏显示调度进度和规则提示")
	g.hand = [{"id": -321, "rank": 2, "suit": "H"}]
	g.discard = [{"id": -322, "rank": 2, "suit": "D"}]
	g.emit_changed()
	await _wait()
	var hand_point := _card_point(battle.hand_box, 0)
	var drop: Vector2 = map.get_global_rect().get_center()
	var hand_drag_center: Vector2 = map.center
	_move(hand_point)
	_button(hand_point, true)
	_move(drop, true)
	_button(drop, false)
	await _wait()
	_check(g.hand.is_empty() and _has_text(battle.top_right.get_node("DispatchProgress"), "1/3"), "从手牌拖入龙门棋盘能正常出牌并实时更新调度进度")
	_check(map.center == hand_drag_center, "从手牌起手的拖拽不会误拖棋盘")
	var locate: Button = battle.board.find_child("Locate_melan", true, false)
	_check(locate != null and locate.icon != null and locate.text.is_empty() and locate.size == Vector2(64, 64)
		and locate.tooltip_text.contains(g.pos_name(g.landing_pos)) and locate.accessibility_name == locate.tooltip_text, "干员定位是方形头像，辅助名称和悬停提示保留坐标")
	var fit: Button = battle.board.find_child("FitTacticalMap", true, false)
	_click(fit.get_global_rect().get_center())
	await _wait()
	_check(is_equal_approx(map.zoom_factor, map.fit_scale()) and map.get_global_rect().encloses(map.world.get_global_rect()), "全图按钮使五层同时可见")
	_shot("longmen-overview")

	var subj: Dictionary = g.char_by_key["melan"]
	var pending := {"type":"moveTarget", "char":subj, "targets":[{"y":1,"x":1}]}
	g.pending = pending
	g.emit_changed()
	await _wait()
	var cursor: Vector2 = map.get_global_rect().get_center() + Vector2(62, 20)
	var local: Vector2 = map.get_global_transform().affine_inverse() * cursor
	var anchored: Vector2 = map.local_to_map(local)
	var anchor_cell: Vector2i = map._view_cell(anchored)
	var anchor_rect: Rect2 = map._rects[anchor_cell]
	var fraction := (anchored - anchor_rect.position) / anchor_rect.size
	var zoom: float = map.zoom_factor
	_button(cursor, true, MOUSE_BUTTON_WHEEL_UP)
	await _wait()
	anchor_rect = map._rects[anchor_cell]
	_check(map.zoom_factor > zoom and (map.local_to_map(local) as Vector2).distance_to(anchor_rect.position + fraction * anchor_rect.size) < 0.1, "滚轮缩放及切换详略保留光标指向的房间位置")
	_check(is_same(g.pending, pending), "缩放地图不消耗正等待的选择")
	_button(cursor, true, MOUSE_BUTTON_WHEEL_DOWN)
	await _wait()
	_check(is_equal_approx(map.zoom_factor, zoom), "滚轮向下缩小")
	var plus: Button = battle.board.find_child("ZoomIn", true, false)
	var minus: Button = battle.board.find_child("ZoomOut", true, false)
	var button_anchor: Vector2 = map.center
	anchor_cell = map._view_cell(button_anchor)
	anchor_rect = map._rects[anchor_cell]
	fraction = (button_anchor - anchor_rect.position) / anchor_rect.size
	_click(plus.get_global_rect().get_center())
	await _wait()
	anchor_rect = map._rects[anchor_cell]
	_check(map.zoom_factor > zoom and map.center.distance_to(anchor_rect.position + fraction * anchor_rect.size) < 0.1 and is_same(g.pending, pending), "加号围绕当前房间中心视点放大且保留待选行动")
	_click(minus.get_global_rect().get_center())
	await _wait()
	_check(is_equal_approx(map.zoom_factor, zoom), "减号缩小地图")
	var center_before: Vector2 = map.center
	_move(cursor)
	_button(cursor, true, MOUSE_BUTTON_MIDDLE)
	_move(cursor + Vector2(40, -34))
	_button(cursor + Vector2(40, -34), false, MOUSE_BUTTON_MIDDLE)
	_check(is_equal_approx(map.center.distance_to(center_before), 0.0), "中键不再拖动棋盘")
	_move(cursor)
	_button(cursor, true)
	_move(cursor + Vector2(40, -34), true)
	_button(cursor + Vector2(40, -34), false)
	await _wait()
	_check(map.center.distance_to(center_before) > 30 and is_same(g.pending, pending), "按住左键平移，而不提交当前选择")
	locate = battle.board.find_child("Locate_melan", true, false)
	_click(locate.get_global_rect().get_center())
	await _wait()
	var actual_room: Control = battle.board.find_child("Room_" + g.pos_name(subj["pos"]).replace("-", "_"), true, false)
	_check(map.get_global_rect().has_point(actual_room.get_global_rect().get_center()) and is_same(g.pending, pending) and not battle.unit_layer.visible, "点击头像只定位实际房间，不打开详情或消耗选择")
	g.pending = null
	g.emit_changed()
	await _wait()

	map.center_on(Vector2i(3, 1))
	await _wait()
	var guard: Dictionary = g.enemies.filter(func(e): return e["spawnTag"] == "north_guard")[0]
	var unit: Control = battle.unit_nodes.get("e:" + str(guard["uid"]))
	_check(unit != null and (unit.get_child(0) as TextureRect).texture != null, "封控盾卫在真实战场正确加载 PRTS 图片")
	if unit != null:
		var unit_point := unit.get_global_rect().get_center()
		center_before = map.center
		_move(unit_point)
		_button(unit_point, true)
		_move(unit_point + Vector2(42, 24), true)
		_button(unit_point + Vector2(42, 24), false)
		await _wait()
		_check(map.center.distance_to(center_before) > 30 and not battle.unit_layer.visible, "从敌人头像左拖只平移，不打开详情")
		_click(unit.get_global_rect().get_center())
	await _wait()
	_check(_has_text(battle.inspector, "未警戒") and battle.shown_keywords.has("警戒"), "敌人详情与关键词栏显示警戒说明")
	_shot("longmen-detail")
	_escape()
	await _wait()
	var guard_room: Control = battle.board.find_child("Room_1_3", true, false)
	var detail: Control = guard_room.get_meta("detail")
	var spacer: Control
	for child in detail.get_children():
		if child.get_class() == "Control" and (child.size_flags_vertical & Control.SIZE_EXPAND):
			spacer = child
			break
	_check(spacer != null and spacer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "房间内部占比最大的空白装饰不再拦截左键")
	if spacer != null:
		var drag_point := spacer.get_global_rect().get_center()
		_move(drag_point)
		center_before = map.center
		_button(drag_point, true)
		_move(drag_point + Vector2(30, -26), true)
		await _wait()
		_check(map.center.distance_to(center_before) > 30, "从有装饰控件的房间内部按住左键能平移")
		var mid_drag: Vector2 = map.center
		g.emit_changed()
		await _wait()
		_move(drag_point + Vector2(52, -44), true)
		_button(drag_point + Vector2(52, -44), false)
		_check(map.center.distance_to(mid_drag) > 20, "战斗刷新重建房间时保持拖动，但旧目标不会被点击")
		map.center_on(Vector2i(3, 1))
		await _wait()
		guard_room = battle.board.find_child("Room_1_3", true, false)
	var task: Control = _task_tiles(guard_room)[0]
	_click(task.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _wait()
	_check(_has_text(battle.task_detail_layer, "初始封控盾卫") and _has_text(battle.task_detail_layer, "T11") and _has_text(battle.task_detail_layer, "藏品"), "右键详情包含守卫条件、截止轮和奖励")
	_escape()
	await _wait()
	var touch_detail := task.find_child("TaskDetails", true, false) as Button
	_click(touch_detail.get_global_rect().get_center())
	await _wait()
	_check(battle.task_detail_layer.visible and _has_text(battle.task_detail_layer, "初始封控盾卫"), "连续棋盘可直接点任务详情")
	_escape()
	await _wait()
	g.move_char(subj, {"y":1,"x":2}, true)
	g.pending = {"type":"action", "char":subj}
	g.do_action("attack")
	await _wait()
	unit = battle.unit_nodes["e:" + str(guard["uid"])]
	var attack_point := unit.get_global_rect().get_center()
	var attack = g.pending
	var guard_hp: int = guard["hp"]
	_move(attack_point)
	_button(attack_point, true)
	_move(attack_point - Vector2(40, 10), true)
	_move(attack_point, true)
	_button(attack_point, false)
	_check(is_same(g.pending, attack) and guard["hp"] == guard_hp, "越过拖动阈值后即使回到原敌人上也不提交攻击")
	_click(unit.get_global_rect().get_center())
	await _wait()
	_check(g.pending == null and guard["hp"] < guard_hp and not battle.unit_layer.visible, "短按可选敌人优先提交攻击，不打开详情")
	map.center_on(Vector2i(2, 2))
	await _wait()
	var ammo_room: Control = battle.board.find_child("Room_2_2", true, false)
	task = _task_tiles(ammo_room)[0]
	_click(task.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _wait()
	_check(_has_text(battle.task_detail_layer, "2 张调度牌和 1 张升级牌") and _has_text(battle.task_detail_layer, "二次任务"), "备用弹药详情显示两种奖励和上限")
	_shot("longmen-ammo")
	_escape()
	await _wait()

	g.move_char(subj, {"y":2,"x":2}, true)
	g.pending = {"type":"action", "char":subj}
	g.do_action("occupy")
	await _wait()
	ammo_room = battle.board.find_child("Room_2_2", true, false)
	task = _task_tiles(ammo_room)[0]
	var task_point := task.get_global_rect().get_center()
	var occupation = g.pending
	_move(task_point)
	_button(task_point, true)
	_move(task_point + Vector2(40, 15), true)
	_button(task_point + Vector2(40, 15), false)
	await _wait()
	_check(is_same(g.pending, occupation) and g.room(2, 2)["tasks"][0]["completed"] == 0, "从可占领任务上左拖不交付任务")
	g.move_char(subj, {"y":2,"x":1}, true)
	g.pending = {"type":"action", "char":subj}
	g.do_action("move")
	await _wait()
	var jump: Button = battle.board.find_child("NextMapTarget", true, false)
	_check(jump.visible and jump.text.contains("3"), "跨层可选目标提供定位按钮")
	# 第一项为横向邻居；第二项为北侧的楼梯目标。
	for i in 2:
		_click(jump.get_global_rect().get_center())
		await _wait()
	var target: Control = battle.board.find_child("Room_1_1", true, false)
	_check(map.get_global_rect().has_point(target.get_global_rect().get_center()) and absf(map.world.global_position.x - map.global_position.x) < 1 and g.pending != null, "定位另一层左端目标时贴齐地图边界，不自动选择")
	var move_point := target.get_global_rect().get_center()
	center_before = map.center
	_move(move_point)
	_button(move_point, true)
	_move(move_point + Vector2(41, 12), true)
	_button(move_point + Vector2(41, 12), false)
	await _wait()
	_check(subj["pos"] == {"y":2,"x":1} and g.pending != null and map.center.distance_to(center_before) > 30, "从可选移行格左拖不提交移动")
	move_point = target.get_global_rect().get_center()
	_move(move_point)
	_button(move_point, true)
	_check(g.pending != null, "地图选择在松开左键前不会提交")
	_move(move_point + Vector2(2, 2), true)
	_button(move_point + Vector2(2, 2), false)
	await _wait()
	_check(subj["pos"] == {"y":1,"x":1} and g.pending == null, "轻微抖动仍算短按，松开可跨层移行")
	locate = battle.board.find_child("Locate_melan", true, false)
	_check(locate != null and locate.text.is_empty() and locate.accessibility_name.ends_with("1-1"), "头像辅助名称实时更新移动后的坐标")

	g.round = 13
	g.start_round()
	var boss: Dictionary = g.enemies[0]
	boss["pos"] = {"y":1,"x":4}
	boss["hp"] = 15
	boss["actIdx"] = 1
	boss["upgrade"] = [{"id":-1,"rank":1,"suit":"S"}, {"id":-2,"rank":1,"suit":"C"}, {"id":-3,"rank":1,"suit":"S"}, {"id":-4,"rank":1,"suit":"C"}]
	g.refresh_enemy(boss)
	g.begin_enemy_turn()
	while g.phase == "enemy": g.enemy_step()
	await create_timer(0.80).timeout
	await _wait()
	_check(g.battlefield_name() == "封港闸廊" and not _has_text(battle.board, "封港闸廊") and map.world.get_child_count() == 5, "T14 保留关卡名称数据和一层可缩放战场，界面不重加标题栏")
	_check(_has_text(battle.board, "基础 8 / 至多 2 区") and _has_text(battle.action_panel, "至多 2 个房间"), "半血清场在地图与行动条同时显示伤害和目标数")
	_check(_has_text(battle.board, "全员余震 3") and _has_text(battle.action_panel, "全员余震 3"), "灰闸余震预告同时显示在房间和行动条")
	_check(_find_button(battle, "离开挑战领域") == null, "Boss 未完成时无离开选项")
	for key in ["longmen_patrol", "longmen_crossbow", "longmen_guard", "longmen_boss"]:
		var texture = ResourceLoader.load("res://Assets/Enemies/" + key + ".png")
		_check(texture is Texture2D and texture.get_width() == 158 and texture.get_height() == 158, "敌人图片已导入：" + key)
	_shot("longmen-warning")
	if shot_dir != "" and DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
		var mono := viewport.get_texture().get_image()
		# Remove hue (including the red warning border) to audit shape and contrast.
		mono.convert(Image.FORMAT_RGB8)
		mono.convert(Image.FORMAT_L8)
		_check(mono.save_png(shot_dir.path_join("longmen-warning-gray.png")) == OK, "灰度预警对照")
	g.true_damage_enemy(boss, 99)
	await _wait()
	var replay := _find_button(battle.modal_layer, "再玩一次")
	_check(replay != null and _has_text(battle.modal_layer, "封控指挥官"), "灰闸通关使用龙门结算文案")
	if replay != null:
		_click(replay.get_global_rect().get_center())
		await _wait()
		var replay_game: Game = main.current_screen.game
		_check(replay_game.level_id == 2 and replay_game.roster == g.roster and replay_game.map_seed != 41, "再玩一次保留关卡及名单，重抽新落点种子")


func _test_music(main: Control) -> void:
	var player: AudioStreamPlayer = root.get_node("Music").player
	var music = root.get_node("Music")
	main.show_screen("menu")
	await _wait()
	var menu_stream := player.stream
	var paths := {music.current_path: true}
	_check(player.playing and menu_stream is AudioStreamOggVorbis and menu_stream.loop, "主菜单背景音乐循环播放")
	main.show_screen("settings")
	await _wait()
	_check(is_same(player.stream, menu_stream) and player.playing, "进入主菜单设置不会重播或更换音乐")
	for level in range(3):
		main.show_screen("battle", {"level": level})
		await _wait()
		var stream := player.stream
		_check(not paths.has(music.current_path) and player.playing and stream is AudioStreamOggVorbis and stream.loop, "关卡 %d 使用独立循环配乐" % level)
		paths[music.current_path] = true
		main.open_pause()
		await _wait()
		_check(player.can_process() and player.playing and not player.stream_paused and is_same(player.stream, stream), "暂停关卡 %d 不打断背景音乐" % level)
		main.close_pause()
	main.show_screen("menu")
	await _wait()
	_check(player.playing and music.current_path.ends_with("/menu.ogg"), "离开关卡回到主菜单时恢复主菜单音乐")

func _enemy_card_has_atk(battle: Control, enemy: Dictionary, amount: int) -> bool:
	var holder: Control = battle.unit_nodes.get("e:" + str(enemy.uid))
	return holder != null and _has_text(holder.get_parent(), "攻 %d" % amount)

func _test_enemy_attack_readouts(main: Control) -> void:
	# Standard and continuous maps exercise both real strikes. Keep the enemy alive.
	for level in [0, 2]:
		main.show_screen("battle", {"level": level, "map_seed": 0, "official_run": false})
		await _wait()
		var battle: Control = main.current_screen
		var g: Game = battle.game
		g.enemies.clear()
		g.phase = "play"
		g.rooms = []
		for x in range(1, 4):
			g.rooms.append({"x": x, "y": 1, "name": "力量验收", "locked": false, "tasks": []})
		g._index_rooms()
		var key := "greyy" if level == 0 else "rope"
		g.recruit(key, {"x": 1, "y": 1})
		var unit: Dictionary = g.char_by_key[key]
		var pos := {"x": 2 if level == 0 else 3, "y": 1}
		var enemy: Dictionary = g.spawn_enemy("slug", pos)
		g.spawn_enemy("slug", pos) # crowded layout
		enemy.hp = 80
		enemy.upgrade = [Game.make_card({"r": 6}), Game.make_card({"r": 6})]
		g.refresh_enemy(enemy)
		unit.upgrade = [Game.make_card({"r": 5}), Game.make_card({"r": 5})] if level == 0 else [Game.make_card({"r": 3}), Game.make_card({"r": 3}), Game.make_card({"r": 3})]
		g.refresh_char(unit)
		battle.game.emit_changed()
		await _wait()
		_check(enemy.atkEff == 4 and _enemy_card_has_atk(battle, enemy, 4), key + " 拥挤地图显示升级后的攻 4")
		_shot("rework-atk-before-" + key)
		g.perform_attack(unit, enemy)
		await _wait()
		_check(enemy.hp > 0 and enemy.str == -1 and _enemy_card_has_atk(battle, enemy, 3), key + " 实际减力后，未点击详情的外侧攻立刻变 3")
		_shot("rework-atk-after-" + key)
		battle._open_unit_details("enemy", enemy)
		await _wait()
		var atk_label := _label_with_text(battle.inspector, "攻击力")
		var atk_value: RichTextLabel = atk_label.get_parent().get_child(1) if atk_label != null else null
		_check(atk_value != null and atk_value.get_parsed_text() == "3", key + " 详情同为 3")
		_shot("rework-atk-detail-" + key)
		battle._close_unit_details()
		var hp := g.core_hp
		var origin: Dictionary = unit.pos.duplicate()
		unit.pos = enemy.pos.duplicate()
		unit.shield = 0
		g.phase = "enemy"
		g.current_enemy = enemy
		g.enemy_plan = [{"t": "attack"}]
		g.enemy_step()
		_check(hp - g.core_hp == 3 and g.logs.any(func(entry): return entry.cls == "enemyAttack" and "1 次 × 3" in entry.text), key + " 无防护目标实扣 3，伤害日志为 1 × 3")
		_shot("rework-atk-hit-" + key)
		g.phase = "play"
		unit.pos = origin
		enemy.shield = 0
		for i in 4:
			g.perform_attack(unit, enemy)
		await _wait()
		_check(g.enemy_attack_value(enemy) == 0 and _enemy_card_has_atk(battle, enemy, 0), key + " 多次减力归零，不显示负攻")
		g.start_round()
		await _wait()
		_check(enemy.str == 0 and _enemy_card_has_atk(battle, enemy, 4), key + " 我方新回合清掉力量，外侧即时恢复攻 4")
		enemy.str = 2
		g.emit_changed()
		await _wait()
		_check(_enemy_card_has_atk(battle, enemy, 6) and g.enemy_damage_with_strength(enemy, 8) == 10, key + " 正力量攻 6；专项基础 8 独立结算为 10")

func _test_round_six(main: Control) -> void:
	var avatars := {}
	var app := root.get_node("App")
	for key in ["platinum", "wayfarer"]:
		var paths: Array = PortraitAssets.ELITE_ZERO_AVATARS[key]
		var tex: Texture2D = app.avatar_texture(paths[0])
		if require_elite_zero_avatars:
			var source_path := PortraitAssets.PRIVATE + "avatar_" + String(key) + ".png"
			_check(tex is AtlasTexture and tex.resource_path == paths[1] and tex.atlas != null and tex.atlas.resource_path == source_path and tex.get_width() == tex.get_height(), key + " 加载 PRTS 精英零原图的正方形头像，而非精二立绘")
		if tex != null:
			avatars[key] = tex
	var store = root.get_node("Profiles").store
	_check(preload("res://Tests/CognitionFixture.gd").unlock_through(store, store.active_id(), 6), "通行证解锁第六轮编队所需角色")
	var keys := ["platinum", "wayfarer", "melan", "fang", "hibisc", "rope", "greyy", "folivo"]
	var saved: Dictionary = store.save_squad(store.active_id(), "", "第六轮编队验收", keys)
	_check(saved.ok, "新角色可保存入八人预设")
	main.show_screen("team", {"level": 0, "official_run": false, "manual": true})
	await _wait()
	var team = main.current_screen
	for key in keys:
		team._toggle(key)
	_check(not team.go_btn.disabled and team.picked.has("platinum") and team.picked.has("wayfarer"), "新角色可手选并达到出战条件")
	for key in avatars:
		_check(_has_texture(team.grid, avatars[key]) and _has_texture(team.picker.strip, avatars[key]), key + " 手选卡片和编队槽位显示同一精英零头像")
	team._mode(false)
	team.preset_id = saved.get("id", "")
	team._refresh_go()
	_check(not team.go_btn.disabled, "预设可带两名新角色出战")
	for key in avatars:
		_check(_has_texture(team.body, avatars[key]), key + " 预设编队显示精英零头像")
	if avatars.size() == 2:
		await _wait()
		_shot("round6-elite-zero-squad")
	team._start()
	await _wait()
	if main.current_name != "battle":
		_check(false, "预设进入战斗")
		return
	var battle = main.current_screen
	var g: Game = battle.game
	_check(g.roster.has("platinum") and g.roster.has("wayfarer"), "出战名单保留两名新角色")
	if not avatars.is_empty():
		g.phase = "play"
		g.open_recruit(99)
		await _wait()
		for key in avatars:
			_check(_has_texture(battle.modal_layer, avatars[key]), key + " 局内招募显示精英零头像")
		g.modal = null
		g.phase = "setup"
	g.begin_setup(["platinum", "wayfarer"])
	var p: Dictionary = g.char_by_key.platinum
	var w: Dictionary = g.char_by_key.wayfarer
	p.upgrade.assign([Game.make_card({"r": 1}), Game.make_card({"r": 5, "suit": "S"})])
	w.upgrade.assign([Game.make_card({"r": 3})])
	g.refresh_char(p)
	g.refresh_char(w)
	g.emit_changed()
	await _wait()
	for key in avatars:
		var unit_node: Control = battle.unit_nodes.get("c:" + String(key))
		_check(unit_node != null and _has_texture(unit_node, avatars[key]), key + " 地图棋子显示精英零头像")
		battle._open_unit_details("char", g.char_by_key[key])
		await _wait()
		_check(_has_texture(battle.inspector, avatars[key]), key + " 单位详情显示精英零头像")
		_shot("round6-elite-zero-" + key)
	battle._open_unit_details("char", p)
	await _wait()
	_check(_has_text(battle.keyword_list, "无限统领") and _has_text(battle.keyword_list, "永恒"), "白金关键词副栏说明无限统领和永恒")
	battle._use_unit_command(p, p.def.abilities[2])
	await _wait()
	_press_caption(battle.action_bar, "弃置 ♠5")
	await _wait()
	_check(g.pending == null and p.upgrade.size() >= 3, "白金支付按钮提交并把牌加入升级区")
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": w}
	g.do_action("tactic")
	g.choose_tactic("a1")
	await _wait()
	var holder: Control = battle.unit_nodes["c:wayfarer"]
	_click(holder.get_global_rect().get_center())
	await _wait()
	var engines := g._floating_engines()
	var icon: Texture2D = root.get_node("App").avatar_texture(PortraitAssets.ENGINE_ICON)
	if require_round_six_icon:
		_check(icon != null and icon.resource_path == PortraitAssets.PRIVATE_ENGINE_ICON and icon.get_size() == Vector2(128, 128), "本地加载 128×128 的 PRTS 座浅纹理")
	_check(engines.size() == 1, "可从占用中的地图格生成浮游引擎")
	if not engines.is_empty():
		var engine: Dictionary = engines[0]
		battle._open_unit_details("char", engine)
		await _wait()
		_check(_has_text(battle.inspector, "受损 0/3") and _has_text(battle.inspector, "无花色") and _has_text(battle.keyword_list, "浮游引擎"), "引擎详情显示独立进度、无花色和关键词")
		if icon != null:
			_check(_has_texture(battle.unit_nodes["c:" + String(engine.key)], icon), "引擎棋子使用座浅纹理")
			_check(_has_texture(battle.inspector, icon), "引擎详情使用同一座浅纹理")
		else:
			_check(_has_text(battle.inspector, "当前版本未包含「座浅」图标"), "缺图时明确提示")
		_shot("round6-engine-details")
		battle._close_unit_details()
	if not g.shared_upgrade_enabled:
		p.upgrade.assign(Game.SUITS.map(func(suit): return Game.make_card({"r": 3, "suit": suit})))
		p.upgrade.append(Game.make_card({"r": 4, "suit": "D"}))
		g.refresh_char(p)
	_check(g.active(p, "a5") and g.shared_upgrade_enabled, "四张异花色的 3 加一张 4 激活白金共享升级区")
	g.gain_upgrade_cards(1, "界面回归")
	await _wait()
	_check(_has_text(battle.modal_layer, "共享升级区") and not _has_text(battle.modal_layer, "浮游引擎"), "升级面板标明共享区且不显示引擎为收牌选项")
	_shot("round6-shared-upgrade")
	if icon != null or not avatars.is_empty():
		main.open_pause("codex")
		main.pause_screen.show_codex("chars")
		await _wait()
		if icon != null:
			_check(_has_texture(main.pause_screen, icon), "暂停图鉴使用同一座浅纹理")
		for key in avatars:
			_check(_has_texture(main.pause_screen, avatars[key]), key + " 暂停图鉴显示精英零头像")
		main.close_pause()
		main.show_screen("codex", {"sel": "floating_engine"})
		await _wait()
		if icon != null:
			_check(_has_texture(main.current_screen.grid_box, icon), "主菜单图鉴使用同一座浅纹理")
		for key in avatars:
			_check(_has_texture(main.current_screen.grid_box, avatars[key]), key + " 主菜单图鉴显示精英零头像")
	if saved.ok:
		store.delete_squad(store.active_id(), saved.id)
