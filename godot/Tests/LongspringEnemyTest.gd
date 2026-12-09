extends SceneTree
var failed := 0
func _initialize(): call_deferred("test")
func check(ok, message):
	if not ok:
		failed += 1
		printerr("FAIL ",message)
func test():
	for key in GameData.DATA.ENEMIES:
		var definition: Dictionary = GameData.DATA.ENEMIES[key]
		if not definition.has("role"): continue
		seed(7091)
		var g := Game.new()
		g.set_level(3,18,"normal")
		g.begin_setup(g.setup_choices.slice(0,2).map(func(c):return c.key))
		g.resolve_longspring_option(0)
		g.resolve_longspring_option(1)
		g.enemies.clear()
		var e: Dictionary = g.spawn_enemy(key, g.frontline_roles()[0].pos)
		var info := {"key":key,"actions":[],"growth":[]}
		var floor_hp: int = e.hp
		if e.def.has("half") or e.def.has("image"):
			g.true_damage_enemy(e, int(floor_hp/2)+1)
		for step in 4:
			if g.game_over or not g.enemies.has(e): break
			var before: int = e.upgrade.size()
			var rate: int = e.def.upgrade
			info.actions.append(g.build_enemy_plan(e).map(func(a):return a.t))
			g.begin_enemy_turn()
			for i in 64:
				if g.phase != "enemy" or g.game_over:
					break
				g._update_longspring_solo_rewards()
				if g.modal != null and g.modal.type == "upgrade":
					g.auto_assign_upgrades()
				g.enemy_step()
			check(g.phase != "enemy" or g.game_over, key + " enemy round terminates")
			if g.enemies.has(e) and not g.game_over:
				check(e.upgrade.size()-before==rate,key+" live upgrade count")
				info.growth.append(e.upgrade.size()-before)
		var flags = g.enemies.map(func(a):return a.key)
		if e.def.has("first"): check(e.get("called_first",false),key+" first-attack call")
		if e.def.has("half"): check(e.get("called_half",false),key+" half-HP call")
		if e.def.has("image"): check(e.get("used_image",false),key+" hologram call")
		if e.def.has("child") and g.enemies.has(e):
			g.kill_enemy(e)
			check(g.enemies.any(func(a):return a.key==definition.child),key+" split")
		if e.def.role in ["frag","anvil"] and not g.game_over: check(not g.enemies.has(e), key+" withdrawal")
		info["last_enemies"]=flags
		print("COMBAT ",JSON.stringify(info))
	print("COMBAT failures=",failed)
	quit(int(failed>0))
