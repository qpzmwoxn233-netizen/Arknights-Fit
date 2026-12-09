extends "res://Tests/CoopOwnershipIntegrationTest.gd"
## Two processes, same UDP port: -- host|guest PORT reconnect|takeover.

var lan: Lan

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] not in ["host", "guest"] or not Lan.valid_port(args[1]) or args[2] not in ["reconnect", "takeover"]:
		printerr("Expected host|guest PORT reconnect|takeover")
		quit(2)
		return
	scenario = "ENet/%s/%s" % [args[0], args[2]]
	lan = Lan.new()
	lan.name = "OwnershipPeer"
	root.add_child(lan)
	lan.notice.connect(func(message): print("NOTICE ", message))
	var port := int(args[1])
	var takeover := args[2] == "takeover"
	var error := lan.host("127.0.0.1", port, "奖励回归", "房主", 2, 0) if args[0] == "host" else lan.join("127.0.0.1", port, "来宾")
	print("OPEN ", scenario, " port=", port, " state=", lan.state)
	if check(error.is_empty() and lan.protocol == Adapter.Session.VERSION, "open current-protocol room " + error):
		if args[0] == "host":
			await host_case(takeover)
		else:
			await guest_case(port, takeover)
	check(completed_cases == 1, "reached final wire assertions")
	lan.close()
	print(scenario, " pid=", OS.get_process_id(), " checks=", checks, " failures=", failures)
	quit(int(failures > 0))

func host_case(takeover: bool) -> void:
	if not await wait_until(func(): return lan.session.seats.has(2), "guest seated", 20000):
		printerr("Host peers=", lan._api.get_peers(), " waiting=", lan._waiting.keys(), " seats=", lan.session.seats.keys())
		return
	# Drive the host clock and one AI decision explicitly at the disconnect breakpoint.
	# RPC delivery and peer removal/rejoin still run through SceneMultiplayer.
	lan.set_process(false)
	var s := start_session(lan.session, 1, SEED)
	if s == null:
		return
	s.game.enemies.clear()
	prepare_cards(s)
	var site := find_task(s, 2)
	if site.is_empty() or not end_turn(s, 1) or contribute(s, 2, site).is_empty() or not end_turn(s, 2):
		return
	if not next_round(s, 2) or contribute(s, 1, site).is_empty():
		return
	var rewards := reward_cards(s, [1, 2], 4)
	assign_all(s, 1)
	skip_remaining(s, 1)
	var target: Dictionary = s.game.spawn_enemy("soldier", site.pos, true, "", true)
	target.hp = 1
	if not play_card(s, 1, 2) or not submit(s, 1, "do_action", {"kind":"attack"}) or not submit(s, 1, "choose_attack_target", {"enemy_uid":target.uid}):
		return
	if not check(s.stage == "settlement" and s.current_slot == 2 and pending_ids(s, 2) == rewards[2]
		and pending_ids(s, 1).is_empty(), "deferred guest award opens after host victory"):
		return
	var old_peer: int = lan._peer_slots.find_key(2)
	var hand := card_ids(s.hands[2])
	var deck := card_ids(s.game.upg_deck)
	var interrupted := false
	var deadline := Time.get_ticks_msec() + 15000
	lan._publish(true)
	while s.stage != "over" and Time.get_ticks_msec() < deadline:
		if not s.seats[2].online and not interrupted:
			interrupted = true
			if not check(not lan._peer_slots.has(old_peer) and pending_ids(s, 2) == rewards[2].slice(2), "disconnect after two assignments"):
				return
			var stale := packet(s, "assign_upgrade", {"char_key":front(s, 2)[0].key})
			stale.merge({"slot":2, "nonce":lan.nonce})
			lan._dispatch(old_peer, stale)
			check(pending_ids(s, 2) == rewards[2].slice(2), "removed peer cannot consume the third reward")
			if takeover:
				check(s.tick_offline(Time.get_ticks_msec() + s.remaining_ms), "remaining host time expires")
				s.advance()
				check(pending_ids(s, 2) == rewards[2].slice(3), "AI assigns only the third physical card")
		if lan._dirty:
			lan._dirty = false
			lan._publish()
		await process_frame
	if not check(interrupted and s.stage == "over" and s.enemy_rounds == 1 and s.game.round == 2,
		"reconnected guest finishes settlement on original board"):
		return
	verify_allocations(s, rewards)
	check(card_ids(s.hands[2]) == hand and card_ids(s.game.upg_deck) == deck, "no redeal or duplicate upgrade draw")
	note({"guest_award":rewards[2], "old_peer":old_peer, "new_peer":lan._peer_slots.find_key(2), "enemy_rounds":s.enemy_rounds})
	lan._publish(true)
	if await wait_until(func(): return not s.seats[2].online, "guest received terminal snapshot and closed"):
		completed_cases += 1

func wire_ids() -> Array:
	var entries: Array = lan.view.get("battle", {}).get("pending_upgrades", [])
	return entries.map(func(entry): return entry.card.id)

func guest_case(port: int, takeover: bool) -> void:
	if not await wait_until(func(): return lan.state == "connected" and lan.slot == 2 and wire_ids().size() == 4, "four private rewards over ENet", 20000):
		printerr("Guest state=", lan.state, " stage=", lan.view.get("stage"))
		return
	var award := wire_ids()
	var hand := card_ids(lan.view.hand)
	var turn: int = lan.view.turn_id
	var target: Dictionary = lan.view.battle.chars.filter(func(c): return c.on_field and c.seat == 2)[0]
	var second := {}
	var old_peer := lan.peer.get_unique_id()
	for i in 2:
		second = {"op":"battle_input", "method":"assign_upgrade", "args":{"char_key":target.key},
			"action_id":"wire-assign-%d" % i, "mode":"coop", "version":6, "slot":2, "nonce":lan.nonce,
			"turn_id":turn, "round_id":lan.view.round, "choice_revision":lan.view.choice_revision}
		lan._intent.rpc_id(1, var_to_bytes(second))
		if not await wait_until(func(): return wire_ids() == award.slice(i + 1), "guest receives exact award suffix"):
			return
	lan.leave_for_reconnect()
	await create_timer(0.7).timeout
	if not check(lan.join("127.0.0.1", port, "来宾", true).is_empty(), "use original resume credential"):
		return
	if not await wait_until(func(): return lan.state == "connected" and lan.slot == 2, "recover original guest seat"):
		return
	var suffix := award.slice(3 if takeover else 2)
	if not check(lan.peer.get_unique_id() != old_peer and lan.view.stage == "settlement" and lan.view.current_slot == 2
		and lan.view.turn_id == turn and card_ids(lan.view.hand) == hand and wire_ids() == suffix
		and lan.view.can_stop_auto == takeover and lan.view.timer_running != takeover, "resume the exact turn, hand and reward choice"):
		return
	if takeover:
		check(lan.view.auto_id > 0, "resume snapshot contains this takeover id")
		lan.send("stop_auto")
		if not await wait_until(func(): return not lan.view.can_stop_auto and lan.view.timer_running, "guest stops this takeover"):
			return
	# A fresh stale request on the same reliable channel is a delivery barrier for the retry.
	var notices := []
	lan.notice.connect(func(msg): notices.append(msg))
	lan._intent.rpc_id(1, var_to_bytes(second))
	var stale := second.duplicate(true)
	stale.action_id = "wire-stale"
	lan._intent.rpc_id(1, var_to_bytes(stale))
	if not await wait_until(func(): return not notices.is_empty(), "host rejects stale revision"):
		return
	check(notices.size() == 1 and notices[0].contains("选择已更新") and wire_ids() == suffix, "retry accepted once; stale packet leaves suffix intact")
	for i in suffix.size():
		lan.send("battle_input", {"method":"assign_upgrade", "args":{"char_key":target.key}, "choice_revision":lan.view.choice_revision})
		if not await wait_until(func(): return wire_ids() == suffix.slice(i + 1), "resumed assignment consumes one card"):
			return
	check(lan.view.stage == "over" and lan.view.current_slot == 0 and not lan.view.timer_running, "terminal snapshot received")
	note({"guest_award":award, "resumed_suffix":suffix, "turn_id":turn, "stage":lan.view.stage})
	completed_cases += 1
