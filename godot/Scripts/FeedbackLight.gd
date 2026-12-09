extends Control
## Shared feedback colours and short, local light pulses.
const FOCUS := Color("a7f2e5")
const REWARD := Color("ffd782")
const RARE := Color("ffc480")
const SUPER_RARE := Color("ffe997")
const MATERIAL := Color("9cebd8")
const IMPACT := Color("fff0cf")
const REVEAL_TIME := 0.26
const HIT_TIME := 0.16
const FLARE_PATH := "res://Assets/Presentation/Cognition/recruit_flare.png"

var ink := REWARD
var strength := 0.0

static func pulse(target: Control, color: Color = REWARD) -> void:
	var light := new()
	light.ink = color
	light.strength = 0.68
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target.add_child(light)
	var fade := light.create_tween()
	fade.tween_method(light._set_strength, light.strength, 0.0, REVEAL_TIME)
	fade.tween_callback(light.queue_free)

func _set_strength(value: float) -> void:
	strength = value
	queue_redraw()

func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size).grow(-1)
	draw_rect(box, Color(ink, strength), false, 2.0)
	draw_rect(box.grow(-3), Color(ink, strength * 0.28), false, 4.0)
