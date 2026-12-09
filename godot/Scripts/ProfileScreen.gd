extends Control
## Offline profile management, only reachable from the main menu.
var form: LineEdit
var status: Label
var listing: VBoxContainer
var rename_button: Button
var identity: Label
var balance: Label
var squads_button: Button

func setup(_main: Control, _args: Dictionary) -> void:
	add_child(App.page_chrome(0.92, 0.022, 22.0))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := App.vgrad_panel(Color("2a333d"), Color("111620"), App.LINE2, 12, 24, App.GOLD_DIM)
	panel.custom_minimum_size.x = minf(780, get_viewport_rect().size.x * 0.85)
	center.add_child(panel)
	panel.emboss = 0.0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	col.add_child(App.title("玩家账号", 32, App.TEXT))
	col.add_child(App.make_label("本机离线档案 · 无需登录 · 合成玉余额各自独立", 16, App.DIM))
	var current := App.vgrad_panel(Color("244044"), Color("142c34"), App.GOLD_DIM, 12, 14)
	current.emboss = 0.0
	col.add_child(current)
	var summary := HBoxContainer.new()
	current.add_child(summary)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_child(who)
	identity = App.title("", 21)
	identity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(identity)
	balance = App.make_label("", 16, App.GOLD)
	who.add_child(balance)
	squads_button = App.button("预设编队", 17, true)
	squads_button.pressed.connect(func(): App.goto("squads"))
	summary.add_child(squads_button)
	col.add_child(App.make_label("切换本机档案", 16, App.DIM))
	var scroll := App.scroll()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(260, get_viewport_rect().size.y * 0.27)
	col.add_child(scroll)
	listing = VBoxContainer.new()
	listing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(listing)
	form = LineEdit.new()
	form.name = "ProfileNickname"
	form.max_length = Profiles.Store.NICK_LIMIT
	form.placeholder_text = "输入新档案或改名用的昵称（1–20 字）"
	App.set_ui_font_size(form, 16)
	form.custom_minimum_size.y = 48
	col.add_child(form)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	col.add_child(buttons)
	var create := App.button("创建并启用", 16, true)
	create.name = "CreateProfile"
	create.pressed.connect(func(): _done(Profiles.store.create(form.text)))
	buttons.add_child(create)
	rename_button = App.button("当前档案改名", 16)
	rename_button.name = "RenameProfile"
	rename_button.pressed.connect(func(): _done(Profiles.store.rename_profile(Profiles.store.active_id(), form.text)))
	buttons.add_child(rename_button)
	var back := App.button("返回主菜单", 16)
	back.pressed.connect(func(): App.goto("menu"))
	buttons.add_child(back)
	status = App.make_label("", 14, App.TEXT)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 42
	col.add_child(status)
	_refresh()
	status.text = Profiles.store.warning

func _done(result: Dictionary) -> void:
	status.text = "档案已保存。" if result.ok else String(result.error)
	if result.ok:
		form.clear()
		_refresh.call_deferred()

func _refresh() -> void:
	for old in listing.get_children():
		listing.remove_child(old)
		old.queue_free()
	var active := Profiles.store.active_id()
	rename_button.disabled = active.is_empty()
	squads_button.disabled = active.is_empty()
	var p := Profiles.store.profile(active)
	identity.text = "尚未启用档案" if active.is_empty() else "✓ 当前 · " + String(p.nick)
	balance.text = "创建档案后可保存编队" if active.is_empty() else "合成玉 %d　·　%d 支预设" % [p.orundum, p.squads.size()]
	if active.is_empty():
		listing.add_child(App.make_label("尚无档案；也可以开始游戏时自动启用默认档案。", 16, App.DIM))
	for id in Profiles.store.ids():
		if id == active:
			continue
		var other := Profiles.store.profile(id)
		var item := App.button("切换 · %s　·　合成玉 %d" % [other.nick, other.orundum], 17)
		item.custom_minimum_size.y = 50
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.pressed.connect(func(): _done(Profiles.store.select_profile(id)))
		listing.add_child(item)
