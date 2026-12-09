extends "res://HandQA/HandPeer.gd"
## Separate press and release so another ENet seat can act between the two.

var drop_point: Vector2

func observe() -> Dictionary:
	var result := super.observe()
	if main.current_name == "coop" and is_instance_valid(main.current_screen.battle):
		var fan = main.current_screen.battle.hand_box
		result["held_id"] = fan._specs[fan._grabbed].card.id if fan._grabbed >= 0 else -1
	return result

func execute(cmd: Array) -> void:
	match cmd[0]:
		"hold_card":
			var fan = main.current_screen.battle.hand_box
			var index: int = ids(main.current_screen.battle.game.hand).find(int(cmd[1]))
			if index < 0:
				action_error = "找不到这张手牌"
				return
			var start: Vector2 = fan.get_global_transform_with_canvas() * (fan._slots[index] * Vector2(24, 72))
			drop_point = Vector2(start.x, fan.global_position.y - 44)
			motion(start)
			point(start, true)
			await process_frame
			var drag := InputEventMouseMotion.new()
			drag.position = drop_point
			drag.global_position = drop_point
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(drag, true)
		"release_card":
			point(drop_point, false)
		_:
			await super.execute(cmd)
