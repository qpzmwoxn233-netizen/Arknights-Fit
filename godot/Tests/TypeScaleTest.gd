extends SceneTree
## Run once normally and once with --touch-ui. --type-shots writes viewport PNGs.
const PROPORTIONS := [100, 125, 150]
const SLayout := preload("res://Tests/SAbilityLayoutProbe.gd")
const NICK := "甲乙丙丁戊己庚辛壬癸甲乙丙丁戊己庚辛壬癸"
const EVIDENCE := "res://docs/evidence/maptype/type"
var main: Control
var settings: Node
var viewport: SubViewport
var touch := false
var checks := 0
var failed := 0
var percent := 100

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("[FAIL TYPE %d] %s" % [percent, message])

func frames(count := 6) -> void:
	for i in count:
		await process_frame

func shot(screen: String) -> void:
	if "--type-shots" in OS.get_cmdline_user_args():
		RenderingServer.force_draw(false)
		var path := "%s/%s-%d-%s.png" % [EVIDENCE, "phone" if touch else "desktop", percent, screen]
		check(viewport.get_texture().get_image().save_png(path) == OK, path)

func _run() -> void:
	settings = root.get_node("Settings")
	touch = root.get_node("App").touch_ui()
	var prior: String = settings.config_path
	settings.config_path = "user://type-scale-%d.cfg" % OS.get_process_id()
	var profiles := root.get_node("Profiles")
	var user_store = profiles.store
	var fixture := "user://type-profile-%d.json" % OS.get_process_id()
	profiles.store = preload("res://Scripts/ProfileStore.gd").new(fixture)
	profiles.store.create(NICK)
	var config := ConfigFile.new()
	for old: int in [85, 125, 190]:
		config.set_value("settings", "font_scale", old)
		config.save(settings.config_path)
		settings.reload()
		check(settings.value("font_scale") == clampi(old, 100, 150), "旧存档 %d%%" % old)
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	viewport.size = Vector2i(1280, 576) if touch else Vector2i(1600, 920)
	# Match the project's canvas_items / expand policy on the wide phone viewport.
	if touch:
		viewport.size_2d_override = Vector2i(2044, 920)
		viewport.size_2d_override_stretch = true
	root.add_child(viewport)
	main = load("res://Scenes/Main.tscn").instantiate()
	viewport.add_child(main)
	for p: int in PROPORTIONS:
		percent = p
		settings.set_value("font_scale", percent)
		await _settings_screen()
		await _lobby()
		await _battle()
		if percent == 150:
			for page in ["menu", "levels", "tutorial", "codex", "profiles", "team", "squads"]:
				main.show_screen(page)
				await frames()
				_page_bounds(page)
				shot(page)
	viewport.queue_free()
	root.get_node("Music").player.stop()
	await frames()
	profiles.store = user_store
	for ext in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(fixture + ext):
			DirAccess.remove_absolute(fixture + ext)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	settings.config_path = prior
	settings.reload()
	print("Type scale: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _page_bounds(page: String) -> void:
	var bounds := viewport.get_visible_rect().grow(1)
	for node in main.current_screen.find_children("*", "Control", true, false):
		if not (node is Label or node is Button or node is LineEdit) or not node.is_visible_in_tree():
			continue
		var ancestor: Node = node.get_parent()
		var scrollable := false
		while ancestor != main.current_screen:
			if ancestor is ScrollContainer:
				if ancestor.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
					check(node.get_global_rect().end.x <= ancestor.get_global_rect().end.x + 1, "%s · %s 横向越过滚动区" % [page, node.text])
				scrollable = true
				break
			ancestor = ancestor.get_parent()
		if not scrollable and not bounds.encloses(node.get_global_rect()):
			check(false, "%s · %s outside %s at %s" % [page, node.text, bounds, node.get_global_rect()])

func _settings_screen() -> void:
	main.show_screen("settings")
	await frames()
	var p: Control = main.current_screen
	var labels := p.find_children("*", "Label", true, false)
	for item in [["设置", 24], ["界面字号", 19], ["%d%%" % percent, 16]]:
		var label: Label = labels.filter(func(l): return l.text == item[0])[0]
		var px := roundi(item[1] * percent / 100.0)
		check(label.get_theme_font_size("font_size") == px, label.text)
		check(label.size.y >= label.get_line_height(), "文字高度 " + label.text)
		print("size %d%% %s px=%d rect=%s line=%d" % [percent, label.text, px, label.get_global_rect(), label.get_line_height()])
	_page_bounds("settings")
	shot("settings")

func _lobby() -> void:
	main.show_screen("coop", {"official_run": false})
	await frames()
	var page: Control = main.current_screen
	page.player.text = NICK
	var px := roundi(24 * percent / 100.0)
	check(page.player.get_theme_font_size("font_size") == px, "输入框及占位字")
	check(page.slot_pick.get_line_edit().get_theme_font_size("font_size") == px, "SpinBox")
	check(page.binding.get_theme_font_size("font_size") == px, "选项")
	check(page.binding.get_popup().get_theme_font_size("font_size") == px, "弹出选项菜单")
	check(page.player.get_theme_font_size("font_size", "TooltipLabel") == roundi(19 * percent / 100.0), "悬浮提示")
	page.host_port.text = "0"
	page._host()
	check(page.status.text.contains("65535"), "端口错误反馈")
	if percent == 150:
		await frames()
		shot("inputs")
	var err: String = page.lan.host("127.0.0.1", 32000 + OS.get_process_id() % 20000, "字号验收", NICK, 3, 2)
	check(err == "", err)
	await frames()
	var seats := page.find_children("*", "Label", true, false).filter(func(l): return l.text.contains(NICK) and l.text.contains("AI"))
	check(seats.size() > 0, "三席含完整二十字昵称")
	if not seats.is_empty():
		var label: Label = seats[0]
		check(label.size.y >= label.get_minimum_size().y, "席位换行高度")
		print("lobby %d%% rect=%s lines=%d" % [percent, label.get_global_rect(), label.get_line_count()])
	_page_bounds("lobby")
	shot("lobby")
	if percent == 150:
		page.difficulty_pick.show_popup()
		await frames()
		check(page.difficulty_pick.get_popup().visible, "展开原生选项菜单")
		shot("popup")
		page.difficulty_pick.get_popup().hide()
	page.lan.close()

func _battle() -> void:
	main.show_screen("battle", {"level": 2, "demo": true, "official_run": false, "map_seed": 41})
	var b: Control = main.current_screen
	var g: Game = b.game
	var ally: Dictionary = g.char_by_key.melan
	var room: Dictionary = g.room_of(ally.pos)
	if room.tasks.size() < 2:
		for source in g.rooms:
			if source.tasks.size() > 0 and source != room:
				room.tasks.append(source.tasks[0].duplicate(true))
				if room.tasks.size() >= 2:
					break
	g.hand.clear()
	for i in 8:
		g.hand.append({"id": -80-i, "rank": i%6+1, "suit": ["S","H","C","D"][i%4]})
	g.emit_changed()
	b.banner_layer.hide()
	await frames()
	b.map_view.center_on(Vector2i(ally.pos.x, ally.pos.y))
	await frames()
	var bounds := viewport.get_visible_rect().grow(1)
	for control: Control in [b.top_right.get_node("PauseBattle"), b.end_btn, b.log_panel, b.piles_box]:
		check(bounds.encloses(control.get_global_rect()), "%s rect=%s outside %s" % [control.name, control.get_global_rect(), bounds])
	check(b.hand_box._cards.size() == 8 and room.tasks.size() >= 2, "八张扇形手牌及多任务")
	var app := root.get_node("App")
	var face: Control = b.hand_box._cards[0]
	for suit_label: String in face.TRACK.values():
		check(app.LATIN_FONT.get_string_size(suit_label, HORIZONTAL_ALIGNMENT_LEFT, -1, app.font_px(app.FONT_MARK)).x <= face.size.x - 8, "牌面铭牌 " + suit_label)
	for state: String in ["可出", "弃牌", "过牌"]:
		check(face.get_theme_default_font().get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, app.font_px(app.FONT_MAIN)).x <= 73, "牌面状态 " + state)
	shot("battle")
	b._open_unit_details("char", ally)
	await frames()
	var rich: RichTextLabel = b.inspector.find_children("*", "RichTextLabel", true, false)[0]
	for slot in ["normal_font_size", "bold_font_size", "mono_font_size", "italics_font_size", "bold_italics_font_size"]:
		check(rich.get_theme_font_size(slot) == rich.get_theme_font_size("normal_font_size"), slot)
	shot("details")
	b._close_unit_details()
	if percent == 150:
		var foe: Dictionary = g.spawn_enemy("longmen_patrol", ally.pos)
		foe.arc = {"bonus": 2}
		g.emit_changed()
		await frames()
		var target: Control = b.unit_nodes["e:" + str(foe.uid)]
		var cam: Control = b.map_view
		cam.center += (target.get_global_rect().get_center() - cam.get_global_rect().get_center()) / cam.zoom_factor
		cam._update_transform()
		b.performance.set_process(false)
		g.damage_enemy(foe, 1, {"source": ally})
		b.performance._process(0.10)
		await frames()
		check(b.performance.canvas.visible and not b.performance.canvas.effects.is_empty(), "伤害反馈已绘制")
		shot("damage")
	b.performance.set_process(false)
	var cut: Control = b.performance.s_cut_in
	var title := "“浮世”神灵降生之时"
	var credit := {"seat": 2, "instance": "makiri", "owner": "makiri", "nickname": NICK, "ai": true, "takeover": true}
	cut.begin({"skin":"makiri", "unit":"松桐", "name":title, "board":g.presentation_board, "credit":credit}, true, false)
	b.performance._process(cut.INTRO)
	await frames()
	check(cut.is_visible_in_tree() and cut.self_modulate.a > 0.99 and cut.size.y > 0, "S 级长标题可见帧")
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
		var layout := SLayout.inspect(cut, title, "松桐", "2号席 · " + NICK + "（AI接管）", percent)
		check(layout.errors.is_empty(), "S 长标题及20字接管署名 " + str(layout.errors))
		print("S type ", JSON.stringify(layout))
	shot("s-ability")
	cut.clear()
	if percent == 150:
		g.open_recruit_all()
		await frames()
		shot("reward")
		g.modal = null
		g.lose_hp(ally, g.core_hp)
		await frames()
		var back: Button = b.modal_layer.find_children("*", "Button", true, false).filter(func(btn): return btn.text == "返回主菜单")[0]
		var pane: ScrollContainer = b.modal_layer.find_children("*", "ScrollContainer", true, false)[0]
		pane.ensure_control_visible(back)
		await frames()
		check(bounds.encloses(back.get_global_rect()) and pane.get_global_rect().grow(1).encloses(back.get_global_rect()), "结算底部可达")
		shot("settlement")
