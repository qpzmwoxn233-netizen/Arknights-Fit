extends VBoxContainer
## 主菜单与暂停界面共用同一个设置页。

signal back_requested

var controls: Dictionary = {}
var _readouts: Dictionary = {}

func build() -> void:
	custom_minimum_size.x = 820
	add_theme_constant_override("separation", 13)
	add_child(App.index_label("SYS", "PREFERENCES", 11))
	add_child(App.title("设置", 34, App.TEXT))
	add_child(App.gradient_rule([App.GOLD_DIM, App.LINE], 1))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	add_child(App.fit_scroll(columns, 260))
	var left := _column(columns)
	_section(left, "01 / 音频")
	_slider(left, "总音量", "master")
	_slider(left, "背景音乐", "music")
	_slider(left, "战斗及点击音效", "effects")
	_slider(left, "角色语音", "voice")
	_toggle(left, "全部静音", "mute")
	_section(left, "02 / 语言")
	var language := App.button("简体中文", 15)
	language.disabled = true
	language.tooltip_text = "当前仅支持简体中文"
	_row(left, "界面语言").add_child(language)
	_section(left, "合作弹幕")
	_toggle(left, "显示弹幕", "danmaku_enabled")
	_slider(left, "不透明度", "danmaku_opacity", 20, 100)
	_slider(left, "流动速度", "danmaku_speed", 50, 200)
	_slider(left, "弹幕字号", "danmaku_font", 75, 150)

	var right := _column(columns)
	_section(right, "03 / 显示")
	_slider(right, "界面字号", "font_scale", Settings.FONT_MIN, Settings.FONT_MAX)
	if App.touch_ui():
		right.add_child(App.make_label("手机端固定横屏全屏。", 13, App.DIM))
		var row := _row(right, "触控界面", "大按钮：更大点击区域；紧凑：为战场留出更多空间。")
		var layout := App.button("", 15)
		layout.name = "TouchLayout"
		layout.custom_minimum_size.x = 112
		row.add_child(layout)
		controls["touch_layout"] = layout
		_sync("touch_layout")
		layout.pressed.connect(func():
			Settings.set_value("touch_layout", "compact" if Settings.value("touch_layout") == "large" else "large"))
	else:
		_toggle(right, "全屏", "fullscreen", "关闭后使用窗口模式")
		_toggle(right, "垂直同步", "vsync")

	_section(right, "04 / 战斗表现")
	_toggle(right, "快速模式", "fast_mode", "缩短敌方行动等待和能力提示，不改变规则")
	_toggle(right, "画面震动", "shake", "只影响演出，不影响结算与敌方行动")
	_slider(right, "震动强度", "shake_strength", 0, 100)
	var preview := App.button("预览震动", 15)
	preview.pressed.connect(func():
		if not Settings.value("shake") or Settings.value("shake_strength") == 0:
			return
		var strength := 4.0 * float(Settings.value("shake_strength")) / 100.0
		var tween := create_tween()
		tween.tween_method(func(t: float):
			preview.pivot_offset = preview.size * 0.5
			preview.rotation = sin(t * TAU * 3.0) * (1.0 - t) * strength / 100.0, 0.0, 1.0, 0.16)
		tween.tween_callback(func(): preview.rotation = 0.0))
	right.add_child(preview)

	add_child(App.deco_rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	add_child(foot)
	var note := App.make_label("更改即时生效并自动保存。", 14, App.DIM)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(note)
	var reset := App.button("恢复默认", 15)
	reset.custom_minimum_size = Vector2(116, 40)
	reset.pressed.connect(Settings.reset)
	foot.add_child(reset)
	var back := App.button("返回", 16, true)
	back.custom_minimum_size = Vector2(102, 40)
	back.pressed.connect(func(): back_requested.emit())
	foot.add_child(back)
	Settings.changed.connect(_sync)

func _column(parent: HBoxContainer) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	parent.add_child(col)
	return col

func _section(parent: VBoxContainer, title: String) -> void:
	var header := App.make_label(title, 15, App.GOLD)
	header.custom_minimum_size.y = 26
	parent.add_child(header)

func _row(parent: VBoxContainer, title: String, description := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	row.add_theme_constant_override("separation", 10)
	row.tooltip_text = description
	parent.add_child(row)
	var label := App.make_label(title, 15, App.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row

func _slider(parent: VBoxContainer, title: String, key: String, low := 0, high := 100) -> void:
	var row := _row(parent, title)
	var slider := HSlider.new()
	if App.touch_ui():
		slider.custom_minimum_size.y = 48
	slider.name = key
	slider.custom_minimum_size.x = 126
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = 5
	slider.tooltip_text = title
	slider.add_theme_stylebox_override("slider", _track(Color("303841")))
	slider.add_theme_stylebox_override("grabber_area", _track(App.GOLD_DIM))
	slider.add_theme_stylebox_override("grabber_area_highlight", _track(App.CYAN))
	row.add_child(slider)
	var pct := App.make_label("", 12, App.GOLD)
	pct.custom_minimum_size.x = 46
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pct)
	controls[key] = slider
	_readouts[key] = pct
	_sync(key)
	slider.value_changed.connect(func(v: float): Settings.set_value(key, v))

func _track(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	style.set_corner_radius_all(1)
	return style

func _toggle(parent: VBoxContainer, title: String, key: String, description := "") -> void:
	var row := _row(parent, title, description)
	var button := App.button("", 15)
	button.name = key
	button.toggle_mode = true
	button.tooltip_text = description
	button.custom_minimum_size.x = 112
	row.add_child(button)
	controls[key] = button
	_sync(key)
	button.toggled.connect(func(on: bool): Settings.set_value(key, on))

func _sync(key: String) -> void:
	var widget: Control = controls.get(key)
	if widget is HSlider:
		widget.set_value_no_signal(Settings.value(key))
		_readouts[key].text = "%d%%" % Settings.value(key)
	elif key == "touch_layout" and widget is Button:
		widget.text = "大按钮" if Settings.value(key) == "large" else "紧凑"
	elif widget is Button:
		var on: bool = Settings.value(key)
		widget.set_pressed_no_signal(on)
		widget.text = "开启" if on else "关闭"
