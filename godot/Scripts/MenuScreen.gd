extends Control
## 主菜单与切尔诺伯格作战简报。

var main: Control

func setup(m: Control, _args: Dictionary) -> void:
	main = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(App.page_chrome(0.92, 0.022, 22.0))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 74)
	margin.add_theme_constant_override("margin_right", 74)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 42)
	add_child(margin)

	var page := App.scroll()
	page.name = "MenuScroll"
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.follow_focus = App.touch_ui()
	margin.add_child(page)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	page.add_child(col)

	var hero := HBoxContainer.new()
	hero.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_child(hero)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(heading)
	heading.add_child(App.title("无际纷争 · 拟合", 28, App.TEXT))
	heading.add_child(App.make_label("卡牌驱动战棋 · 明日方舟同人", 14, App.DIM))
	var version := App.latin("V" + str(ProjectSettings.get_setting("application/config/version")), 12, App.GOLD)
	version.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero.add_child(version)
	col.add_child(_gap(16))
	col.add_child(App.hline(App.LINE2))
	col.add_child(_gap(24))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 44)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(448, 0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.add_theme_constant_override("separation", 0)
	body.add_child(left)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 8)
	left.add_child(menu)
	var first := _add_btn(menu, "01", "开始挑战", true, func(): App.goto("levels"))
	var coop := _add_btn(menu, "02", "局域网合作", true, func(): App.goto("coop"))
	var cognition := _add_btn(menu, "03", "认知模块", true, func(): App.goto("cognition"))
	var accent := preload("res://Scripts/FeedbackLight.gd")
	var skin: Control = cognition.get_child(0)
	skin.set("fill", Color("292036"))
	skin.set("line", Color("ac89c9"))
	skin.set("hot", Color("dfc5fb"))
	skin.set("press_fill", Color("392a47"))
	cognition.add_theme_color_override("font_color", Color("f2dcff"))
	cognition.add_theme_color_override("font_hover_color", Color("fff1ff"))
	cognition.add_theme_color_override("font_focus_color", Color("f2dcff"))
	cognition.add_theme_color_override("font_pressed_color", accent.REWARD)
	var codex := _add_btn(menu, "04", "干员图鉴", false, func(): App.goto("codex"))
	var tutorial := _add_btn(menu, "05", "规则教程", false, func(): App.goto("tutorial"))
	var settings := _add_btn(menu, "06", "设置", false, func(): App.goto("settings"))
	var accounts := _add_btn(menu, "07", "玩家账号", false, func(): App.goto("profiles"))
	var exit := _add_btn(menu, "08", "退出", false, func(): get_tree().quit())
	var navigation: Array[Button] = [first, coop, cognition, codex, tutorial, settings, accounts, exit]
	for i in navigation.size() - 1:
		var here := navigation[i]
		var next := navigation[i + 1]
		here.focus_neighbor_bottom = here.get_path_to(next)
		here.focus_next = here.focus_neighbor_bottom
		next.focus_neighbor_top = next.get_path_to(here)
		next.focus_previous = next.focus_neighbor_top
	if not App.touch_ui():
		_focus_entry.call_deferred(first, page)

	left.add_child(_gap(18))
	var lsp := Control.new()
	lsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(lsp)
	left.add_child(App.hline(App.LINE))
	left.add_child(_gap(12))
	var profile := Profiles.store.profile(Profiles.store.active_id())
	var account_hint := "首次开始挑战时将启用默认档案" if profile.is_empty() else "%s · 合成玉 %d" % [profile.nick, profile.orundum]
	if not Profiles.store.warning.is_empty():
		account_hint = "本机档案有提示 · 请打开玩家账号"
	var note := App.make_label(account_hint, 13, App.DIM2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.tooltip_text = account_hint
	left.add_child(note)

	var panel := App.vgrad_panel(Color("262e34"), Color("111820"), App.LINE2, 20, 24, App.GOLD_DIM)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var briefing := VBoxContainer.new()
	briefing.add_theme_constant_override("separation", 12)
	panel.add_child(briefing)
	briefing.add_child(App.head("作战简报", 20, App.GOLD))
	var art := TextureRect.new()
	art.texture = preload("res://Assets/Backgrounds/chernobog.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size.y = 156
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing.add_child(art)
	briefing.add_child(App.make_label("切尔诺伯格", 17, App.TEXT))
	var rule := App.make_label("打出与弃牌堆顶同点数或同花色的牌，调度干员。", 14, App.TEXT)
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.add_child(rule)
	briefing.add_child(App.hline(App.LINE))
	var requirements := HBoxContainer.new()
	briefing.add_child(requirements)
	_req(requirements, "出战编队", "8")
	_req(requirements, "前线上限", "4")
	_req(requirements, "手牌上限", "8")

func _focus_entry(first: Button, page: ScrollContainer) -> void:
	first.grab_focus()
	page.follow_focus = true

## 需求数值一格：小标签 + 大数字
func _req(parent: Node, k: String, v: String) -> void:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(cell)
	cell.add_child(App.make_label(k, 12, App.DIM2))
	cell.add_child(App.title(v, 30, App.GOLD))

func _gap(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _add_btn(parent: Node, no: String, text: String, primary: bool, cb: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var idx := App.latin(no, 12, App.GOLD if primary else App.DIM2)
	idx.custom_minimum_size = Vector2(52, 0)
	idx.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(idx)
	var b := App.button(text, 24 if primary else 19, primary)
	b.custom_minimum_size = Vector2(0, 56 if primary else 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	row.add_child(b)
	return b
