extends SceneTree
## Two independent ENet processes: host|guest IPv4 port level seats [clock].
const Adapter := preload("res://Scripts/CoopLan.gd")
const Rules := preload("res://Scripts/CoopRules.gd")
var lan: Adapter
var host := false
var capacity := 2
var clock_case := false
var errors := 0
var address: String
var port: int
var level: int

func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, label: String) -> bool:
	if not ok:
		errors += 1
		printerr("FAIL ", label, " stage=", lan.view.get("stage"), " turn=", lan.view.get("turn_id"), " seat=", lan.view.get("current_slot"))
		quit(1)
	return ok

func until(condition: Callable, label: String, seconds := 25) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return require(false, label)
		await create_timer(0.04).timeout
	return true

func send(method: String, args := {}) -> void:
	lan.send("battle_input", {"method":method, "args":args, "choice_revision":lan.view.choice_revision})

func on_turn(r: int, seat: int) -> bool:
	return lan.view.get("stage") == "planning" and lan.view.get("round") == r and lan.view.get("current_slot") == seat

func wait_pending(kind: String) -> bool:
	return await until(func(): return lan.view.battle.pending != null and lan.view.battle.pending.type == kind, kind)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("Expected host|guest IPv4 port [level] [seats] [clock]")
		quit(2)
		return
	host = args[0] == "host"
	address = args[1]
	port = int(args[2])
	level = int(args[3]) if args.size() >= 4 else 1
	capacity = int(args[4]) if args.size() >= 5 else 2
	clock_case = "clock" in args
	lan = Adapter.new()
	lan.name = "PersonalTurnPeer"
	root.add_child(lan)
	var notices: Array[String] = []
	lan.notice.connect(func(s):
		notices.append(s)
		print("NOTICE ", s))
	var error := lan.host(address, port, "个人回合", "房主", capacity, capacity - 2) if host else lan.join(address, port, "来宾")
	if not require(error.is_empty() and lan.protocol == Adapter.Session.VERSION, "open current-protocol ENet room " + error): return
	if not await until(func(): return lan.view.get("stage") == "lobby", "lobby"): return
	var roster := Rules.DEFAULT_ROSTER.duplicate()
	var unlocked := []
	if capacity == 2:
		# The action/clock cases use the original seed-3 deployment and hand.
		roster = preload("res://Tests/CognitionFixture.gd").HISTORICAL_ROSTER.duplicate()
		unlocked = ["platinum", "wayfarer"]
	if not host:
		roster[0] = "chen"
		lan.send("set_roster", {"roster":roster, "cognition_unlocked":unlocked})
		if not await until(func(): return notices.any(func(s): return s.contains("尚未解锁")), "host rejects a locked operator"): return
		unlocked.append("chen")
	lan.send("set_roster", {"roster":roster, "cognition_unlocked":unlocked})
	if host:
		if not await until(func(): return lan.view.seats.size() == capacity and lan.view.seats.values().all(func(s): return s.roster_ready), "all rosters"): return
		lan.send("start", {"level":level, "difficulty":"easy", "seed":3})
	if not await until(func(): return lan.view.get("stage") == "setup" and not lan.view.get("setup", []).is_empty(), "deployment"): return
	var offered: Array = lan.view.setup.map(func(c): return c.key)
	var picks := offered.slice(0, 2)
	if "platinum" in offered:
		var others: Array = lan.view.battle.chars.filter(func(c): return c.seat == lan.slot and c.def_key in offered and c.def.suit != "S")
		if not others.is_empty(): picks = ["platinum", others[0].def_key]
	lan.send("deploy", {"keys":picks})
	if not await until(func(): return on_turn(1, 1), "first turn begins"): return
	if not require(lan.view.hand == lan.view.battle.hand and lan.view.hand.size() == 4, "four private opening cards"): return
	if not require(not lan.view.has("queue") and not lan.view.battle.has("queue"), "action queue removed"): return
	print("OPEN seat=",lan.slot," ids=",lan.view.hand.map(func(c): return c.id)," public_draws=",lan.view.get("round_draws"))
	if host:
		for viewer in lan.session.seats:
			var snap := lan.session.view(viewer)
			for seat in lan.session.seats:
				if seat == viewer: continue
				for card in lan.session.view(seat).hand:
					if not require(not var_to_str(snap).contains(var_to_str(card)), "unplayed foreign card visible in snapshot"): return
		# Let the guest observe the opening before handing over.
		await create_timer(1.0).timeout
	if not await until(func(): return on_turn(1, lan.slot), "personal turn"): return
	if capacity == 2:
		if not await play_one(): return
	if not clock_case or host:
		send("end_play_phase")
	if not await until(func(): return on_turn(2, 1), "round two", 65): return
	if not require(lan.view.enemy_round_id == 1 and (not host or lan.session.enemy_rounds == 1), "one enemy phase"): return
	print("ROUND 2 seat=",lan.slot," ids=",lan.view.hand.map(func(c): return c.id)," public_draws=",lan.view.get("round_draws"))
	if host: await create_timer(1.0).timeout
	if not await until(func(): return on_turn(2, lan.slot), "second own turn"): return
	send("end_play_phase")
	if not await until(func(): return on_turn(3, 1), "two complete rounds", 55): return
	if not require(lan.view.enemy_round_id == 2 and (not host or lan.session.enemy_rounds == 2), "one enemy phase per round"): return
	print("PERSONAL TURN ENET PASS role=",args[0]," seats=",capacity," pid=",OS.get_process_id()," round=",lan.view.round," turn=",lan.view.turn_id," clock=",clock_case)
	if host: await create_timer(1.0).timeout
	lan.close()
	quit()

func play_one() -> bool:
	var top: Dictionary = lan.view.top
	var cards: Array = lan.view.hand.filter(func(c): return c.suit == "S" and (c.suit == top.suit or c.rank == top.rank))
	if not require(not cards.is_empty(), "deterministic spade playable"): return false
	var card: Dictionary = cards[0]
	send("play_card", {"card_id":card.id})
	if not await wait_pending("action"): return false
	if not require(lan.view.hand.size() == 3 and lan.view.top.id == card.id, "only one physical card spent"): return false
	if host or not clock_case:
		send("do_action", {"kind":"skip"})
		return await until(func(): return lan.view.battle.pending == null, "dispatch resolves")
	send("do_action", {"kind":"move"})
	if not await wait_pending("moveTarget"): return false
	if not await until(func(): return lan.view.remaining_ms <= 7100, "seven seconds remain"): return false
	lan.report_presentation(true)
	if not await until(func(): return not lan.view.timer_running, "guest report pauses authoritative clock"): return false
	var held: int = lan.view.remaining_ms
	await create_timer(2.3).timeout
	if not require(held == lan.view.remaining_ms and held > 6000, "guest still blocked after host is clear"): return false
	lan.report_presentation(false)
	if not await until(func(): return lan.view.timer_running, "clock resumed"): return false
	print("GUEST PAUSE held_ms=",held," resumed_ms=",lan.view.remaining_ms)
	var target: Dictionary = lan.view.battle.pending.targets[0]
	send("choose_move_target", {"y":target.y, "x":target.x})
	if not await until(func(): return lan.view.remaining_ms >= 19000 and lan.view.battle.pending == null, "legal target resets clock"): return false
	if not await until(func(): return lan.view.remaining_ms < 6500, "consume before disconnect"): return false
	var left: int = lan.view.remaining_ms
	var token := lan.resume_key
	lan.leave_for_reconnect()
	await create_timer(float(left) / 1000.0 + 0.6).timeout
	if not require(lan.resume_key == token and lan.join(address,port,"来宾",true).is_empty(), "rejoin old seat"): return false
	if not await until(func(): return lan.state == "connected" and lan.view.get("can_stop_auto", false), "can reclaim persistent automation"): return false
	lan.send("stop_auto")
	if not await until(func(): return not lan.view.can_stop_auto, "reclaimed"): return false
	print("RECLAIM slot=",lan.slot," left_ms_at_disconnect=",left," round=",lan.view.round," turn=",lan.view.turn_id)
	if on_turn(1,2):
		# AI may have opened another choice. Complete that single accepted card.
		for i in 5:
			var p = lan.view.battle.pending
			if p == null: break
			if p.type == "action": send("do_action", {"kind":"skip"})
			elif p.type == "moveTarget": send("choose_move_target",p.targets[0])
			elif p.type == "attackTarget": send("choose_attack_target", {"uid":p.targets[0].uid})
			else: send("cancel")
			var rev: int = lan.view.choice_revision
			if not await until(func(): return lan.view.choice_revision != rev or not on_turn(1,2), "finish returned selection"): return false
		if on_turn(1,2): send("end_play_phase")
	return true
