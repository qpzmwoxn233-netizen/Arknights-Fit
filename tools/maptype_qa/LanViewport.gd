extends SceneTree
## External viewport driver. The coordinator exchanges commands and observations in a temporary directory.
var main: Control
var work: String
var evidence: String
var role: String
var action_error := ""
var fx_log: FileAccess
var previous_fx := {}
var locator_hit := {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	work = args[0]
	evidence = args[1]
	role = args[2]
	var profile = root.get_node("Profiles")
	profile.store = load("res://Scripts/ProfileStore.gd").new(work + "/profiles.json")
	var settings = root.get_node("Settings")
	settings.config_path = work + "/settings.cfg"
	settings.reload()
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	fx_log = FileAccess.open(evidence + "/" + role + "-presentation.jsonl", FileAccess.WRITE)
	process_frame.connect(sample_presentation)
	await process_frame
	var index := 0
	while true:
		var prefix := work + "/%04d" % index
		if not FileAccess.file_exists(prefix + ".cmd"):
			await create_timer(0.06, true, false, true).timeout
			continue
		var message := FileAccess.get_file_as_string(prefix + ".cmd")
		if message.is_empty():
			await create_timer(0.06, true, false, true).timeout
			continue
		var parser := JSON.new()
		if parser.parse(message) != OK or not parser.data is Array:
			await create_timer(0.06, true, false, true).timeout
			continue
		var cmd: Array = parser.data
		action_error = ""
		if cmd[0] == "quit":
			break
		await execute(cmd)
		# QA command acknowledgements also run while the solo pause menu freezes game time.
		await create_timer(0.23, true, false, true).timeout
		await RenderingServer.frame_post_draw
		if cmd[0] == "shot":
			var err := root.get_texture().get_image().save_jpg(evidence + "/" + role + "-" + cmd[1] + ".jpg", 0.93)
			if err != OK:
				action_error = error_string(err)
		var reply := observe()
		if cmd[0] == "locator":
			reply["locator_hit"] = locator_hit
		if cmd[0] == "shot" and main.current_name == "coop" and is_instance_valid(main.current_screen.battle):
			reply["geometry"] = geometry(main.current_screen.battle)
		reply["error"] = action_error
		var f := FileAccess.open(prefix + ".tmp", FileAccess.WRITE)
		f.store_string(JSON.stringify(reply))
		f.close()
		DirAccess.rename_absolute(prefix + ".tmp", prefix + ".json")
		index += 1
	main.queue_free()
	await create_timer(0.25, true, false, true).timeout
	quit()

func sample_presentation() -> void:
	if not is_instance_valid(main) or main.current_name != "coop":
		return
	var battle = main.current_screen.battle
	if not is_instance_valid(battle) or not is_instance_valid(battle.performance):
		return
	var cut = battle.performance.s_cut_in
	var tween: Tween = battle._ability_tween
	var running := is_instance_valid(tween) and tween.is_valid() and tween.is_running()
	var state := {"s_active":cut.is_active(), "unit":cut.cue.get("unit",""), "ability":cut.cue.get("name",""),
		"paused_for_cut_in":battle._ability_paused_for_cut_in, "banner":battle.banner_active,
		"banner_queue":battle.banner_queue.size(), "s_queue":battle.performance.activations.size(), "ability_tween_running":running}
	if state != previous_fx:
		previous_fx = state
		fx_log.store_line(JSON.stringify({"time_ms":Time.get_ticks_msec(), "state":state}))
		fx_log.flush()

func locate(parent: Node, text: String, kind: String) -> Control:
	for n in parent.find_children("*", kind, true, false):
		if n.is_visible_in_tree() and n.text == text:
			return n
	return null

func point(input_pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.position = input_pos
	ev.global_position = input_pos
	root.push_input(ev, true)

func motion(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	root.push_input(ev, true)

func click_at(p: Vector2) -> void:
	motion(p)
	await process_frame
	point(p, true)
	await process_frame
	point(p, false)

func center(n: Control) -> Vector2:
	return n.get_global_transform_with_canvas() * (n.size * 0.5)

func click(n: Control) -> void:
	if not is_instance_valid(n) or not n.is_visible_in_tree():
		action_error = "找不到可见控件"
		return
	var ancestor := n.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(n)
		ancestor = ancestor.get_parent()
	await process_frame
	if not is_instance_valid(n):
		action_error = "点击前控件已更新"
		return
	await click_at(center(n))

func task_tile(b, region: int) -> Control:
	for room in b.game.rooms:
		if room.region != region:
			continue
		for t in room.tasks:
			if t.name == "唤醒":
				return b.find_child("Room_%d_%d" % [room.y,room.x], true, false)
	return null

func task_text(b, region: int) -> Label:
	var tile := task_tile(b, region)
	return locate(tile, "唤醒", "Label") if tile != null else null

func click_locator(screen, who: String) -> void:
	var b = screen.battle
	locator_hit = {"requested":who}
	var actor: Dictionary = {}
	if who == "teammate":
		var key: String = screen._last_view.battle.get("teammate_actor", "")
		actor = b.game.char_by_key.get(key, {})
	else:
		for c in b.game.chars:
			if c.on_field and c.seat == screen.lan.slot and c.get("def_key") == who:
				actor = c
				break
	if actor.is_empty() or actor.get("pos") == null or not is_instance_valid(b.map_roster):
		action_error = "未找到定位栏或目标干员：" + who
		return
	var pos: String = b.game.pos_name(actor.pos)
	var wanted := "LocateTeammate" if who == "teammate" else ("Locate_" + str(actor.key)).validate_node_name()
	var unit_name: String = actor["def"]["name"]
	var namesakes: Array = b.game.chars.filter(func(c): return c.on_field and c["def"]["name"] == unit_name)
	var same_name_here: Array = namesakes.filter(func(c): return c.pos == actor.pos)
	var coordinate := RegEx.new()
	coordinate.compile("(?<![0-9])" + pos + "(?![0-9])")
	var named: Array[BaseButton] = []
	var identified: Array[BaseButton] = []
	var same_cell: Array[BaseButton] = []
	var candidates := []
	for btn: BaseButton in b.map_roster.find_children("*", "BaseButton", true, false):
		if not btn.is_visible_in_tree() or btn.disabled:
			continue
		var labels := PackedStringArray()
		for label in btn.find_children("*", "Label", true, false):
			if label.is_visible_in_tree():
				labels.append(label.text)
		var tip := btn.tooltip_text
		var info := tip + " " + " ".join(labels)
		var face_text: String = btn.text if btn is Button else ""
		var icon: Texture2D = btn.icon if btn is Button else (btn.texture_normal if btn is TextureButton else null)
		candidates.append({"name":str(btn.name),"tooltip":tip,"accessible":btn.accessibility_name,"labels":labels,"text":face_text,
			"icon":icon.resource_path if icon else "", "rect":pixel_rect(btn)})
		if str(btn.name) == wanted:
			named.append(btn)
		var has_pos := coordinate.search(info) != null
		if has_pos:
			same_cell.append(btn)
		if unit_name in info and (namesakes.size() == 1 or (has_pos and same_name_here.size() == 1)):
			identified.append(btn)
	locator_hit.merge({"actor":actor.key,"position":pos,"candidates":candidates})
	var matches := named
	var method := "name"
	if matches.is_empty():
		method = "tooltip_or_label_identity"
		matches = identified
		if matches.is_empty():
			var occupants: Array = b.game.chars.filter(func(c): return c.on_field and c.pos == actor.pos)
			if occupants.size() == 1:
				method = "unique_coordinate"
				matches = same_cell
	if matches.size() != 1:
		action_error = "定位按钮匹配 %d 个：%s @ %s" % [matches.size(),who,pos]
		return
	var btn := matches[0]
	var cell_name := "Room_%d_%d" % [actor.pos.y,actor.pos.x]
	var before: Control = b.map_view.find_child(cell_name, true, false)
	if is_instance_valid(before):
		locator_hit["before_offset"] = center(before).distance_to(center(b.map_view))
	var actual_icon: Texture2D = btn.icon if btn is Button else (btn.texture_normal if btn is TextureButton else null)
	var expected_icon: Texture2D = root.get_node("App").avatar_texture(actor["def"].get("avatar",""))
	locator_hit.merge({"unit_key":btn.get_meta("unit_key",""),"expected_name":unit_name,"expected_seat":actor.seat,
		"same_avatar":actual_icon != null and actual_icon == expected_icon, "accessible_name":btn.accessibility_name,
		"requests_before":screen.lan._request})
	var receipt := {"pressed":false}
	var observed := func(): receipt.pressed = true
	btn.pressed.connect(observed, CONNECT_ONE_SHOT)
	locator_hit.merge({"matched_by":method,"name":str(btn.name),"tooltip":btn.tooltip_text})
	await click(btn)
	if is_instance_valid(btn) and btn.pressed.is_connected(observed):
		btn.pressed.disconnect(observed)
	locator_hit["pressed"] = receipt.pressed
	if not receipt.pressed:
		action_error = "视口点击未按中定位头像：" + who
		return
	await process_frame
	await RenderingServer.frame_post_draw
	locator_hit["requests_after"] = screen.lan._request
	var tile: Control = b.map_view.find_child(cell_name, true, false)
	if is_instance_valid(tile):
		var offset := center(tile).distance_to(center(b.map_view))
		locator_hit["center_offset"] = offset
		var view_rect: Rect2 = b.map_view.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,b.map_view.size)
		var world: Control = b.map_view.world
		var board_rect: Rect2 = world.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,world.size)
		var half := view_rect.size.min(board_rect.size) * 0.5
		var bounded := center(tile).clamp(board_rect.position + half, board_rect.end - half)
		locator_hit.merge({"bounded_error":bounded.distance_to(view_rect.get_center()),
			"room_center_visible":view_rect.has_point(center(tile)),
			"room_rect":pixel_rect(tile),"map_rect":pixel_rect(b.map_view),"board_rect":pixel_rect(world)})
		var focused = b.map_view.get("_focused_cell")
		if focused != null:
			locator_hit["focused_cell"] = str(focused)
			if focused == Vector2i(actor.pos.x, actor.pos.y) and b.map_view.get_global_rect().has_point(center(tile)):
				return
		elif offset <= 2.0:
			return
	action_error = "定位后未看到对应房间：" + pos

# Rectangles in screenshot pixels (the UI itself uses stretched canvas coordinates).
func pixel_rect(n: Control) -> Array:
	var rect: Rect2 = root.get_final_transform() * n.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, n.size)
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]

func geometry(b) -> Dictionary:
	var data := {"action": [], "rooms": {}, "tasks": {}}
	for n in b.action_notes.get_children() + b.action_bar.get_children():
		if (n is Label or n is Button) and n.is_visible_in_tree():
			data.action.append([n.text, pixel_rect(n)])
	if not is_instance_valid(b.map_view):
		return data
	data["map"] = pixel_rect(b.map_view)
	data["world"] = pixel_rect(b.map_view.world)
	for cell: Vector2i in b._fx_rooms:
		var tile: Control = b._fx_rooms[cell]
		data.rooms["%d-%d" % [cell.y, cell.x]] = pixel_rect(tile)
		var task := locate(tile, "唤醒", "Label")
		if task:
			var labels := {}
			for label in task.get_parent().get_parent().find_children("*", "Label", true, false):
				if label.is_visible_in_tree():
					labels[label.text] = pixel_rect(label)
			data.tasks["%d-%d" % [cell.y, cell.x]] = labels
	return data

func execute(cmd: Array) -> void:
	var screen = main.current_screen
	var b = screen.get("battle")
	match cmd[0]:
		"read", "shot": pass
		"button": await click(locate(screen, cmd[1], "Button"))
		"named": await click(screen.find_child(cmd[1], true, false))
		"locator": await click_locator(screen, cmd[1])
		"form":
			# Only editable lobby controls. Button clicks run the normal host/join handlers.
			screen.player.text = cmd[1]
			if cmd[1] == "South":
				screen.join_ip.text = cmd[2]
				screen.join_port.text = str(int(cmd[3]))
			else:
				screen.host_port.text = str(int(cmd[3]))
				screen.slot_pick.value = int(cmd[4])
				screen.ai_pick.value = int(cmd[5])
				for i in screen.binding.item_count:
					if screen.binding.get_item_metadata(i) == cmd[2]:
						screen.binding.select(i)
				if screen.binding.get_selected_metadata() != cmd[2]:
					action_error = "绑定选项缺少指定 IP"
		"start":
			if screen._lobby_start_button.disabled:
				action_error = "成品开始按钮尚不可用"
			else:
				screen.lan.send("start", {"level":screen.level_pick.get_selected_id(), "difficulty":load("res://Scripts/Game.gd").DIFFICULTIES[screen.difficulty_pick.selected],
					"roster":screen._chosen_roster(), "seed":3})
		"operator":
			await click(locate(b.modal_layer, cmd[1], "Label"))
		"task":
			await click(task_text(b, int(cmd[1])))
		"hand":
			var fan = b.hand_box
			for i in fan._specs.size():
				var card: Dictionary = fan._specs[i].card
				if cmd[1] != "first" and b.game.card_text(card) != cmd[1]:
					continue
				for dx in [0.22, 0.4, 0.6, 0.8]:
					var p: Vector2 = fan._slots[i] * (fan._cards[i].size * Vector2(dx, 0.42))
					if fan._rest_hit(p) == i:
						await click_at(fan.get_global_transform_with_canvas() * p)
						return
			action_error = "手牌没有可点击区域或目标牌不存在"
		_: action_error = "未知操作"

func observe() -> Dictionary:
	var screen = main.current_screen
	var data := {"pid":OS.get_process_id(), "exe":OS.get_executable_path(), "editor":OS.has_feature("editor"),
		"version":ProjectSettings.get_setting("application/config/version"), "screen":main.current_name}
	if main.current_name != "coop":
		return data
	var lan = screen.lan
	var view: Dictionary = screen._last_view
	data.merge({"address":lan.address, "port":lan.port, "protocol":lan.protocol, "network":lan.state,"requests_sent":lan._request,
		"transport":lan.peer.get_class() if lan.peer != null else "", "slot":lan.slot, "status":screen.status.text})
	for key in ["stage","round","seats","setup","roster","level_name","your_turn_ended","current_slot","turn_id","remaining_ms","timer_running","can_stop_auto","enemy_round_id","logs"]:
		if view.has(key):
			data[key] = view[key]
	data["start_enabled"] = screen._lobby_start_button.is_visible_in_tree() and not screen._lobby_start_button.disabled
	if not is_instance_valid(screen.battle):
		return data
	var b = screen.battle
	var g = b.game
	data["s_cut_in_showing"] = is_instance_valid(b.performance) and (b.performance.s_cut_in.is_active() or not b.performance.activations.is_empty())
	var bar := []
	for n in b.action_notes.get_children() + b.action_bar.get_children():
		if (n is Label or n is Button) and n.is_visible_in_tree():
			bar.append(n.text)
	var tasks := {}
	for r in g.rooms:
		for t in r.tasks:
			if t.name == "唤醒":
				var lab := task_text(b,r.region)
				var labels := []
				if lab:
					for child in lab.get_parent().get_parent().find_children("*","Label",true,false):
						labels.append(child.text)
				tasks[str(r.region)] = {"id":t.id,"completed":t.completed,"progress":t.progress,"labels":labels,
					"pos":str(center(lab)) if lab else ""}
	var hand := []
	for spec in b.hand_box._specs:
		hand.append([g.card_text(spec.card),spec.card.id,spec.mode])
	data.merge({"tasks":tasks,"hand":hand,"action":bar,"fx":previous_fx,"end":b.end_btn.text,"end_enabled":b.end_btn.is_visible_in_tree() and not b.end_btn.disabled,
		"pending":g.pending.get("type") if g.pending != null else null,"modal":g.modal.get("type") if g.modal != null else null,
		"upgrades":g.pending_upgrades.map(func(u): return [g.card_text(u.card), u.card.id]),"picked":b.setup_picked,
		"allocators":view.battle.get("upgrade_allocators", []),"may_pass":view.battle.get("may_stuck_pass", false),"full_log":g.logs.map(func(e): return e.text),
		"map_rect":str(b.map_view.get_global_rect()) if b.map_view else "", "fronts":g.chars.filter(func(c): return c.on_field).map(func(c): return [c.key,c.seat,c.pos]),
		"deploy_targets":b.modal_layer.find_children("*","Label",true,false).filter(func(n): return n.is_visible_in_tree()).map(func(n): return n.text)})
	if lan.is_host:
		data["enemy_phases"] = lan.session.enemy_rounds
	return data
