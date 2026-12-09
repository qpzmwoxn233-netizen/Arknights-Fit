extends "res://HandQA/LanViewport.gd"
## Player 31's rendered viewport wheel probe. Input is in stretched canvas coordinates.

var last_input := {}

func sample_presentation() -> void:
	pass

func geometry(b) -> Dictionary:
	return {"map_px": pixel_rect(b.map_view)}

func pane(which: String) -> ScrollContainer:
	var right: ScrollContainer = main.pause_screen.detail_box.get_parent()
	if which == "list":
		for sc in main.pause_screen.find_children("*", "ScrollContainer", true, false):
			if sc != right and sc.is_visible_in_tree():
				return sc
	return right

func scroll_reading(sc: ScrollContainer) -> Array:
	var bar := sc.get_v_scroll_bar()
	return [bar.value, bar.page, bar.max_value]

func texts(container: Control) -> Array:
	var result := []
	for n in container.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and n.is_visible_in_tree():
			result.append(n.text)
	return result

func board(b) -> Dictionary:
	var pending: Dictionary = b.game.pending if b.game.pending != null else {}
	var selected: Dictionary = b.selected if b.selected != null else {}
	var unit: Dictionary = selected.get("ref", {})
	var map = b.map_view
	return {"zoom":map.zoom_factor, "center":[map.center.x, map.center.y],
		"focus":[map._focused_cell.x, map._focused_cell.y], "selected":[selected.get("type",""),unit.get("key",unit.get("uid",""))],
		"action":pending.get("type",""), "actor":pending.get("char",{}).get("key",""),
		"targets":pending.get("targets",[]).duplicate(true) if pending.get("type") == "moveTarget" else []}

func execute(cmd: Array) -> void:
	var b = main._current_battle()
	last_input = {}
	match cmd[0]:
		"size": root.size = Vector2i(int(cmd[1]), int(cmd[2]))
		"solo": main.show_screen("battle", {"level":2, "demo":true})
		"pause_button": await click(locate(main.pause_screen, cmd[1], "Button"))
		"archive":
			var pause = main.pause_screen
			for n: RichTextLabel in pause.find_children("*", "RichTextLabel", true, false):
				if n.is_visible_in_tree() and cmd[1] in n.get_parsed_text() and not pause.detail_box.is_ancestor_of(n):
					await click(n)
					return
			action_error = "未命中图鉴名单"
		"wheel", "swipe":
			var surface: Control = b.map_view if cmd[1] == "map" else pane(cmd[1]) as Control
			var pos := center(surface)
			var pane_center := pos
			if not b.map_view._map_contains(pos):
				var map_rect: Rect2 = b.map_view.get_global_rect()
				var common := surface.get_global_rect().intersection(map_rect)
				if common.has_area():
					pos = common.get_center()
			last_input = {"canvas":[pos.x,pos.y], "pane_center":[pane_center.x,pane_center.y], "over_map":b.map_view._map_contains(pos)}
			motion(pos)
			if cmd[0] == "swipe":
				await swipe(pos)
				return
			last_input["samples"] = []
			for i in int(cmd[3]):
				for down in [true,false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if cmd[2] == "down" else MOUSE_BUTTON_WHEEL_UP
					ev.position = pos
					ev.global_position = pos
					ev.pressed = down
					root.push_input(ev, true)
					await process_frame
				last_input.samples.append(board(b))
		_: await super.execute(cmd)

# TouchUiTest's Android event ordering, including the primary finger's emulated mouse.
func touch(pos: Vector2, pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.position = pos
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	mouse.pressed = pressed
	root.push_input(mouse, true)
	var finger := InputEventScreenTouch.new()
	finger.position = pos
	finger.pressed = pressed
	root.push_input(finger, true)

func swipe(start: Vector2) -> void:
	var emulate := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	touch(start, true)
	var pos := start
	for i in 8:
		await process_frame
		var delta := Vector2(0, -16)
		pos += delta
		var mouse := InputEventMouseMotion.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
		mouse.relative = delta
		mouse.position = pos
		root.push_input(mouse, true)
		var drag := InputEventScreenDrag.new()
		drag.position = pos
		drag.relative = delta
		root.push_input(drag, true)
	touch(pos, false)
	Input.emulate_touch_from_mouse = emulate

func observe() -> Dictionary:
	var screen = main.current_screen
	var d := {"screen":main.current_name, "viewport":[root.size.x,root.size.y], "pid":OS.get_process_id(),
		"version":ProjectSettings.get_setting("application/config/version"), "renderer":RenderingServer.get_video_adapter_name(),
		"paused":paused, "time_scale":Engine.time_scale, "input":last_input}
	if main.current_name == "coop":
		var v: Dictionary = screen._last_view
		for k in ["stage","setup","round","core_hp","slot","turn_id","current_slot","remaining_ms","can_stop_auto"]:
			if v.has(k): d[k] = v[k]
		d.merge({"seat":screen.lan.slot, "seats":v.get("seats",{}).size(), "requests":screen.lan._request,
			"transport":screen.lan.peer.get_class() if screen.lan.peer else "",
			"start_enabled":is_instance_valid(screen._lobby_start_button) and screen._lobby_start_button.is_visible_in_tree() and not screen._lobby_start_button.disabled})
	var b = main._current_battle()
	if not is_instance_valid(b): return d
	d.merge({"board":board(b), "zoom_label":b.map_zoom_label.text, "phase":b.game.phase,
		"hand":[], "buttons":[], "modal":b.game.modal.get("type","") if b.game.modal != null else "",
		"menu":main.pause_screen.view if is_instance_valid(main.pause_screen) else ""})
	for spec in b.hand_box._specs:
		d.hand.append([b.game.card_text(spec.card), spec.card.id, spec.mode])
	for btn in [b.end_btn] + b.action_bar.get_children():
		if btn is Button and btn.is_visible_in_tree() and not btn.disabled: d.buttons.append(btn.text)
	if b.modal_layer.is_visible_in_tree() and b.game.phase == "over":
		d["receipt"] = texts(b.modal_layer)
	if d.menu == "menu": d["menu_text"] = texts(main.pause_screen)
	if d.menu == "codex":
		var body = main.pause_screen.detail_box.find_child("CodexBody",true,false)
		if is_instance_valid(body):
			var last = body.get_child(-1)
			d["reader"] = {"key":body.get_meta("codex_key"), "right":scroll_reading(pane("right")),
				"list":scroll_reading(pane("list")), "last":last.get_parsed_text(),
				"last_px":pixel_rect(last), "clip_px":pixel_rect(pane("right"))}
	return d
