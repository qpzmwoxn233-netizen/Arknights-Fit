extends "res://HandQA/LanViewport.gd"
## Test-only extension of the two-window driver; never installed in the shared game.
const Progression := preload("res://Tests/CognitionFixture.gd")
var packets: FileAccess
var hooked
var last_hit := {}
var layout_trace: FileAccess
var previous_geometry := {}

func run() -> void:
	root.unfocusable = true
	RenderingServer.frame_pre_draw.connect(trace_geometry)
	await super.run()

func trace_geometry() -> void:
	if not is_instance_valid(main) or main.current_name != "coop": return
	var screen = main.current_screen
	var b = screen.battle
	if not is_instance_valid(b) or not is_instance_valid(b.root_box): return
	if not layout_trace:
		layout_trace = FileAccess.open(evidence + "/" + role + "-layout.jsonl",FileAccess.WRITE)
	var box: Control = b.root_box
	var children := []
	for c in box.get_children():
		if c is Control and c.visible:
			children.append([c.get_class(),snappedf(c.size.y,0.1),snappedf(c.get_combined_minimum_size().y,0.1)])
	var geometry := {"box":box.size.y,"offset_bottom":box.offset_bottom,"min":box.get_combined_minimum_size().y,
		"children":children,"fan":snappedf(b.hand_box.global_position.y-box.global_position.y,0.1),
		"anchor_bottom":box.anchor_bottom,"anchor_top":box.anchor_top,"offset_top":box.offset_top,
		"parent_height":box.get_parent_control().size.y}
	if geometry == previous_geometry: return
	previous_geometry = geometry
	layout_trace.store_line(JSON.stringify({"frame":Engine.get_process_frames(),"revision":screen.lan._revision,
		"round":b.game.round,"phase":b.game.phase,"shake":b.shake_left,"root_y":box.position.y,"geometry":geometry}))
	layout_trace.flush()

func ids(cards: Array) -> Array:
	return cards.map(func(c): return c.id)

func layout_parents(control: Control) -> Array:
	var rows := []
	while control != null:
		rows.append({"name":str(control.name),"type":control.get_class(),"rect":pixel_rect(control),
			"minimum":str(control.get_combined_minimum_size()),"custom_min":str(control.custom_minimum_size)})
		control = control.get_parent_control()
	return rows

func layers() -> Dictionary:
	var screen = main.current_screen
	var lan = screen.lan
	var v: Dictionary = lan.view
	var data := {"revision":lan._revision, "round":v.get("round",0), "slot":lan.slot,
		"stage":v.get("stage",""), "seq":v.get("queue_sequence",0), "choice_revision":v.get("choice_revision",-1),
		"queue":v.get("queue",[]).map(func(i):return [i.sequence,i.slot,i.card]), "ended":v.get("your_turn_ended",false)}
	if not v.has("battle") or not is_instance_valid(screen.battle):
		return data
	var b = screen.battle
	var fan = b.hand_box
	var rects := []
	var on_screen := []
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(root.size))
	for i in fan._cards.size():
		var c: Control = fan.card_at(i)
		var px: Array = pixel_rect(c)
		var visible_rect := viewport_rect.intersection(Rect2(px[0],px[1],px[2],px[3]))
		var ancestor: Control = c.get_parent_control()
		while ancestor != null:
			if ancestor.clip_contents:
				var r: Array = pixel_rect(ancestor)
				visible_rect = visible_rect.intersection(Rect2(r[0],r[1],r[2],r[3]))
			ancestor = ancestor.get_parent_control()
		if c.is_visible_in_tree() and visible_rect.has_area():
			on_screen.append(c.card.id)
		rects.append(px)
	data.merge({"view_ids":ids(v.hand),"battle_ids":ids(v.battle.hand),"model_ids":ids(b.game.hand),
		"spec_ids":fan._specs.map(func(s):return s.card.id),"node_ids":fan._cards.map(func(c):return c.card.id),
		"on_screen":on_screen,"card_rects":rects,"fan_rect":pixel_rect(fan),"end_rect":pixel_rect(b.end_btn),
		"viewport_px":[root.size.x,root.size.y],
		"interactive":fan._interactive,"hint":b.hint_label.text,"modal_visible":b.modal_layer.visible,
		"pause":is_instance_valid(main.pause_screen),"chat":screen._danmaku._composer.visible,
		"challenge":b.game.in_challenge,"board":v.board,"top":v.top.get("id",-1),
		"projected":v.projected.get("id",-1),"phase":b.game.phase,"difficulty":v.difficulty,
		"pause_page":main.pause_screen.view if is_instance_valid(main.pause_screen) else "",
		"font_percent":root.get_node("Settings").value("font_scale"),
		"shake_enabled":root.get_node("Settings").value("shake"),"shake_strength":root.get_node("Settings").value("shake_strength"),
		"layout_box":pixel_rect(b.root_box)})
	if lan.is_host:
		var s = lan.session
		var seats := {}
		for slot in s.hands:
			var sv: Dictionary = s.view(slot)
			var state := {"stored":ids(s.hands[slot]),"view":ids(sv.hand),"battle":ids(sv.battle.hand),
				"borrowed":is_same(s.game.hand,s.hands[slot])}
			var peer = lan._peer_slots.find_key(slot)
			if peer != null and lan._peer_views.has(peer):
				state["sent"] = ids(lan._peer_views[peer].get("hand",[]))
			seats[str(slot)] = state
		data["authority"] = {"seats":seats, "head":s._active_slot, "game_ids":ids(s.game.hand),
			"team":s.game.coop_team,"distributed_round":s._distributed_round,"enemy_phases":s.enemy_rounds}
	return data

func received(_v: Dictionary) -> void:
	packets.store_line(JSON.stringify(layers()))
	packets.flush()

func observe() -> Dictionary:
	var d := super.observe()
	if main.current_name == "coop":
		var screen = main.current_screen
		if hooked != screen.lan:
			hooked = screen.lan
			packets = FileAccess.open(evidence + "/" + role + "-snapshots.jsonl",FileAccess.WRITE)
			hooked.updated.connect(received)
		d["layers"] = layers()
		if is_instance_valid(screen.battle):
			var b = screen.battle
			d["layout_parents"] = layout_parents(b.hand_box)
			d["enemies"] = b.game.enemies.map(func(e):return [e.uid,e.def.name,e.hp,e.pos])
			d["last_hit"] = last_hit
			d["actor"] = b.game.pending.get("char",{}).get("key","") if b.game.pending != null else ""
			d["cooperative_tasks"] = []
			for r in b.game.rooms:
				for t in r.tasks:
					if t.get("coop_kind") == "contribution":
						d.cooperative_tasks.append([r.x,r.y,t.id,t.progress,t.completed,t.contributors])
			d["alternatives"] = b.game.chars.filter(func(c): return c.seat == screen.lan.slot and c.def.suit != "S" and screen._last_view.setup.any(func(o):return o.key == c.def_key)).map(func(c):return c.def.name)
			d["buttons"] = []
			for btn in b.action_bar.get_children():
				if btn is Button and not btn.disabled: d.buttons.append(btn.text)
	return d

func execute(cmd: Array) -> void:
	var screen = main.current_screen
	match cmd[0]:
		"profile":
			var st = root.get_node("Profiles").store
			var binding = st.create(cmd[1])
			var keys := Progression.HISTORICAL_ROSTER.duplicate()
			if cmd[1] == "South": keys[0] = "chen"
			if not binding.ok or not Progression.unlock_through(st, binding.id, 6) or not st.save_squad(binding.id,"","种子三",keys).ok:
				action_error = "QA profile setup failed"
		"squad":
			var picker = screen.roster_pick
			var idx: int = picker.get_item_index(1)
			if idx < 0 or picker.get_item_text(idx) != "种子三":
				action_error = "missing saved roster"
				return
			picker.select(idx)
			picker.item_selected.emit(idx)
		"drop":
			screen.lan.leave_for_reconnect()
		"resume":
			screen.join_ip.text = cmd[1]
			screen.join_port.text = str(int(cmd[2]))
			await click(locate(screen,"恢复原席位","Button"))
		"drag", "click_id", "probe":
			var fan = screen.battle.hand_box
			var i: int = ids(screen.battle.game.hand).find(int(cmd[1]))
			if i < 0:
				action_error = "card missing"
				return
			var p: Vector2
			var found := false
			for dx in [0.16,0.28,0.4,0.6,0.8]:
				var local: Vector2 = fan._slots[i] * (fan.card_at(i).size * Vector2(dx,0.42))
				if fan._rest_hit(local) == i:
					p = fan.get_global_transform_with_canvas() * local
					found = true
					break
			if not found:
				action_error = "卡片没有独立命中区域"
				return
			var dest := Vector2(p.x, fan.global_position.y-44)
			motion(p)
			await process_frame
			var hover := root.gui_get_hovered_control()
			last_hit = {"id":int(cmd[1]),"canvas":[p.x,p.y],"control":str(hover.get_path()) if hover else ""}
			if cmd[0] == "probe": return
			if cmd[0] == "click_id":
				await click_at(p)
				return
			point(p,true)
			await process_frame
			for j in range(1,6):
				var ev := InputEventMouseMotion.new()
				ev.position = p.lerp(dest,j/5.0)
				ev.global_position = ev.position
				ev.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(ev,true)
				await process_frame
			point(dest,false)
		"font": root.get_node("Settings").set_value("font_scale", int(cmd[1]))
		"shake": root.get_node("Settings").set_value("shake", bool(cmd[1]))
		"window": root.size = Vector2i(int(cmd[1]),int(cmd[2]))
		"tap_visible_point":
			var p := Vector2(float(cmd[1]),float(cmd[2]))
			if not root.get_visible_rect().has_point(p):
				action_error = "测试点击不在视口内"
				return
			await click_at(p)
		"map_item":
			var map = screen.battle.map_view
			var tile = map.find_child("Room_%d_%d" % [int(cmd[2]),int(cmd[1])],true,false)
			var label = locate(tile,cmd[3],"Label") if tile else null
			if label and cmd[3] == "源石虫":
				# Unit name is below the clickable portrait.
				label = label.get_parent().get_child(0)
			if not is_instance_valid(label):
				action_error = "地图标签不存在：" + str(cmd)
				return
			var area: Rect2 = map.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,map.size)
			for attempt in 12:
				var target := center(label)
				if area.grow(-4).has_point(target):
					await click_at(target)
					return
				# Drag the map surface to expose the target label in the actual view.
				var start := area.get_center()
				var delta := (start-target).clamp(-area.size*0.38,area.size*0.38)
				motion(start)
				point(start,true)
				for step in range(1,5):
					var ev := InputEventMouseMotion.new()
					ev.position = start + delta*step/4.0
					ev.global_position = ev.position
					ev.button_mask = MOUSE_BUTTON_MASK_LEFT
					root.push_input(ev,true)
					await process_frame
				point(start+delta,false)
				await process_frame
			action_error = "地图平移后未找到可见标签：" + str(cmd)
		"key":
			for pressed in [true,false]:
				var ev := InputEventKey.new()
				ev.keycode = int(cmd[1])
				ev.pressed = pressed
				root.push_input(ev,true)
				await process_frame
		"pause_button": await click(locate(main.pause_screen,cmd[1],"Button"))
		"reward_card":
			var card = locate(screen.battle.modal_layer,cmd[1],"Label")
			await click(card)
		_: await super.execute(cmd)
