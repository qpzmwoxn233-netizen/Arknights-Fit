extends SceneTree
## Three loopback ENet participants, with the host using the normal lobby and battle renderer.

const Adapter := preload("res://Scripts/CoopLan.gd")
const Rules := preload("res://Scripts/Longspring.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
var main: Control
var room: Control
var host: Adapter
var guests: Array[Adapter] = []
var port: int
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func _until(condition: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 7000
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return _check(false, label)
		await create_timer(0.03).timeout
	return true

func _votes(option: int, number: int) -> void:
	for peer in [host] + guests:
		peer.send("longspring_vote", {"option": option, "decision": number})

func _shared(wanted: Callable) -> bool:
	for peer in [host] + guests:
		if not peer.view.has("battle") or not wanted.call(peer.view):
			return false
	return true

func _run() -> void:
	var profile_path := "user://longspring-lan-%d.json" % OS.get_process_id()
	var profiles := root.get_node("Profiles")
	profiles.store = Store.new(profile_path)
	profiles.store.create("长泉房主")
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("coop", {"official_run": false})
	room = main.current_screen
	port = 31000 + OS.get_process_id() % 17000
	room.host_port.text = str(port)
	room.slot_pick.value = 3
	room.ai_pick.value = 0
	room._host()
	host = room.lan
	if _check(host.is_host, "normal cooperation form creates a room"):
		await _exercise()
	for peer in guests:
		peer.close()
		peer.queue_free()
	guests.clear()
	host.close()
	main.queue_free()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	root.get_node("Sfx").clear_operator_voice_queue()
	await create_timer(0.4).timeout
	for target in [profile_path, profile_path + ".bak"]:
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	print("Longspring loopback LAN failures=", failures)
	quit(1 if failures else 0)

func _exercise() -> void:
	var obsolete := Adapter.new()
	root.add_child(obsolete)
	obsolete.protocol = 9
	var notices: Array[String] = []
	obsolete.notice.connect(func(message: String): notices.append(message))
	obsolete.join("127.0.0.1", port, "旧版")
	var rejected := await _until(func(): return "合作协议版本不一致" in notices, "protocol 9 client receives version mismatch")
	obsolete.close()
	obsolete.queue_free()
	if not rejected:
		return
	for i in 2:
		var guest := Adapter.new()
		guest.name = "LongspringGuest%d" % (i + 1)
		root.add_child(guest)
		guests.append(guest)
		_check(guest.join("127.0.0.1", port, "访客%d" % (i + 1)).is_empty(), "guest connects")
		if not await _until(func(): return guest.state == "connected", "guest receives seat"):
			return
		guest.send("set_roster", {"roster": Adapter.Session.Rules.DEFAULT_ROSTER})
	if not await _until(func(): return host.view.seats.size() == 3 and host.view.seats[2].roster_ready and host.view.seats[3].roster_ready, "guest rosters sync"):
		return
	var index: int = room.level_pick.get_item_index(Rules.ID)
	if not _check(index >= 0, "normal lobby offers Longspring"):
		return
	room.level_pick.select(index)
	host.send("start", {"level":room.level_pick.get_selected_id(), "difficulty":"easy", "seed":13,
		"roster":Adapter.Session.Rules.DEFAULT_ROSTER})
	if not await _until(func(): return _shared(func(v): return v.stage == "setup" and v.level == Rules.ID), "lobby launches the selected game"):
		return
	for peer in [host] + guests:
		var keys: Array = peer.view.setup.slice(0, 2).map(func(c): return c.key)
		peer.send("deploy", {"keys": keys})
	if not await _until(func(): return _shared(func(v): return v.stage == "longspring_map" and v.battle.longspring.balance == Rules.LEVEL.startingSand), "all clients start at the same macro map"):
		return
	_check(room.battle.find_child("LongspringMap", true, false).visible, "host shows selectable overview")
	var quitter := guests[1]
	quitter.leave_for_reconnect()
	if not await _until(func(): return not host.session.seats[3].online, "host records disconnection"):
		return
	host.send("longspring_vote", {"option": 0, "decision": 0})
	guests[0].send("longspring_vote", {"option": 0, "decision": 0})
	_check(quitter.join("127.0.0.1", port, "", true).is_empty(), "guest resumes the same room")
	if not await _until(func(): return quitter.state == "connected" and quitter.view.your_slot == 3 and quitter.view.get("longspring_vote", {}).get("submitted", []).size() == 2, "rejoin preserves incomplete decision"):
		return
	quitter.send("longspring_vote", {"option": 0, "decision": 0})
	if not await _until(func(): return _shared(func(v): return v.battle.longspring.decision == 1 and v.battle.longspring.balance == Rules.LEVEL.startingSand - 1), "unanimous exploration publishes one discovered instance"):
		return
	var clash := {"option": 0, "decision": 1}
	host.send("longspring_vote", clash)
	guests[0].send("longspring_vote", clash)
	guests[1].send("longspring_vote", {"option": 1, "decision": 1})
	if not await _until(func(): return _shared(func(v): return v.battle.longspring.decision == 2), "differing votes resolve on host"):
		return
	var game := host.session.game
	var first: Dictionary = game.longspring.last
	_check(_shared(func(v): return v.battle.longspring.last == first), "every peer sees the same selected vote")
	guests[1].send("longspring_vote", {"option": 1, "decision": 1})
	await create_timer(0.4).timeout
	_check(game.longspring.decision == 2, "stale replay over ENet has no effect")
	if game.longspring.mode == "map":
		_votes(1, 2)
		if not await _until(func(): return _shared(func(v): return v.battle.longspring.mode == "node"), "all clients can enter a discovered instance"):
			return
	var board: Dictionary = game.longspring.nodes[1]
	var solo_enemies := 0
	for cell in board.rooms:
		solo_enemies += cell.get("spawns", []).size()
	var scaled := func(v):
		return v.battle.rooms.size() == board.rooms.size() * 3 and v.battle.enemies.size() == 3 * solo_enemies
	_check(_shared(scaled), "all peers see the same 3x tactical map and enemies")
	# Controller fixtures set the tactical situation. Choices, reconnection and
	# stage transitions pass through the actual ENet lobby and snapshots.
	var owner: Adapter = guests[0]
	_check(_shared(func(v): return v.battle.longspring.nodes[1] == board), "authoritative encounter identical")
	_occupy_area(1, 2)
	if not await _until(func(): return _shared(func(v): return v.battle.longspring.nodes[1].get("goals") == {2:true} and v.battle.longspring.mode == "node"), "room waits after the first region finishes"):
		return
	quitter.leave_for_reconnect()
	if not await _until(func(): return not host.session.seats[3].online, "disconnect while another region waits"):
		return
	quitter.join("127.0.0.1", port, "", true)
	if not await _until(func(): return quitter.state == "connected" and quitter.view.battle.longspring.nodes[1].goals == {2: true}, "reconnect restores region progress"):
		return
	_occupy_area(0, 1)
	_occupy_area(2, 3)
	if not await _until(func(): return _shared(func(v): return v.battle.longspring.mode == "reward"), "last region opens one settlement"):
		return
	_check(host.view.battle.modal == null and guests[1].view.battle.modal == null and owner.view.battle.modal.type == "relic", "only seat 2 has the reward choice")
	var offered: Array = owner.view.battle.modal.choices.duplicate()
	owner.send("battle_input", {"method":"choose_relic","args":{"relic_key":"outside"},"choice_revision":owner.view.choice_revision})
	await create_timer(0.25).timeout
	_check(game.modal != null and game.modal.choices == offered and game.relics.is_empty(), "invalid wire choice preserves the offer")
	for i in 12:
		if owner.view.battle.longspring.mode == "map":
			break
		var modal = owner.view.battle.modal
		var old_revision: int = owner.view.choice_revision
		var method := ""
		var args := {}
		match modal.get("type", "") if modal != null else "":
			"relic":
				method = "choose_relic"
				args.relic_key = modal.choices[0]
			"equip":
				method = "choose_equip_target"
				args.char_key = modal.fronts[0]
			"upgrade": method = "auto_assign_upgrades"
			_: break
		var submission := {"method":method,"args":args,"choice_revision":old_revision}
		owner.send("battle_input", submission)
		if method == "choose_relic":
			owner.send("battle_input", submission)
		if not await _until(func(): return owner.view.choice_revision != old_revision or owner.view.stage == "longspring_map", "reward command acknowledged"):
			return
	if not await _until(func(): return _shared(func(v): return v.stage == "longspring_map" and v.battle.longspring.nodes[1].done), "one complete marker, one return to overview"):
		return
	_check(owner.view.battle.relics.size() == 1 and host.view.battle.relics.is_empty(), "relic inventory is scoped to recipient")
	quitter.leave_for_reconnect()
	if not await _until(func(): return not host.session.seats[3].online, "reconnect after reward"):
		return
	quitter.join("127.0.0.1", port, "", true)
	if not await _until(func(): return quitter.state == "connected" and quitter.view.battle.longspring == host.view.battle.longspring, "reconnected snapshot has identical clock and nodes"):
		return
	print("LAN authoritative state sand=", game.longspring.balance, " decision=", game.longspring.decision,
		" recipient=", game.longspring.nodes[1].recipient, " seats=", host.session.scaled_seats)
	await _exercise_campaign()

func _occupy_area(region: int, seat: int) -> void:
	var game := host.session.game
	for cell in game.rooms:
		for task in cell.tasks:
			if cell.region == region and task.get("nodeGoal", false):
				var actor: Dictionary = game.team_chars(seat).filter(func(c): return c.on_field)[0]
				actor.pos = {"x": cell.x, "y": cell.y}
				game.occupy_task(actor, task.id)
				return

func _choose_rewards(final_stage: String, mode := "") -> bool:
	var until := Time.get_ticks_msec() + 12000
	var finished := func(): return _shared(func(v): return v.stage == final_stage and (mode.is_empty() or v.battle.longspring.mode == mode))
	while not finished.call() and Time.get_ticks_msec() < until:
		var slot: int = host.view.current_slot
		var active: Adapter = ([host] + guests)[slot - 1] if slot > 0 else null
		var modal = active.view.battle.modal if active != null and active.view.get("current_slot") == slot else null
		if modal == null or host.session._presentation_blocked:
			await create_timer(0.12).timeout
			continue
		var method := ""
		var args := {}
		match modal.type:
			"upgrade": method = "auto_assign_upgrades"
			"relic":
				method = "choose_relic"
				args.relic_key = modal.choices.front()
			"recruit":
				method = "choose_recruit"
				args.char_key = modal.choices.front()
			"retire", "equip":
				method = "retire_front" if modal.type == "retire" else "choose_equip_target"
				args.char_key = modal.fronts.front()
		if not method.is_empty():
			active.send("battle_input", {"method":method, "args":args, "choice_revision":active.view.choice_revision})
		await create_timer(0.3).timeout
	return _check(finished.call(), "choices reach " + final_stage + " " + mode)

func _vote_and_wait(option: int) -> bool:
	var number: int = host.session.game.longspring.decision
	_votes(option, number)
	return await _until(func(): return _shared(func(v): return v.battle.longspring.decision == number + 1), "vote resolves once")

func _exercise_campaign() -> void:
	var game := host.session.game
	while game.longspring.balance > 17:
		if not await _vote_and_wait(0):
			return
	var recruit_id := 0
	var market_id := 0
	for node in game.longspring.nodes.values():
		if recruit_id == 0 and node.template == "recruit":
			recruit_id = int(node.id)
		if market_id == 0 and node.template == "market":
			market_id = int(node.id)
	if not _check(recruit_id > 0 and market_id > 0, "seed finds both weighted encounter types"):
		return
	if not await _vote_and_wait(recruit_id):
		return
	for slot in [1, 2, 3]:
		if not await _until(func(): return _shared(func(v): return v.current_slot == slot and v.stage == "planning"), "each seat begins its own turn"):
			return
		var acting: Adapter = ([host] + guests)[slot - 1]
		acting.send("battle_input", {"method":"end_play_phase", "args":{}, "choice_revision":acting.view.choice_revision})
	if not await _until(func(): return _shared(func(v): return v.battle.longspring.balance == 16 and v.battle.longspring.pressure_stage == 0 and v.stage == "planning"), "all peers stay at patrol after a shared round spends sand"):
		return
	for slot in [1, 2, 3]:
		_occupy_area(slot - 1, slot)
	if not await _choose_rewards("longspring_map"):
		return
	_check([1, 2, 3].all(func(slot): return game.team_chars(slot).filter(func(c): return c.on_field and not game.is_summon(c)).size() == 3), "all seats use their own recruitment choice")
	print("LAN recruited 3 seats, node=", recruit_id, " sand=", game.longspring.balance, " round=", game.round)
	if not await _vote_and_wait(market_id):
		return
	var observed: Array = [[], [], []]
	var peers := [host] + guests
	for i in peers.size():
		peers[i].combat.connect(func(event: Dictionary):
			if event.kind == "kill":
				observed[i].append(event.number))
	var lead: Dictionary = game.enemies.filter(func(e): return e.region == 0 and e.spawnTag.ends_with("node_target")).front()
	var credit: Dictionary = game.team_chars(2).filter(func(c): return c.on_field).front()
	game.true_damage_enemy(lead, 999, true, credit, "counter")
	if not await _until(func(): return guests[0].view.battle.pending_upgrades.size() == 1, "guest receives immediate cross-region kill drop"):
		return
	_check(host.view.battle.pending_upgrades.is_empty() and guests[1].view.battle.pending_upgrades.is_empty()
		and game.longspring.nodes[market_id].goals == {1: true}, "kill credit and regional progress use different owners")
	guests[0].send("battle_input", {"method":"auto_assign_upgrades", "args":{}, "choice_revision":guests[0].view.choice_revision})
	if not await _until(func(): return guests[0].view.battle.pending_upgrades.is_empty(), "guest allocates drop before play resumes"):
		return
	for e in game.enemies.duplicate():
		if e.spawnTag.ends_with("node_target"):
			game.true_damage_enemy(e, 999, true, credit, "counter")
	if not await _choose_rewards("longspring_map"):
		return
	_check(observed.all(func(events): return events.size() == 3 and events == observed[0]), "every seat receives the same ordered kill events")
	print("LAN market node=", market_id, " kill events=", observed[0], " sand=", game.longspring.balance)
	while game.longspring.balance > 0:
		if not await _vote_and_wait(0):
			return
	var remaining: Array = game.longspring.nodes.values().filter(func(node): return not node.done and node.template != "market")
	if not _check(not remaining.is_empty(), "saved occupation node available at zero sand"):
		return
	if not await _vote_and_wait(int(remaining.front().id)):
		return
	for slot in [1, 2, 3]:
		_occupy_area(slot - 1, slot)
	if not await _choose_rewards("planning", "boss"):
		return
	var bosses := game.enemies.filter(func(e): return game.is_boss_target(e.uid))
	_check(bosses.size() == 3, "boss has one target per seat")
	for e in bosses:
		game.true_damage_enemy(e, 999, true, credit, "counter")
	if await _choose_rewards("over"):
		_check(await _until(func(): return _shared(func(v): return v.stage == "over" and v.won), "all clients see boss victory and completed rewards"), "final snapshots")
		print("LAN boss finished sand=", game.longspring.balance, " round=", game.round, " core=", game.core_hp)
