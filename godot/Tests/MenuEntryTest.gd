extends SceneTree

var main: Control
var checks := 0
var failed := 0
var touch := false

func _initialize() -> void:
	call_deferred("_run")

func _frames() -> void:
	for _i in 6:
		await process_frame

func _check(result: bool, description: String) -> void:
	checks += 1
	if not result:
		failed += 1
		printerr("[FAIL MENU] ", description)

func _button(label: String) -> Button:
	for node in main.current_screen.find_children("*", "Button", true, false):
		if node.text == label:
			return node
	return null

func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.device = InputEvent.DEVICE_ID_EMULATION if touch else 0
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			root.push_input(finger, true)
	await _frames()

func _run() -> void:
	var settings := root.get_node("Settings")
	touch = root.get_node("App").touch_ui()
	settings.config_path = "user://menu-entry-%d.cfg" % OS.get_process_id()
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	for pct in [100, 125, 150]:
		settings.set_value("font_scale", pct)
		main.show_screen("menu")
		await _frames()
		var solo := _button("开始挑战")
		var coop := _button("局域网合作")
		var page: ScrollContainer = main.current_screen.find_child("MenuScroll", true, false)
		_check(page.get_global_rect().encloses(solo.get_global_rect()) and page.get_global_rect().encloses(coop.get_global_rect()), "两个主入口在首屏")
		_check(solo.get_parent().get_child(0).text == "01" and coop.get_parent().get_child(0).text == "02", "两个主入口编号")
		_check(solo.get_parent().get_index() + 1 == coop.get_parent().get_index() and solo.get_global_rect().end.y <= coop.global_position.y, "上下相邻")
		_check(solo.get_theme_color("font_color") == coop.get_theme_color("font_color") and solo.get_theme_color("font_color") != _button("设置").get_theme_color("font_color"), "两个主按钮高亮")
		_check(solo.size.is_equal_approx(coop.size) and solo.size.y >= (64 if touch else 56), "一致的点击区域")
		_check(solo.find_next_valid_focus() == coop and (touch or root.gui_get_focus_owner() == solo), "焦点顺序")
		var width := page.size.x - (page.get_v_scroll_bar().size.x if page.get_v_scroll_bar().visible else 0.0)
		_check(page.get_child(0).size.x <= width + 1, "无横向裁切")
		_check(page.scroll_vertical == 0, "初次进入主菜单可见标题")
		if touch:
			_check(page.get_v_scroll_bar().get_minimum_size().x >= 14, "依主题为触屏滚动条预留足够宽度")
		print("Menu ", pct, "% solo=", solo.get_global_rect(), " coop=", coop.get_global_rect(),
			" page=", page.size, " content=", page.get_child(0).size, " available=", width,
			" scroll=", page.scroll_vertical)
		await _click(solo)
		_check(main.current_name == "levels", "开始挑战进入选关")
		var chapter := main.current_screen.find_child("Mission_02", true, false) as Control
		var entry: Button = chapter.find_children("*", "Button", true, false).filter(func(b): return b.text == "进入")[0]
		var list := chapter.get_parent().get_parent() as ScrollContainer
		_check(list.scroll_vertical == 0 and list.get_global_rect().encloses(entry.get_global_rect()), "第一章入口首屏可点击")
		if pct == 150:
			var transform := root.get_final_transform()
			print("Level 150% clip=", transform * list.get_global_rect(), " entry=", transform * entry.get_global_rect(), " scroll=", list.scroll_vertical)
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--evidence-dir=") and DisplayServer.get_name() != "headless":
					var dir := arg.trim_prefix("--evidence-dir=")
					DirAccess.make_dir_recursive_absolute(dir)
					await RenderingServer.frame_post_draw
					_check(root.get_texture().get_image().save_png(dir.path_join("levels150.png")) == OK, "选关首屏截图")
		await _click(entry)
		_check(main.current_name == "team" and main.current_screen.level == 1, "首屏进入第一章编队")
		main.show_screen("menu")
		await _frames()
		await _click(_button("局域网合作"))
		_check(main.current_name == "coop", "局域网合作进入连接页")
		if main.current_name == "coop":
			var screen: Control = main.current_screen
			screen.host_port.text = str(30000 + OS.get_process_id() % 25000)
			var host := _button("创建房间")
			var parent := host.get_parent()
			while parent != null and not parent is ScrollContainer:
				parent = parent.get_parent()
			if parent != null:
				parent.ensure_control_visible(host)
			await _frames()
			await _click(host)
			_check(screen.lan.is_host and screen.lan.session != null, "创建 LAN 房间")
			screen.lan.close()
		main.show_screen("menu")
		await _frames()
		var cognition := _button("认知模块")
		coop = _button("局域网合作")
		_check(cognition != null and cognition.get_parent().get_child(0).text == "03"
			and cognition.get_parent().get_index() == coop.get_parent().get_index() + 1
			and cognition.get_theme_color("font_color") != _button("设置").get_theme_color("font_color"), "认知模块紧邻合作入口并使用强调色")
		_check(coop.find_next_valid_focus() == cognition and
			coop.get_node(coop.focus_neighbor_bottom) == cognition and
			cognition.get_node(cognition.focus_neighbor_top) == coop, "认知模块接入顺序和方向导航")
		page = main.current_screen.find_child("MenuScroll", true, false)
		page.ensure_control_visible(cognition)
		await _frames()
		await _click(cognition)
		_check(main.current_name == "cognition", "菜单入口进入认知模块")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	main.queue_free()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await create_timer(0.3).timeout
	await _frames()
	print("MenuEntry: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
