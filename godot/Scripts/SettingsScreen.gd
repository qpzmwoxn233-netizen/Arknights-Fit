extends Control

func setup(_main: Control, _args: Dictionary) -> void:
	add_child(App.page_chrome(0.85, 0.026, 22.0))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := App.vgrad_panel(Color("293138"), Color("11171e"), App.LINE2, 27, 26, App.GOLD_DEEP)
	center.add_child(panel)
	var form := preload("res://Scripts/SettingsForm.gd").new()
	panel.add_child(form)
	form.build()
	form.back_requested.connect(func(): App.goto("menu"))

func _unhandled_key_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		App.goto("menu")
