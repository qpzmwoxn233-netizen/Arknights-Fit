extends "LanViewport.gd"
## External driver loaded by --script. Only the host prepares game state.
const SLayout := preload("../../godot/Tests/SAbilityLayoutProbe.gd")
var ticket := {}
var receipt := {}
var prepared := {}
var received := {}

func execute(cmd: Array) -> void:
	var screen = main.current_screen
	match cmd[0]:
		"finish":
			var music = root.get_node("Music")
			music.player.stop()
			music.player.stream = null
			root.get_node("Sfx").clear_operator_voice_queue()
		"credits-form":
			if role == "host":
				await super.execute(["form", cmd[1], cmd[2], cmd[3], 2, 0])
			else:
				screen.player.text = cmd[1]
				screen.join_ip.text = cmd[2]
				screen.join_port.text = str(int(cmd[3]))
		"credits-start":
			if not screen.lan.is_host or screen._lobby_start_button.disabled:
				action_error = "房间尚未就绪"
				return
			screen.lan.send("start", {"level":1, "difficulty":"easy", "roster":screen._chosen_roster(), "seed":4})
		"arm":
			if not screen.lan.combat.is_connected(_event):
				screen.lan.combat.connect(_event)
			var slot := int(cmd[1])
			ticket = {"slot": slot, "kind": cmd[2], "key": "%d/platinum" % slot,
				"name": screen.lan.view.seats[slot].name, "floor":screen.lan._last_event}
			received = {}
			receipt = {}
			_capture(ticket)
		"fixture":
			_prepare(screen, int(cmd[1]), cmd[2])
		"target":
			var b = screen.battle
			var uid := int(cmd[1])
			var enemy = b.game.enemies.filter(func(e): return e.uid == uid)
			if enemy.size() != 1 or b.game.pending == null or b.game.pending.type != "attackTarget":
				action_error = "指定目标不可选"
				return
			if b.map_view:
				b.map_view.center_on(Vector2i(enemy[0].pos.x,enemy[0].pos.y))
			await process_frame
			await click(b.unit_nodes.get("e:%d" % uid))
		_:
			await super.execute(cmd)

func _prepare(screen, slot: int, kind: String) -> void:
	var lan = screen.lan
	if not lan.is_host or lan.session.stage != "planning" or not lan.session._idle_play() or not lan.session.seats[slot].online or lan.session.seats[slot].ai:
		action_error = "需要两名在线真人和空闲队列"
		return
	var g = lan.session.game
	var actor = g.team_char("platinum", slot)
	if actor == null or not actor.on_field:
		action_error = "该席白金未首发"
		return
	g.set_coop_team(slot)
	prepared = {"kind":kind, "slot":slot, "instance":actor.key, "zone_before":actor.upgrade.duplicate(true)}
	if kind == "kill":
		var enemy = g.spawn_enemy("longmen_patrol", actor.pos)
		enemy.hp = 1
		prepared.merge({"uid":enemy.uid, "hp_before":enemy.hp, "position":actor.pos.duplicate()})
		g.phase = "dispatch"
		g.current_rank = 0
		g.dispatch_queue = [actor]
		g.next_dispatch()
	else:
		var is_s := kind == "s_activation"
		if g.active(actor, "a5" if is_s else "a2"):
			action_error = "所测能力已激活，不能取证"
			return
		if is_s:
			for suit in ["S", "H", "D"]:
				actor.upgrade.append(g._make({"r":6,"suit":suit}))
			g._refresh_upgrade_zone(actor)
		if g.active(actor,"a5"):
			action_error = "最后一张升级牌分配前已满足 S"
			return
		g.gain_upgrade_cards(1, "署名固定局")
		var card: Dictionary = g.pending_upgrades[0].card
		card.rank = 6 if is_s else 4
		card.suit = "C"
		prepared.merge({"pending_card":card.duplicate(), "zone_before_player_click":actor.upgrade.duplicate(true)})
	# Normal session.advance claims the choice. The owner must still submit it.

func _event(event: Dictionary) -> void:
	if ticket.is_empty() or event.kind != ticket.kind or event.number <= ticket.floor or event.actor.get("key") != ticket.key:
		return
	if event.kind == "ability_banner" and event.ability != "a2":
		return
	received = event.duplicate(true)

func _capture(armed: Dictionary) -> void:
	while is_same(armed, ticket) and receipt.is_empty():
		await RenderingServer.frame_post_draw
		if received.is_empty():
			continue
		var b = main.current_screen.battle
		if not is_instance_valid(b):
			continue
		var expected := "%d号席 · %s" % [armed.slot, armed.name]
		var credit: Dictionary = received.credit
		if credit.instance != armed.key or credit.seat != armed.slot or credit.nickname != armed.name or credit.ai or credit.takeover:
			receipt = {"failure":"权威署名不符", "event":received}
			return
		var actual := ""
		var title := ""
		var age := 0.0
		var s_layout := {}
		if armed.kind == "ability_banner":
			var label: Label = b.banner_layer.find_child("AbilityCredit",true,false)
			if not is_instance_valid(label) or not label.is_visible_in_tree() or b.performance.s_cut_in.is_active() or not b.performance.cut_in.cue.is_empty():
				continue
			var node: CanvasItem = label
			var alpha := 1.0
			while node:
				alpha *= node.modulate.a
				node = node.get_parent() as CanvasItem
			if alpha < 0.98:
				continue
			actual = label.text
			title = label.get_parent().get_child(0).text
			if not title.contains("天马视域") or not String(label.get_parent().get_child(1).text).begins_with("白金"):
				continue
		else:
			var cut = b.performance.cut_in if armed.kind == "kill" else b.performance.s_cut_in
			if not cut.is_visible_in_tree() or cut.cue.get("credit", {}) != credit or cut.age < 0.35 or cut.self_modulate.a < 0.98:
				continue
			if cut.text_layout == null or cut.text_layout.rows.is_empty():
				continue
			if armed.kind == "s_activation":
				var percent := int(root.get_node("Settings").value("font_scale"))
				s_layout = SLayout.inspect(cut, "无衣之袍，无胄之盟", "白金", expected, percent)
				if not s_layout.errors.is_empty():
					receipt = {"failure":"S 排版不符", "layout":s_layout, "event_id":received.event_id}
					return
				actual = s_layout.rows[3].text
				title = s_layout.rows[1].text
			else:
				actual = cut.text_layout.rows.back().text
				title = cut.cue.name
			age = cut.age
		if actual != expected:
			continue
		if (armed.kind == "s_activation" and title != "无衣之袍，无胄之盟") or (armed.kind == "kill" and title != "白金"):
			continue
		var file := "%s-seat%d-%s.png" % [role, armed.slot, armed.kind]
		var err := root.get_texture().get_image().save_png(evidence.path_join(file))
		receipt = {"file":file, "title":title, "text":actual, "age":age, "event_id":received.event_id,
			"kind":received.kind, "actor":received.actor, "target":received.target, "credit":credit,
			"source":received.get("source",{}), "save_error":err}
		if not s_layout.is_empty():
			receipt["layout"] = s_layout

func observe() -> Dictionary:
	var state := super.observe()
	state["fixture"] = prepared
	state["receipt"] = receipt
	if role == "host" and not prepared.is_empty() and main.current_name == "coop":
		var g = main.current_screen.lan.session.game
		var actor = g.team_char("platinum", prepared.slot)
		state["outcome"] = {"zone":actor.upgrade.duplicate(true), "a2":g.active(actor,"a2"), "a5":g.active(actor,"a5"),
			"target_present":g.enemies.any(func(e): return e.uid == prepared.get("uid",-1))}
	return state
