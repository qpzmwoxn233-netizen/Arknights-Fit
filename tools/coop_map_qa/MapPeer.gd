extends "res://HandQA/LanViewport.gd"
## Only the host arranges the starting pieces. All player actions use the game UI.

const Progression := preload("res://Tests/CognitionFixture.gd")
var hit := {}

func run() -> void:
	root.unfocusable = true
	await super.run()

func execute(cmd: Array) -> void:
	var screen = main.current_screen
	match cmd[0]:
		"profile":
			var store = root.get_node("Profiles").store
			var profile = store.create(cmd[1])
			if not profile.ok or not Progression.unlock_through(store, profile.id, 6) or not store.save_squad(
				profile.id, "", "地图复现", Progression.HISTORICAL_ROSTER).ok:
				action_error = "测试账号或编队创建失败"
		"squad":
			var pick = screen.roster_pick
			pick.select(pick.get_item_index(1))
			pick.item_selected.emit(pick.selected)
		"start_seed":
			screen.lan.send("start", {"level":1, "difficulty":"easy", "roster":screen._chosen_roster(), "seed":0})
		"arrange":
			if not screen.lan.is_host:
				action_error = "仅房主布置场景"
				return
			var session = screen.lan.session
			var game: Game = session.game
			if cmd[1] == "slug":
				var slug: Dictionary = game.enemies.filter(func(e): return e.key == "slug")[0]
				game.enemies.assign([slug])
				slug.pos = {"x":int(cmd[2]), "y":1}
				slug.facing = -1
				slug.alerted = true
				for c in game.chars.filter(func(c): return c.on_field):
					var is_target: bool = c.key == "%d/wayfarer" % int(cmd[4])
					# Other allies stand on the far side of a genuine locked park.
					c.pos = {"x":int(cmd[3]) if is_target else (10 if int(cmd[2]) == 3 else 1), "y":1}
			else:
				for x in [4, 9]:
					game.room(1,x).locked = false
				# Two real, separately owned operators. Leave the other units in play.
				game.team_char("wayfarer",1).pos = {"x":5, "y":1}
				game.team_char("wayfarer",2).pos = {"x":6, "y":1}
				for slot in [1,2]:
					session.hands[slot].append(game._make({"suit":"H","r":4}))
				game.discard.append(game._make({"suit":"H","r":3}))
			screen.lan._publish()
		"focus":
			screen.battle.map_view.center_on(Vector2i(int(cmd[1]),1))
			# Leave some vertical margin so the room number and unit both fit.
			await click(screen.battle.find_child("ZoomOut",true,false))
			await click(screen.battle.find_child("ZoomOut",true,false))
		"cell":
			var b = screen.battle
			var tile: Control = b._fx_rooms[Vector2i(int(cmd[1]),1)]
			var p: Vector2 = tile.get_global_transform_with_canvas() * (tile.size * Vector2(0.12,0.5))
			if not b.map_view.get_global_rect().has_point(p):
				action_error = "房间不在视口内"
				return
			motion(p)
			await process_frame
			var actual := root.gui_get_hovered_control()
			hit = {"xy":[int(cmd[1]),1], "point":str(p), "node":str(actual.get_path()) if actual else "",
				"requests_before":screen.lan._request, "actor":b.game.pending.char.key}
			await click_at(p)
			hit.requests_after = screen.lan._request
		"invalid_wire":
			# Negative control uses the same revision and sender as the legal click.
			screen._battle_input({"method":"choose_engine_cell", "args":{"x":int(cmd[1]), "y":1}})
		_:
			await super.execute(cmd)

func units(game: Game) -> Dictionary:
	var data := {}
	for c in game.chars.filter(func(c): return c.on_field):
		data[c.key] = {"pos":c.pos,"seat":c.seat,"facing":c.facing}
		if c.def_key == "wayfarer":
			data[c.key]["used"] = game.tactic_used(c,c.def.abilities[0])
		if game.is_floating_engine(c):
			data[c.key]["serial"] = c.serial
	return data

func observe() -> Dictionary:
	var d := {"screen":main.current_name, "pid":OS.get_process_id(), "error":action_error}
	if main.current_name != "coop": return d
	var screen = main.current_screen
	var lan = screen.lan
	var v: Dictionary = lan.view
	d.merge({"stage":v.get("stage",""), "seats":v.get("seats",{}).size(), "slot":lan.slot,
		"protocol":lan.protocol,"port":lan.port,"transport":lan.peer.get_class() if lan.peer else "",
		"ready":screen._lobby_start_button.is_visible_in_tree() and not screen._lobby_start_button.disabled,
		"status":screen.status.text, "requests":lan._request})
	if not is_instance_valid(screen.battle): return d
	var b = screen.battle
	var g: Game = b.game
	var highlights := []
	var room_headers := {}
	var drawn := {}
	for cell: Vector2i in b._fx_rooms:
		var tile: Control = b._fx_rooms[cell]
		if tile.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			highlights.append([cell.x,cell.y])
			var heading: Control = tile.get_meta("detail").get_child(0)
			room_headers[str(cell.x) + "," + str(cell.y)] = heading.get_child(1).text
		for key in b.unit_nodes:
			if tile.is_ancestor_of(b.unit_nodes[key]):
				drawn[key] = [cell.x,cell.y]
	var p: Dictionary = g.pending if g.pending != null else {}
	d.merge({"round":g.round, "choice":p.get("type",""), "actor":p.get("char",{}).get("key",""),
		"received":v.battle.enemies.map(func(e):return [e.uid,e.pos,e.facing]), "units":units(g),
		"received_engines":v.battle.chars.filter(func(c): return c.def_key == "floating_engine").map(func(c):return [c.key,c.seat,c.serial,c.pos]),
		"locks":g.rooms.filter(func(r):return r.get("locked",false)).map(func(r):return [r.x,r.y]),
		"drawn":drawn,"highlights":highlights,"headers":room_headers,"targets":p.get("targets",[]) if p.get("type")=="enginePlace" else [],
		"current":v.get("current_slot",0),"end_enabled":b.end_btn.visible and not b.end_btn.disabled,
		"hand":g.hand.map(func(card):return Game.card_text(card)), "hit":hit, "end":b.end_btn.text,
		"labels":b.action_bar.get_children().map(func(n):return n.get("text")), "candidates":v.get("setup",[])})
	if lan.is_host:
		var s = lan.session
		var a: Game = s.game
		var receipts := []
		for row in s.used_ids.values():
			var msg: Dictionary = row.request
			if msg.get("method") == "choose_engine_cell":
				receipts.append({"slot":row.slot, "args":msg.args, "result":row.result,"id":msg.action_id})
		var slugs := []
		for e in a.enemies.filter(func(e):return e.key == "slug"):
			var target = a._enemy_target(e)
			slugs.append({"uid":e.uid,"pos":e.pos,"alerted":e.alerted,"facing":e.facing,
				"plan":a.build_enemy_plan(e),"target":target.key if target else "",
				"distance":a.distance(e.pos,target.pos) if target else -1,"range":a.enemy_range(e)})
		d["host"] = {"units":units(a),"receipts":receipts,"slugs":slugs,
			"targets":a.pending.targets if a.pending != null and a.pending.type=="enginePlace" else [],
			"actor":a.pending.char.key if a.pending != null and a.pending.has("char") else "",
			"moves":a.logs.filter(func(l):return l.cls=="enemyMove").map(func(l):return l.text),
			"attacks":a.logs.filter(func(l):return l.cls=="enemyAttack").map(func(l):return l.text)}
	return d
