extends SceneTree
## Deterministic balance audit, not a pass/fail regression test.
## godot --headless --path godot --script res://Tests/BalanceAudit.gd -- --seeds=48

const KEYS := ["melan", "kroos", "fang", "hibisc", "rope", "glaze", "greyy", "snakek", "chen", "kaleido"]
const CARD_SAMPLES := 288
var prefer_growth := true
var faults := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var count := 48
	var checks_only := false
	var longmen_smoke := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			count = maxi(1, int(arg.get_slice("=", 1)))
		elif arg == "--checks-only":
			checks_only = true
		elif arg == "--longmen-smoke":
			longmen_smoke = true
	if longmen_smoke:
		_run_longmen(mini(count, 12))
		quit(0 if faults == 0 else 1)
		return
	_rule_probes()
	if checks_only:
		quit()
		return
	print("LAB key extras D1 D2 twoTargets(D1+D1) meanRange HPRecovered shield a2 a3 a4 a5")
	for key in KEYS + ["yanyou"]:
		for extras in [0, 6]:
			print(_lab(key, extras))
	print("PAIR key starts wins earlyDeaths remainingHP_if_win growthWins pressureWins capped")
	var summary := {}
	for key in KEYS:
		summary[key] = [0, 0, 0, 0, 0, 0, 0]
	for i in KEYS.size():
		for j in range(i + 1, KEYS.size()):
			var pair := [KEYS[i], KEYS[j]]
			for n in count:
				prefer_growth = n % 2 == 0
				var result := _play(match_seed(n / 2), pair if n % 4 < 2 else [pair[1], pair[0]])
				for key in pair:
					var row: Array = summary[key]
					row[0] += 1
					row[1] += int(result[0])
					row[2] += int(not result[0] and result[1] < 10)
					row[3] += int(result[2]) if result[0] else 0
					row[4 if prefer_growth else 5] += int(result[0])
					row[6] += int(result[3])
	for key in KEYS:
		print("PAIR ", key, " ", summary[key])
	print("matches=", KEYS.size() * (KEYS.size() - 1) / 2 * count, " faults=", faults)
	quit(0 if faults == 0 else 1)

func _rule_probes() -> void:
	seed(78489)
	var g := Game.new()
	g.enemies.clear()
	g.recruit("greyy", {"y": 1, "x": 1})
	var c: Dictionary = g.char_by_key["greyy"]
	c["upgrade"].append_array(g.craft_cards(c["def"]["abilities"][2]["cd"]))
	g.refresh_char(c)
	var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	var rescue: Dictionary = g.room(1, 2)["tasks"][0]
	var old: int = rescue["progress"]
	g.pending = {"type": "attackTarget", "char": c, "targets": [e]}
	g.choose_attack_target(e["uid"])
	g.choose_remote_occupy(e["pos"], "rescue")
	print("PROBE greyy03 active=", g.active(c, "a3"), " rescueBefore=", old, " rescueAfter=", rescue["progress"], " pending=", str(g.pending).left(100))

	g.enemies.clear()
	g.recruit("yanyou", {"y": 1, "x": 1})
	c = g.char_by_key["yanyou"]
	c["upgrade"].append_array(g.craft_cards(c["def"]["abilities"][1]["cd"]))
	g.refresh_char(c)
	e = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	var other: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	e["shield"] = 20
	g.pending = {"type": "action", "char": c}
	g.do_action("attack")
	g.choose_attack_target(e["uid"])
	g.choose_attack_target(other["uid"])
	g.confirm_multi_attack()
	print("PROBE yanyou02 active=", g.active(c, "a2"), " range=", c["stats"]["range"], " firstBurn=", e["burn"], " firstHP=", e["hp"], " firstShield=", e["shield"], " secondBurn=", other["burn"], " pending=", str(g.pending).left(100))

	g.enemies.clear()
	g.recruit("kaleido", {"y": 1, "x": 1})
	c = g.char_by_key["kaleido"]
	var hp := g.core_hp
	g.phase = "play"
	g.discard = [{"id": -80, "rank": 2, "suit": "S"}]
	g.hand = [{"id": -81, "rank": 2, "suit": "S"}]
	g.play_card(0)
	g.do_action("occupy")
	g.choose_occupy_task("wake")
	g.do_action("move")
	g.choose_move_target(1, 2)
	print("PROBE kaleido01 coreLossOccupyMove=", hp - g.core_hp, " pos=", c["pos"], " phase=", g.phase)

func match_seed(n: int) -> int:
	return 10831 + n * 19237

func _lab(key: String, extras: int) -> String:
	var sums := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for n in CARD_SAMPLES:
		seed(match_seed(n))
		var g := Game.new()
		g.enemies.clear()
		g.recruit(key, {"x": 2, "y": 1})
		var c: Dictionary = g.char_by_key[key]
		c["upgrade"].append_array(g.draw_upgrade(extras))
		g.refresh_char(c)
		sums[3] += float(c["stats"]["range"])
		for ab in range(2, 6):
			sums[ab + 4] += float(g.active(c, "a%d" % ab))
		for scenario in 3:
			# Same-floor target at distance 1, distance 2, or two at distance 1. All six dispatch ranks.
			for rank in range(1, 7):
				g.enemies.clear()
				g.core_hp = 8
				g.round += 1
				g.phase = "play"
				c["pos"] = {"y": 1, "x": 1}
				c["last_rank"] = rank
				c["str"] = 0
				c["shield"] = 0
				c["flags"].clear()
				c["flags"]["multi_hits"] = {}
				var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 3 if scenario == 1 else 2})
				e["hp"] = 100
				var secondary = null
				if scenario == 2:
					secondary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
					secondary["hp"] = 100
				if g.can_attack(c, e):
					g.perform_attack(c, e)
					g.after_action(c)
					# Include immediate attack-linked support and chain damage, not extra basic actions.
					for step in 6:
						if g.pending == null:
							break
						if g.pending["type"] == "chainPick":
							g.choose_chain_enemy(secondary["uid"])
						elif g.pending["type"] == "shieldPick":
							g.choose_shield_char(key)
						else:
							break
				sums[scenario] += (100.0 - e["hp"] + (100.0 - secondary["hp"] if secondary != null else 0.0)) / 6.0
				if scenario == 0:
					sums[4] += (g.core_hp - 8.0) / 6.0
					sums[5] += c["shield"] / 6.0
				g.pending = null
				g.choice_queue.clear()
				g.a5_queue.clear()
	var line := "LAB %s +%d" % [key, extras]
	for s in sums:
		line += " %.3f" % (s / CARD_SAMPLES)
	return line

func _run_longmen(count: int) -> void:
	for keys in [["melan", "chen"], ["kroos", "rope"], ["hibisc", "snakek"]]:
		var won := 0
		var reached := 0
		var capped := 0
		var win_rounds: Array = []
		for i in count:
			prefer_growth = i % 2 == 0
			var result := _play(match_seed(i), keys, 2)
			won += int(result[0])
			reached += int(result[4])
			capped += int(result[3])
			if result[0]: win_rounds.append(result[1])
		print("LONGMEN %s games=%d reached=%d won=%d capped=%d win_rounds=%s" % [keys, count, reached, won, capped, win_rounds])
	print("LONGMEN faults=", faults)

func _play(seed_value: int, keys: Array, level_id: int = 1) -> Array:
	seed(seed_value)
	var g := Game.new()
	if level_id != 1:
		g.set_level(level_id, seed_value)
	g.begin_setup(keys)
	var budget := 1600
	var round_limit := 29 if level_id == 2 else 21
	while not g.game_over and not g.level_won and g.round <= round_limit and budget > 0:
		budget -= 1
		if not _step(g, keys):
			printerr("Unknown audit state: ", g.phase, "/", g.pending, "/", g.modal)
			faults += 1
			break
	if budget <= 0:
		faults += 1
		printerr("Audit step limit: ", keys, " seed=", seed_value, " phase=", g.phase)
	return [g.level_won, g.round, g.core_hp, g.round > round_limit, g.wheel_fired.has(g.final_battle_round())]

func _step(g: Game, protected_keys: Array) -> bool:
	if not g.pending_upgrades.is_empty():
		g.assign_upgrade(_recipient(g))
		return true
	if g.modal != null:
		var m: Dictionary = g.modal
		match m["type"]:
			"recruit":
				var choice: String = m["choices"][0]
				var missing := ["S", "D", "H", "C"]
				for c in g.front_chars(): missing.erase(c["def"]["suit"])
				for key in m["choices"]:
					if g.char_by_key[key]["def"]["suit"] in missing:
						choice = key
						break
				g.choose_recruit(choice)
			"relic":
				if m["choices"].is_empty(): g.modal = null
				else: g.choose_relic(m["choices"][0])
			"equip": g.choose_equip_target(m["fronts"][0])
			"retire":
				for k in m["fronts"]:
					if k not in protected_keys:
						g.retire_front(k)
						return true
				g.retire_front(m["fronts"][0])
			_: return false
		return true
	if g.pending != null:
		return _pending(g)
	match g.phase:
		"enemy": g.enemy_step()
		"discard": g.discard_card(_least(g))
		"dispatch": g.end_dispatch_char()
		"play": _play_phase(g)
		_: return false
	return true

func _recipient(g: Game) -> String:
	var best := ""
	var best_score := -INF
	var card: Dictionary = g.pending_upgrades[0]["card"]
	for c in g.front_chars():
		var cards: Array = c["upgrade"] + [card]
		var score: float = -0.28 * c["upgrade"].size()
		if int(card["rank"]) == 6:
			score += 0.30 * g.hit_count(c)
		for ab in c["def"]["abilities"]:
			if ab.get("unlimited", false):
				score += 3.0 * (CardDB.count_matches(cards, ab["cd"]) - g.count_of(c, ab["key"]))
			elif not g.active(c, ab["key"]) and CardDB.check(cards, ab["cd"])["ok"]:
				if not ab.has("prereq") or g.active(c, ab["prereq"]): score += 3.5
		if score > best_score:
			best_score = score
			best = c["key"]
	return best

func _distance(g: Game, pos: Dictionary) -> int:
	var d := Game.UNREACHABLE
	for e in g.enemies:
		d = mini(d, g.distance(pos, e["pos"]))
	return d

func _card_value(g: Game, rank: int, suit: String) -> float:
	var value := 0.0
	for c in g.front_chars():
		if suit not in g.char_suits(c): continue
		var d := _distance(g, c["pos"])
		var damage := float(g.atk_of(c) + g.str_of(c)) * g.hit_count(c)
		if c["key"] == "rope" and d == 2: damage += 1.0
		if c["key"] == "glaze" and rank < (4 if g.active(c, "a2") else 5): damage = 0.0
		if not g.enemies.is_empty() and d <= int(c["stats"]["range"]):
			value += 1.5 + minf(damage, 9.0) * (0.9 if g.in_challenge else 0.42)
		elif not g.in_challenge and not g.tasks_in_room(c).is_empty():
			value += 2.1
		else:
			value += 1.3
	return value

func _best_card(g: Game, as_club := false) -> Array:
	var index := -1
	var score := -INF
	for i in g.hand.size():
		var card: Dictionary = g.hand[i]
		var suit: String = "C" if as_club else card["suit"]
		if not g.can_play(card, suit): continue
		var next_score := 0.0
		var links := 0
		for j in g.hand.size():
			if j == i: continue
			var b: Dictionary = g.hand[j]
			if b["rank"] == card["rank"] or b["suit"] == suit:
				links += 1
				next_score = maxf(next_score, _card_value(g, b["rank"], b["suit"]))
		var s := _card_value(g, card["rank"], suit) + 0.58 * next_score + 0.36 * links
		if s > score:
			index = i
			score = s
	return [index, score]

func _least(g: Game) -> int:
	var at := 0
	var low := INF
	for i in g.hand.size():
		var c: Dictionary = g.hand[i]
		var v := _card_value(g, c["rank"], c["suit"])
		if v < low:
			low = v
			at = i
	return at

func _play_phase(g: Game) -> void:
	var best := _best_card(g)
	for c in g.front_chars():
		for ab in c["def"]["abilities"]:
			if not ab.get("command", false) or not g.can_use_command(c, ab): continue
			if c["key"] == "fang":
				var wild := _best_card(g, true)
				if wild[0] == -1 or wild[1] <= best[1] + 0.4: continue
			if c["key"] == "kroos" and not g.in_challenge and (not g.tasks_in_room(c).is_empty() or _distance(g, c["pos"]) < 2): continue
			if c["key"] == "kroos" and g.in_challenge and _distance(g, c["pos"]) < 1: continue
			if g.use_command(c, ab): return
	if int(best[0]) >= 0: g.play_card(best[0])
	elif not g.hand.is_empty(): g.stuck_pass(_least(g))
	else: g.end_play_phase()

func _target(g: Game, c: Dictionary, list: Array) -> Dictionary:
	var best: Dictionary = list[0]
	var dmg := (g.atk_of(c) + g.str_of(c)) * g.hit_count(c)
	var score := -INF
	for e in list:
		var s: float = (10.0 if e["hp"] + e["shield"] <= dmg else 0.0) - e["hp"] * 0.07
		if e["key"] == "soldier": s += 2.0
		if s > score:
			best = e
			score = s
	return best

func _move(g: Game, c: Dictionary, list: Array, tag: String) -> Dictionary:
	var old_d := _distance(g, c["pos"])
	var best: Dictionary = list[0]
	var score := -INF
	for pos in list:
		var d := _distance(g, pos)
		var s := -float(d)
		if d <= c["stats"]["range"]:
			s += 3.0
			if c["key"] == "rope" and d == 2: s += 1.5
		if g.in_challenge and old_d <= c["stats"]["range"] and d > 1 and d <= c["stats"]["range"]:
			s += 1.6
		if not g.in_challenge and tag != "melan_a3":
			var r = g.room_of(pos)
			for t in r.get("tasks", []):
				if g.task_available(t):
					s += 1.6 if t["id"] == "rescue" else (2.8 if prefer_growth else 0.8)
		if g.level_id == 2:
			var marked := g.enemy_warnings().any(func(w): return w["cells"].has(pos))
			if marked:
				s -= 4.0
			elif g.in_challenge and g.enemy_warnings().any(func(w): return w["cells"].has(c["pos"])):
				s += 3.5
			if not g.in_challenge and prefer_growth and g.round < 11:
				for r in g.rooms:
					if r["tasks"].any(func(t): return g.task_available(t) and t["reward"]["t"] in ["recruit", "upgrade"]):
						if g.distance(pos, r) < g.distance(c["pos"], r): s += 1.1
		if s > score:
			best = pos
			score = s
	return best

func _tactic(g: Game, c: Dictionary, key: String, can_attack: bool) -> float:
	var base := -1.0
	var n := g.enemies.size()
	var d := _distance(g, c["pos"])
	match c["key"] + ":" + key:
		"melan:a3":
			if d <= 3 and (not can_attack or n > 1): base = 4.8
		"melan:a4":
			for e in g.enemies:
				if e["pos"]["x"] != c["pos"]["x"] and e["pos"]["y"] == c["pos"]["y"]:
					base = 4.1 if not can_attack or n > 1 else 2.8
		"melan:a5":
			if d <= 1 and g.in_challenge: base = 6.5
		"fang:a3":
			if not g.tasks_in_room(c).is_empty(): base = 4.6
		"fang:a5": base = 7.0
		"hibisc:a5":
			if g.core_hp <= 12 and _direction(g, c, true)[1] >= 2: base = 6.1
		"greyy:a4":
			if n > 0 and (not can_attack or n > 2): base = 3.4
		"greyy:a5":
			if n > 0 and not g.enemies.any(func(e): return e.get("arc") != null): base = 4.0
		"snakek:a4":
			if g.in_challenge or (g.hand.size() < 3 and g.round > 1): base = 6.0
		"chen:a2":
			if d <= 2 and g.str_of(c) < 3 and (g.hand.any(func(p): return p["suit"] == c["def"]["suit"]) or g.atk_of(c) == 0): base = 5.0
		"chen:a3":
			if not can_attack and not g.enemies.is_empty(): base = 2.7
		"chen:a4":
			if d <= 1 and c["shield"] == 0 and g.core_hp < 12: base = 3.5
		"kaleido:a3":
			if g.core_hp > 3 and (g.active(c, "a4") and d <= 3): base = 5.0
			elif g.core_hp > 8 and g.room_of(c["pos"]).get("recruit", false) and g.tasks_in_room(c).size() > 0 and prefer_growth: base = 3.6
	return base

func _direction(g: Game, c: Dictionary, healing: bool) -> Array:
	var front := 0
	var back := 0
	var units := g.front_chars() if healing else g.enemies
	for e in units:
		if e["pos"]["y"] != c["pos"]["y"]: continue
		var d := int(e["pos"]["x"] - c["pos"]["x"]) * int(c["facing"])
		if healing and absi(d) > 3: continue
		if d > 0: front += 1
		elif d < 0: back += 1
	return ["front" if front >= back else "back", maxi(front, back)]

func _pending(g: Game) -> bool:
	var p: Dictionary = g.pending
	var c: Dictionary = p.get("char", {})
	match p["type"]:
		"action":
			var acts := g.available_actions(c)
			var can_attack := acts.any(func(a): return a["kind"] == "attack" and a["ok"])
			var escapes := false
			var warnings := g.enemy_warnings()
			if not warnings.is_empty():
				var cells: Array = warnings[0]["cells"]
				escapes = cells.has(c["pos"]) and g.move_targets(c).any(func(pos): return not cells.has(pos))
				if escapes:
					# 躲清场，除非这一击就能结束战斗。
					var dmg := (g.atk_of(c) + g.str_of(c)) * g.hit_count(c)
					escapes = not g.enemies.any(func(e): return g.can_attack(c, e) and dmg >= int(e["hp"]) + int(e["shield"]))
			var best := "skip"
			var score := 0.0
			for a in acts:
				if not a["ok"]: continue
				var s := -1.0
				match a["kind"]:
					"attack":
						if c["key"] != "chen" or g.atk_of(c) + g.str_of(c) > 0:
							s = 4.0 if g.in_challenge or not prefer_growth else 3.25
					"occupy": s = 3.9 if prefer_growth else 3.2
					"move": s = 5.5 if escapes else 2.25
					"tactic":
						for ab in a["tactics"]: s = maxf(s, _tactic(g, c, ab["key"], can_attack))
				if s > score:
					score = s
					best = a["kind"]
			g.do_action(best)
		"attackTarget": g.choose_attack_target(_target(g, c, p["targets"])["uid"])
		"attackMulti":
			for e in p["targets"]:
				g.choose_attack_target(e["uid"])
			g.confirm_multi_attack()
		"remoteOccupy": g.choose_remote_occupy(p["targets"][0]["pos"], p["targets"][0]["task"]["id"])
		"fangSupport": g.choose_fang_support(p["targets"][0]["key"])
		"moveTarget":
			var pos := _move(g, c, p["targets"], p.get("after", ""))
			g.choose_move_target(pos["y"], pos["x"])
		"occupyTarget": g.choose_occupy_task(p["tasks"][0]["id"])
		"tacticPick":
			var best: Dictionary = p["tactics"][0]
			var top := -INF
			var can_attack := g.enemies.any(func(e): return g.can_attack(c, e))
			for ab in p["tactics"]:
				var s := _tactic(g, c, ab["key"], can_attack)
				if s > top:
					top = s
					best = ab
			g.choose_tactic(best["key"])
		"tacticDir": g.choose_tactic_dir(_direction(g, c, c["key"] == "hibisc")[0])
		"tacticEnemy": g.choose_tactic_enemy(_target(g, c, g.enemies)["uid"])
		"chainPick": g.choose_chain_enemy(_target(g, c, p["enemies"])["uid"])
		"snakekMode": g.choose_snakek_mode("damage")
		"shieldPick":
			var best := ""
			var top := INF
			for ch in g.front_chars():
				if ch["key"] == p.get("exclude", ""): continue
				var score := float(_distance(g, ch["pos"])) + 0.30 * float(ch["shield"])
				if score < top:
					best = ch["key"]
					top = score
			if best != "": g.choose_shield_char(best)
			else: g.skip_choice()
		"wildPick":
			var best := _best_card(g, true)
			if best[0] != -1: g.pick_wild_card(best[0])
			else: g.cancel()
		"chenKick": g.choose_chen_kick(_target(g, c, p["targets"])["uid"])
		"chenA5": g.choose_chen_a5_run(p["left"][0])
		"chenA5Attack": g.choose_chen_a5_attack(_target(g, c, p["targets"])["uid"])
		_: return false
	return true
