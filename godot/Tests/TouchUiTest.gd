extends SceneTree
## Godot --path godot --script res://Tests/TouchUiTest.gd -- --touch-ui
## Feed Android's emulated mouse + raw touch in the same order as Godot Input.

var checks := 0
var fails := 0
var main: Control
var _primary := -1

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, desc: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		printerr("[FAIL TOUCH] ", desc)

func _frames(count := 4) -> void:
	for i in count:
		await process_frame

func _mouse_move(point: Vector2, relative := Vector2.ZERO, down := false) -> void:
	var m := InputEventMouseMotion.new()
	m.device = InputEvent.DEVICE_ID_EMULATION
	m.position = point
	m.relative = relative
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(m, true)

func _touch(index: int, point: Vector2, pressed: bool, canceled := false) -> void:
	if pressed and _primary < 0:
		_primary = index
		_mouse_move(point)
	if index == _primary:
		var m := InputEventMouseButton.new()
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.position = point
		m.button_index = MOUSE_BUTTON_LEFT
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		m.pressed = pressed
		m.canceled = canceled
		root.push_input(m, true)
		if not pressed:
			_primary = -1
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = point
	e.pressed = pressed
	e.canceled = canceled
	root.push_input(e, true)

func _drag(index: int, from: Vector2, to: Vector2) -> void:
	if index == _primary:
		_mouse_move(to, to - from, true)
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = to
	e.relative = to - from
	root.push_input(e, true)

func _tap(point: Vector2) -> void:
	_touch(0, point, true)
	_touch(0, point, false)

func _snap() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--touch-shot="):
			RenderingServer.force_draw(false)
			root.get_texture().get_image().save_png(arg.trim_prefix("--touch-shot="))

func _settings() -> void:
	var settings := root.get_node("Settings")
	main.show_screen("settings")
	await _frames()
	var layout := main.current_screen.find_child("TouchLayout", true, false) as Button
	_check(layout != null, "手机显示触控布局开关")
	if layout == null:
		return
	var large := layout.size.y
	_check(large >= 64 and layout.text == "大按钮", "默认大按钮，高度至少 64")
	_tap(layout.get_global_rect().get_center())
	await _frames()
	_check(layout.size.y < large and layout.size.y >= 50 and layout.text == "紧凑", "紧凑模式即时缩小，仍保留触控热区")
	var disk := ConfigFile.new()
	_check(disk.load(settings.config_path) == OK and disk.get_value("settings", "touch_layout") == "compact", "布局偏好写入设置文件")
	_tap(layout.get_global_rect().get_center())
	await _frames()
	_check(settings.value("touch_layout") == "large", "可切回大按钮")
	var base_font := layout.get_theme_font_size("font_size")
	var font_slider := main.current_screen.find_child("font_scale", true, false) as HSlider
	var slider_rect := font_slider.get_global_rect()
	_tap(Vector2(slider_rect.end.x - 2, slider_rect.get_center().y))
	await _frames()
	_check(settings.value("font_scale") == 150 and layout.get_theme_font_size("font_size") == roundi(base_font * 1.5), "触控点按滑杆最右端达到 150%")
	for mode in ["compact", "large"]:
		settings.set_value("touch_layout", mode)
		for percent in [100, 125, 150, 125, 150]:
			font_slider.value = percent
			await _frames()
			var form: Control = font_slider.get_parent()
			while form != null and not form.has_method("_slider"):
				form = form.get_parent() as Control
			var labels := form.find_children("*", "Label", true, false)
			var heading: Label = labels.filter(func(l): return l.text == "设置")[0]
			var readout: Label = form._readouts.font_scale
			_check([heading.get_theme_font_size("font_size"), layout.get_theme_font_size("font_size"), readout.get_theme_font_size("font_size")] ==
				[roundi(24 * percent / 100.0), roundi(19 * percent / 100.0), roundi(16 * percent / 100.0)], "%s %d%% 实际控件三档字号" % [mode, percent])
	var go_back := main.current_screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "返回")[0] as Button
	_check(root.get_visible_rect().encloses(go_back.get_global_rect()), "手机最大字号时设置的返回按钮仍在视口内")
	settings.set_value("font_scale", 100)

func _scroll_team() -> void:
	main.show_screen("team", {"level": 2, "manual": true})
	await _frames()
	var team = main.current_screen
	var scroll := team.grid.get_parent() as ScrollContainer
	var card := team.grid.get_child(0) as Control
	var face := card.find_child("RecruitPortrait", true, false) as Control
	var p := face.get_global_rect().get_center()
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "干员列表确实可滚动")
	_touch(0, p, true)
	_check(team.picked.is_empty(), "指尖压住肖像不提前选中")
	var q := p - Vector2(0, 95)
	_drag(0, p, q)
	var moved := scroll.scroll_vertical
	_touch(0, q, false)
	_check(moved >= 70 and team.picked.is_empty(), "从肖像起手滑动能滚动且不误选")
	await _frames()
	var panel_rect := scroll.get_global_rect()
	p = face.get_global_rect().intersection(panel_rect).get_center()
	_tap(p)
	await _frames()
	_check(team.picked.size() == 1, "轻触干员卡仍能选中")

func _scroll_buttons_and_text() -> void:
	var app := root.get_node("App")
	var scroll: ScrollContainer = app.scroll()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(300, 240)
	scroll.size = Vector2(420, 260)
	root.add_child(scroll)
	var col := VBoxContainer.new()
	scroll.add_child(col)
	var button: Button = app.button("长段说明上方的按钮")
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(button)
	var clicked := [0]
	button.pressed.connect(func(): clicked[0] += 1)
	var text: RichTextLabel = app.make_rich("一段可以滑动的长说明。\n".repeat(40), 16)
	col.add_child(text)
	await _frames()
	var p := button.get_global_rect().get_center()
	var q := p - Vector2(0, 105)
	_touch(0, p, true)
	_drag(0, p, q)
	_touch(0, q, false)
	_check(scroll.scroll_vertical >= 90 and clicked[0] == 0, "从普通按钮起手也能滚动，松手不触发按钮")
	p = scroll.get_global_rect().get_center()
	q = p - Vector2(0, 75)
	var before := scroll.scroll_vertical
	_touch(0, p, true)
	_drag(0, p, q)
	_touch(0, q, false)
	_check(scroll.scroll_vertical >= before + 55, "点击穿透只读富文本，可以直接拖动说明")
	scroll.queue_free()
	await _frames()

func _map_and_hand() -> void:
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	await _frames(12)
	var battle = main.current_screen
	var map: Control = battle.map_view
	var g: Game = battle.game
	battle.banner_layer.hide()
	var fit := battle.board.find_child("FitTacticalMap", true, false) as Button
	_tap(fit.get_global_rect().get_center())
	var span := map.get_global_rect()
	var mid := span.get_center()
	var p := mid - Vector2(70, 0)
	var q := mid + Vector2(70, 0)
	var zoom: float = map.zoom_factor
	var anchor: Vector2 = map.local_to_map(mid - span.position)
	var anchor_cell: Vector2i = map._view_cell(anchor)
	var anchor_rect: Rect2 = map._rects[anchor_cell]
	var fraction := (anchor - anchor_rect.position) / anchor_rect.size
	var round_before := g.round
	var pending_before = g.pending
	_touch(0, p, true)
	_touch(1, q, true)
	_drag(0, p, p - Vector2(40, 0))
	_drag(1, q, q + Vector2(40, 0))
	anchor_rect = map._rects[anchor_cell]
	_check(map.zoom_factor > zoom * 1.4 and map.local_to_map(mid - span.position).distance_to(anchor_rect.position + fraction * anchor_rect.size) < 0.1, "双指张开保留中点所在房间的相对位置")
	var close_zoom: float = map.zoom_factor
	_drag(1, q + Vector2(40, 0), q)
	_check(map.zoom_factor < close_zoom, "双指捏合缩小")
	_touch(1, q, false)
	var center_before: Vector2 = map.center
	_drag(0, p - Vector2(40, 0), p - Vector2(65, 45))
	_touch(0, p - Vector2(65, 45), false)
	_check(map.center.distance_to(center_before) > 20 and g.round == round_before and is_same(g.pending, pending_before), "缩放后余指继续平移且不提交行动")

	map.center_on(Vector2i(3, 1))
	await _frames()
	var room := battle.board.find_child("Room_1_3", true, false) as Control
	var detail := room.find_child("TaskDetails", true, false) as Button
	p = detail.get_global_rect().get_center()
	q = p + Vector2(40, 30)
	center_before = map.center
	_touch(0, p, true)
	_drag(0, p, q)
	_touch(0, q, false)
	_check(map.center.distance_to(center_before) > 20 and not battle.task_detail_layer.visible, "按住房间详情也能拖动，不误开详情")
	map.center_on(Vector2i(3, 1))
	await _frames()
	p = detail.get_global_rect().get_center()
	_touch(0, p, true)
	_touch(0, p, false, true)
	_check(not battle.task_detail_layer.visible, "系统取消触摸不触发任务")
	_tap(p)
	await _frames()
	_check(battle.task_detail_layer.visible, "单指轻点详情只打开一次")
	zoom = map.zoom_factor
	_touch(0, mid - Vector2(55, 0), true)
	_touch(1, mid + Vector2(55, 0), true)
	_drag(1, mid + Vector2(55, 0), mid + Vector2(80, 0))
	_touch(1, mid + Vector2(80, 0), false)
	_touch(0, mid - Vector2(55, 0), false)
	_check(is_equal_approx(map.zoom_factor, zoom), "任务详情弹出时不会缩放背后的地图")
	battle.close_task_detail()
	await _frames()
	_snap()

	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	var ally: Dictionary = g.char_by_key["melan"]
	map.center_on(Vector2i(int(ally["pos"]["x"]), int(ally["pos"]["y"])))
	await _frames()
	var unit: Control = battle.unit_nodes["c:melan"]
	_tap(unit.get_global_rect().get_center())
	await _frames()
	_check(battle.unit_layer.visible and battle.keyword_panel.is_visible_in_tree(), "触屏轻点单位打开资料和关键词")
	if battle.unit_layer.visible:
		var details: ScrollContainer = battle.inspector_scroll
		var keywords: ScrollContainer = battle.unit_layer.find_child("UnitKeywordScroll", true, false)
		for scroll in [details, keywords]:
			var rect: Rect2 = scroll.get_global_rect()
			p = Vector2(rect.position.x + rect.size.x * 0.3, rect.position.y + rect.size.y * 0.7)
			q = p - Vector2(0, 130)
			var cam: Vector2 = map.center
			_touch(0, p, true)
			_drag(0, p, q)
			_touch(0, q, false)
			_check(scroll.scroll_vertical > 30 and map.center.is_equal_approx(cam), "%s 支持独立触屏滑动，不拖动背后地图" % scroll.name)
		zoom = map.zoom_factor
		_touch(0, mid - Vector2(55, 0), true)
		_touch(1, mid + Vector2(55, 0), true)
		_drag(1, mid + Vector2(55, 0), mid + Vector2(110, 0))
		_touch(1, mid + Vector2(110, 0), false)
		_touch(0, mid - Vector2(55, 0), false)
		_check(is_equal_approx(map.zoom_factor, zoom), "单位详情显示时不会缩放背后地图")
		var close := battle.unit_layer.find_child("CloseUnitDetails", true, false) as Button
		_tap(close.get_global_rect().get_center())
		await _frames()
		_check(not battle.unit_layer.visible, "手机可用关闭按钮返回地图")
	settings.set_value("font_scale", 100)
	await _frames()

	g.hand = [{"id": -321, "rank": 2, "suit": "H"}]
	g.discard = [{"id": -322, "rank": 2, "suit": "D"}]
	g.emit_changed()
	await _frames()
	var fan: Control = battle.hand_box
	var card: Control = fan._cards[0]
	_check(card.play_glow != null and card.play_glow.visible and card.play_glow.mouse_filter == Control.MOUSE_FILTER_IGNORE, "手机合法牌泛光不占触摸区域")
	var slot: Transform2D = fan.get("_slots")[0]
	p = fan.get_global_transform_with_canvas() * (slot * Vector2(29, 75))
	_touch(0, p, true)
	_touch(1, mid, true)
	_touch(1, mid, false)
	_touch(0, p, false)
	_check(g.hand.size() == 1, "第二根手指取消手牌拖拽，不会误出牌")
	var camera_before: Vector2 = map.center
	_touch(0, p, true)
	_drag(0, p, mid)
	await _frames()
	_check(fan._grabbed == 0 and card.play_glow.visible and card.play_glow.get_parent() == card, "触屏拖起时泛光跟随牌面")
	_touch(0, mid, false)
	await _frames()
	_check(g.hand.is_empty() and map.center.is_equal_approx(camera_before), "手牌可用单指拖出，且不移动地图")

func _battle_fx_input() -> void:
	# A 4:3 touch layout has more vertical space than the simulated phone viewport.
	root.size = Vector2i(1600, 1200)
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	await _frames(10)
	var b = main.current_screen
	var g: Game = b.game
	var cam: Control = b.map_view
	var ally: Dictionary = g.char_by_key["melan"]
	var foe: Dictionary = g.spawn_enemy("longmen_patrol", ally["pos"])
	g.damage_enemy(foe, 99, {"source": ally})
	await create_timer(0.18).timeout
	var cut: Control = b.performance.cut_in
	_check(cut.cue.get("key") == "melan", "平板布局实际击杀显示被动角落演出")
	var bounds := cam.get_global_rect()
	var a := Vector2(bounds.end.x - 41, bounds.position.y + 25)
	var prev: Vector2 = cam.center
	_touch(0, a, true)
	_drag(0, a, a - Vector2(56, 18))
	_touch(0, a - Vector2(56, 18), false)
	_check(cam.center.distance_to(prev) > 18, "击杀立绘显示时，从覆盖位置开始的触点仍可拖动地图")
	var mid := cam.get_global_rect().get_center()
	var l := mid - Vector2(70, 0)
	var r := mid + Vector2(70, 0)
	var zoom: float = cam.zoom_factor
	_touch(0, l, true)
	_touch(1, r, true)
	_drag(1, r, r + Vector2(60, 0))
	_touch(1, r + Vector2(60, 0), false)
	_touch(0, l, false)
	_check(cam.zoom_factor > zoom and cut.mouse_filter == Control.MOUSE_FILTER_IGNORE, "演出期间双指缩放仍接收输入")
	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	ally["upgrade"] = [Game.make_card({"r": 1, "suit": "S"}), Game.make_card({"r": 2, "suit": "H"})]
	g.refresh_char(ally)
	await create_timer(0.22).timeout
	var s_cue: Control = b.performance.s_cut_in
	var band := s_cue.get_rect()
	bounds = cam.get_global_rect()
	var screen: Vector2 = b.get_viewport_rect().size
	_check(band.is_equal_approx(Rect2(0, screen.y * 0.1, screen.x, screen.y * 0.8)), "触屏横屏 125% 时 S 带按实际视口 10/80/10")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--band-shot="):
			RenderingServer.force_draw(false)
			_check(root.get_texture().get_image().save_png(arg.trim_prefix("--band-shot=")) == OK, "触屏横屏 125% 八成画幅截图")
	a = s_cue.get_rect().intersection(cam.get_global_rect()).get_center()
	prev = cam.center
	_touch(0, a, true)
	_drag(0, a, a - Vector2(-56, -18))
	_touch(0, a - Vector2(-56, -18), false)
	_check(s_cue.visible and cam.center.distance_to(prev) > 18 and s_cue.mouse_filter == Control.MOUSE_FILTER_IGNORE, "S 横带覆盖期间真实触屏仍可拖动地图")

func _battle_reference() -> void:
	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	await _frames()
	var b: Control = main.current_screen
	var zoom: float = b.map_view.zoom_factor
	var center: Vector2 = b.map_view.center
	for node_name in ["TimeWheelDetails", "DispatchProgress"]:
		var btn := b.top_right.get_node(node_name) as Button
		_tap(btn.get_global_rect().get_center())
		await _frames()
		var text := b.map_info_layer.find_child("MapInfoText", true, false) as RichTextLabel
		_check(b.map_info_layer.visible and text != null and text.get_theme_font_size("normal_font_size") == 30, "%s 可点击打开 125%% 详情" % node_name)
		var close := _visible_button(b.map_info_layer, "返回战场")
		if close == null:
			_check(false, node_name + " 详情中有返回战场按钮")
			return
		_check(root.get_visible_rect().encloses(close.get_global_rect()), "横屏放大字号后返回键在视口内")
		_tap(close.get_global_rect().get_center())
		await _frames()
		_check(not b.map_info_layer.visible and b.map_view.zoom_factor == zoom and b.map_view.center == center, "详情关闭后镜头不变")
	_tap((b.top_right.get_node("PauseBattle") as Button).get_global_rect().get_center())
	await _frames()
	var rule := main.pause_screen.find_child("BattleRules", true, false) as Button
	_tap(rule.get_global_rect().get_center())
	await _frames()
	var rules_scroll := main.pause_screen.find_child("BattleRulesScroll", true, false) as ScrollContainer
	var a := rules_scroll.get_global_rect().get_center()
	_touch(0, a, true)
	_drag(0, a, a - Vector2(0, 110))
	var moved := rules_scroll.scroll_vertical
	_touch(0, a - Vector2(0, 110), false)
	_check(paused and moved > 45, "暂停菜单触屏入口可查规则并滑动长文")
	main.close_pause()
	var game: Game = b.game
	for i in 90:
		game.log_line("触屏战报 %d" % i)
	await _frames()
	var scroll: ScrollContainer = b.log_scroll
	a = scroll.get_global_rect().get_center()
	_touch(0, a, true)
	_drag(0, a, a + Vector2(0, 90))
	_touch(0, a + Vector2(0, 90), false)
	var after_drag := scroll.scroll_vertical
	game.log_line("新战报不会抢走回看")
	await _frames()
	_check(after_drag > 0 and scroll.scroll_vertical < b._log_bottom() - 20 and not b.log_latest_button.disabled, "触屏滑动战报后新增记录不拉回底部")
	_tap(b.log_latest_button.get_global_rect().get_center())
	await _frames()
	_check(absf(scroll.scroll_vertical - b._log_bottom()) < 2.0, "触屏可返回最新战报")
	settings.set_value("font_scale", 100)

func _recruitment_touch() -> void:
	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	main.show_screen("battle", {"level": 0, "demo": true})
	var b: Control = main.current_screen
	var g: Game = b.game
	g.open_recruit_all()
	await _frames()
	var pics: Array[Node] = b.modal_layer.find_children("RecruitPortrait", "Control", true, false)
	_check(pics.size() == g.modal.choices.size() and pics.all(func(p): return p.size == Vector2(124, 124)), "125% 触屏全量招募头像框统一")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--recruit-shot="):
			RenderingServer.force_draw(false)
			_check(root.get_texture().get_image().save_png(arg.trim_prefix("--recruit-shot=")) == OK, "触屏横屏 125% 全量招募截图")
	var first: Control = pics[0]
	var point := first.get_global_rect().get_center()
	_touch(0, point, true)
	_drag(0, point, point - Vector2(0, 140))
	_touch(0, point - Vector2(0, 140), false)
	_check(g.modal != null, "从头像起手滑动不误招募")
	var scroll := first.get_parent().get_parent().get_parent().get_parent() as ScrollContainer
	await _frames()
	var visible: Control
	for p in pics:
		if scroll.get_global_rect().encloses(p.get_global_rect()):
			visible = p
			break
	_check(visible != null, "滑动后仍有完整可点的头像")
	if visible != null:
		_tap(visible.get_global_rect().get_center())
		await _frames()
		_check(g.modal == null and g.frontline_roles().size() == 3, "轻点头像命中原招募卡片")
	settings.set_value("font_scale", 100)

func _round_five_shot(label: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--round5-shots="):
			RenderingServer.force_draw(false)
			_check(root.get_texture().get_image().save_png(arg.trim_prefix("--round5-shots=").path_join(label + ".png")) == OK, "触屏截图：" + label)

func _round_five_layout() -> void:
	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	settings.set_value("touch_layout", "large")
	main.show_screen("squads")
	await _frames()
	var screen: Control = main.current_screen
	screen._edit("")
	await _frames()
	for i in 7:
		screen.editor.toggle(screen.editor.chars[i].key)
	screen.form.text = "北线快速反应与机动补给编队"
	screen.form.text_changed.emit(screen.form.text)
	await _frames()
	var sc: ScrollContainer = screen.editor.grid.get_parent()
	var first := screen.editor.grid.get_child(0) as Control
	var tap_from := (first.find_child("RecruitPortrait", true, false) as Control).get_global_rect().get_center()
	var fixed_rect: Rect2 = screen.editor.strip.get_global_rect()
	_touch(0, tap_from, true)
	_drag(0, tap_from, tap_from - Vector2(0, 105))
	_touch(0, tap_from - Vector2(0, 105), false)
	await _frames()
	_check(sc.scroll_vertical > 50 and screen.editor.strip.get_global_rect().is_equal_approx(fixed_rect) and screen.save_btn.disabled, "125% 触屏滚动仍能查看 7/8 槽位，不误选")
	var btn: Button = screen.editor.card_buttons[screen.editor.chars[7].key]
	sc.ensure_control_visible(btn)
	await _frames()
	_tap(btn.get_global_rect().get_center())
	await _frames()
	_check(not screen.save_btn.disabled and screen.editor.picked.size() == 8 and screen.save_btn.get_global_rect().end.y < root.size.y, "触屏补齐八人后可直接按保存")
	_round_five_shot("squad-touch-125")
	_tap(screen.save_btn.get_global_rect().get_center())
	await _frames()
	main.show_screen("team", {"level": 2, "difficulty": "hard", "official_run": false, "map_seed": 41})
	await _frames()
	var team: Control = main.current_screen
	_check(not team.manual and not team.go_btn.disabled, "触屏选择关卡后可直接使用已保存编队")
	_round_five_shot("preset-touch-125")
	_tap(team.go_btn.get_global_rect().get_center())
	await _frames()
	if main.current_name != "battle":
		_check(false, "触屏编队出战未进入战斗")
		return
	var b: Control = main.current_screen
	var g: Game = b.game
	g.begin_setup(["melan", "kroos"])
	b.map_view.fit_board()
	await _frames()
	_round_five_shot("longmen-overview-touch-125")
	g.round = 13
	g.start_round()
	var boss: Dictionary = g.enemies[0]
	boss.pos = {"y": 1, "x": 4}
	boss.hp = 15
	boss.actIdx = 1
	boss.upgrade = [{"id":-1,"rank":1,"suit":"S"}, {"id":-2,"rank":1,"suit":"C"}, {"id":-3,"rank":1,"suit":"S"}, {"id":-4,"rank":1,"suit":"C"}]
	g.refresh_enemy(boss)
	g.begin_enemy_turn()
	while g.phase == "enemy": g.enemy_step()
	await create_timer(0.80).timeout
	await _frames()
	_check(not g.enemy_warnings().is_empty(), "触屏横屏实测灰闸标记在场")
	_round_five_shot("longmen-warning-touch-125")
	settings.set_value("font_scale", 100)

func _round_six_touch() -> void:
	main.show_screen("battle", {"level": 0, "official_run": false})
	var battle = main.current_screen
	var g: Game = battle.game
	g.begin_setup(["platinum", "wayfarer"])
	var p: Dictionary = g.char_by_key.platinum
	var w: Dictionary = g.char_by_key.wayfarer
	p.upgrade.assign([Game.make_card({"r": 1}), Game.make_card({"r": 5, "suit": "S"})])
	var payment_id = p.upgrade[1].id
	g.refresh_char(p)
	g.emit_changed()
	await _frames()
	_tap(battle.unit_nodes["c:platinum"].get_global_rect().get_center())
	await _frames()
	var command := _visible_button(battle.unit_layer, "发动统领")
	_check(command != null and not command.disabled, "轻点地图白金，在图鉴资料中找到可用统领")
	if command == null or command.disabled:
		return
	battle.inspector_scroll.ensure_control_visible(command)
	await _frames()
	_tap(command.get_global_rect().get_center())
	await _frames()
	_check(not battle.unit_layer.visible and g.pending != null and g.pending.type == "platinumPay", "轻点详情统领关闭图鉴，进入支付选择")
	var payment: Button
	for control in battle.action_bar.get_children():
		if control is Button and control.text.begins_with("弃置 "):
			payment = control
			break
	_check(payment != null and payment.get_global_rect().size.y >= 50.0, "触屏统领支付按钮有足够热区")
	if payment != null:
		_tap(payment.get_global_rect().get_center())
		await _frames()
	_check(g.pending == null and p.upgrade.size() == 3 and not p.upgrade.any(func(card): return card.id == payment_id)
		and g.discard.any(func(card): return card.id == payment_id), "触屏点按支付一张实体 5 并获得两张升级牌")
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": w}
	g.do_action("tactic")
	g.choose_tactic("a1")
	await _frames()
	var target: Control = battle.unit_nodes["c:wayfarer"]
	_tap(target.get_global_rect().get_center())
	await _frames()
	_check(g._floating_engines().size() == 1, "触屏点选房间实际提交旅骨战术")

func _visible_button(parent: Node, caption: String) -> Button:
	for b: Button in parent.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == caption:
			return b
	return null

func _run() -> void:
	Input.emulate_touch_from_mouse = true # Enable Godot ScrollContainer's touchscreen path on desktop.
	root.size = Vector2i(1600, 920)
	if DisplayServer.get_name() != "headless":
		root.notify_mouse_exited()
	root.notify_mouse_entered()
	var settings := root.get_node("Settings")
	var original: String = settings.config_path
	settings.config_path = "user://touch-ui-test-%d.cfg" % OS.get_process_id()
	settings.reload()
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _settings()
	await _scroll_team()
	await _scroll_buttons_and_text()
	await _map_and_hand()
	await _battle_fx_input()
	await _battle_reference()
	await _recruitment_touch()
	var profiles := root.get_node("Profiles")
	var old_store = profiles.store
	var fixture := "user://touch-squads-%d.json" % OS.get_process_id()
	profiles.store = preload("res://Scripts/ProfileStore.gd").new(fixture)
	profiles.store.ensure_active()
	_check(preload("res://Tests/CognitionFixture.gd").unlock_through(profiles.store, profiles.store.active_id(), 6), "用已解锁更长候选池验证触屏滚动")
	await _round_five_layout()
	await _round_six_touch()
	profiles.store = old_store
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(fixture + suffix):
			DirAccess.remove_absolute(fixture + suffix)
	for bus in [root.get_node("Sfx"), root.get_node("Music")]:
		for player: AudioStreamPlayer in bus.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
	main.queue_free()
	await create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	settings.config_path = original
	settings.reload()
	print("Touch UI: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
