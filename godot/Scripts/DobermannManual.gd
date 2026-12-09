extends "res://Scripts/TutorialScreen.gd"

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), App.BG)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_H, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		main.close_pause()
