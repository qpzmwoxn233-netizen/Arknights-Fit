extends SceneTree
## Two ENet clients use the battle renderer. Only the upgrade cards and targets are fixtures.
const Store := preload("res://Scripts/ProfileStore.gd")
const Roster := preload("res://Scripts/CoopRules.gd").DEFAULT_ROSTER
var checks := 0
var failures := 0
var shots := ""
var screens := []
var received := [[], []]
var g: Game

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func until(ready: Callable, seconds: int) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not ready.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return ready.call()

func card(rank: int) -> Dictionary:
	return Game.make_card({"r":rank,"suit":"S"})

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	var profiles := root.get_node("Profiles")
	var old_store = profiles.store
	profiles.store = Store.new("user://once-%d.json" % OS.get_process_id())
	root.get_node("Sfx").enabled = true
	_solo_run()
	for who in ["甲", "乙"]:
		var viewport := SubViewport.new()
		viewport.name = who
		viewport.size = Vector2i(1280, 720)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var main: Control = load("res://Scenes/Main.tscn").instantiate()
		viewport.add_child(main)
		main.show_screen("coop", {"official_run":false})
		screens.append(main.current_screen)
		var index := screens.size() - 1
		main.current_screen.lan.combat.connect(func(event): received[index].append(event))
	await _two_seats()
	await _longspring_continuity()
	for screen in screens:
		screen.lan.close()
	for view in root.get_children().filter(func(n): return n is SubViewport):
		view.queue_free()
	await process_frame
	await process_frame
	profiles.store = old_store
	print("SActivationOnce: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))

func _toggle(game: Game, actor: Dictionary) -> void:
	actor.upgrade = [card(5)]
	game.refresh_char(actor)
	check(not game.active(actor, "a5"), "五点不能发动松桐 S")
	actor.upgrade = [card(6)]
	game.refresh_char(actor)
	game.refresh_char(actor)
	check(game.active(actor, "a5"), "六点实际恢复松桐 S")

func _solo_run() -> void:
	var solo := Game.new()
	solo.set_level(0, 42)
	var events := []
	solo.presentation.connect(events.append)
	solo.begin_setup(["makiri", "melan"])
	var actor: Dictionary = solo.char_by_key.makiri
	_toggle(solo, actor)
	solo.enter_challenge_domain({"width":3, "depth":2}, null)
	_toggle(solo, actor)
	solo.leave_challenge_domain()
	solo.modal = {"type":"retire", "fronts":["makiri"], "pending":"kroos"}
	solo.retire_front("makiri")
	check(not actor.on_field, "真实退场")
	solo.recruit("makiri")
	_toggle(solo, actor)
	solo.phase = "play"
	solo.pending = null
	solo.modal = null
	solo.used_tactic_types["kroos/a3"] = true
	check(solo.use_command(actor, actor.def.abilities[4]) and solo.makiri_dispatches == 1, "重新满足后仍可发动统领并消耗次数")
	var one: Array = events.filter(func(e): return e.kind == "s_activation" and e.actor.skin == "makiri")
	check(one.size() == 1 and not events.any(func(e): return e.kind == "ability_banner" and e.ability == "a5"), "跨图、重招、发动统领均无重复演出或普通横幅")
	check(events.any(func(e): return e.kind == "command" and e.ability == "a5"), "统领规则事件保留")
	solo.new_game(42)
	solo.begin_setup(["makiri", "melan"])
	_toggle(solo, solo.char_by_key.makiri)
	var two: Array = events.filter(func(e): return e.kind == "s_activation" and e.actor.skin == "makiri")
	check(two.size() == 2 and two[0].activation_id != two[1].activation_id, "同一 Game 重开后重新允许 S")

func _two_seats() -> void:
	var host = screens[0].lan
	var guest = screens[1].lan
	var port := 24000 + OS.get_process_id() % 16000
	if not check(host.host("127.0.0.1", port, "松桐联机", "甲", 2, 0) == "", "房主建房"):
		return
	guest.join("127.0.0.1", port, "乙")
	if not check(await until(func(): return guest.state == "connected", 12), "来宾进入"):
		return
	var roster: Array = Roster.duplicate()
	roster[roster.find("hibisc")] = "makiri"
	for screen in screens:
		screen.lan.send("set_roster", {"roster":roster})
	if not check(await until(func(): return host.session.seats.values().all(func(s): return s.roster_ready), 10), "两席确认带松桐的编队"):
		return
	host.send("start", {"level":1,"difficulty":"easy","seed":4})
	if not check(await until(func(): return screens.all(func(s): return is_instance_valid(s.battle)), 15), "两席进入实战"):
		return
	for screen in screens:
		var picks: Array = screen.lan.view.setup.filter(func(c): return c.key != "makiri").slice(0, 2)
		screen.lan.send("deploy", {"keys":picks.map(func(c): return c.key)})
	if not check(await until(func(): return screens.all(func(s): return s.lan.view.stage == "planning"), 15), "两席首发"):
		return
	g = host.session.game
	host.set_process(false)
	var first_activations: Array[String] = []
	for screen in screens:
		screen.battle.performance.set_process(false)
	for slot in [1, 2]:
		if slot == 2:
			host.send("battle_input", {"method":"end_play_phase","args":{},"choice_revision":host.view.choice_revision})
			host._publish()
			if not check(host.session.current_slot == 2, "依次交给来宾测试演出"): return
		var actor: Dictionary = g.team_char("makiri")
		g.recruit(actor.key)
		_toggle(g, actor)
		_toggle(g, actor)
		if g.modal != null and g.modal.type == "upgrade":
			g.auto_assign_upgrades()
		var events: Array = host.session.events.filter(func(e): return e.kind == "s_activation" and e.actor.key == actor.key)
		if not check(events.size() == 1, "每席的首次激活只有一个权威事件"):
			return
		var event: Dictionary = events.front()
		first_activations.append(event.event_id)
		check(event.credit.seat == slot and event.activation_id == "%s/%d/makiri" % [g.presentation_run_id, slot], "署名与稳定键均指向该席")
		host.session.events.insert(host.session.events.find(event) + 1, event.duplicate(true))
		host._publish()
		if not check(await until(func(): return guest._last_event >= event.number, 10), "来宾已处理同一批次"):
			return
		for index in 2:
			var screen = screens[index]
			var fx = screen.battle.performance
			var copies: Array = received[index].filter(func(e): return e.get("activation_id") == event.activation_id)
			var owner: bool = index + 1 == slot
			check(copies.size() == int(owner), "仅所属席将事件交给演出层一次")
			check(screen.battle.game.logs.filter(func(entry): return entry.get("event_id") == event.event_id).size() == 1, "同一激活战报恰有一行")
			if not owner:
				check(fx.activations.is_empty() and not fx.s_cut_in.is_active() and not fx.activation_player.playing, "队友席无 S 队列、立绘、升级音")
				print("seat=", slot, " observer=", index + 1, " event=", event.event_id, " plays=0")
				continue
			if not check(fx.activations.size() == 1, "该端队列仅一幅松桐演出"):
				return
			fx._process(0.01)
			fx._process(0.25)
			var cut = fx.s_cut_in
			check(cut.is_active() and cut.visible and cut.cue.get("skin") == "makiri" and cut.cue.credit.seat == slot, "该端实际显示该席松桐")
			check(fx.activation_player.playing and fx.activation_player.stream == root.get_node("Sfx").presentation_clip("", "s_activation"), "实际启动升级音播放器")
			if not shots.is_empty() and DisplayServer.get_name() != "headless":
				RenderingServer.force_draw(false)
				var file := "makiri-seat%d-view%d.png" % [slot, index + 1]
				check(screen.get_viewport().get_texture().get_image().save_png(shots.path_join(file)) == OK, file)
			print("seat=", slot, " observer=", index + 1, " credit=", Game.credit_text(event.credit), " event=", event.event_id, " plays=1")
			fx._process(3.0)
			fx.activation_player.stop()
			fx.receive(event)
			fx._process(0.25)
			check(not cut.is_active() and fx.activations.is_empty() and not fx.activation_player.playing, "重投不显示且不播放音效")
	host.set_process(true)
	guest.leave_for_reconnect()
	if not check(await until(func(): return not host.session.seats[2].online, 10), "来宾实际断开"):
		return
	guest.join("127.0.0.1", port, "乙", true)
	if not check(await until(func(): return guest.state == "connected" and host.session.seats[2].online, 10), "同席重连"):
		return
	for id in first_activations:
		check(guest.view.battle.logs.filter(func(l): return l.get("event_id") == id).size() == 1, "重连快照恢复双方激活战报各一行")
	_toggle(g, g.team_char("makiri", 2))
	guest.leave_for_reconnect()
	if not check(await until(func(): return not host.session.seats[2].online, 10), "来宾再次离线"):
		return
	host.session.tick_offline(Time.get_ticks_msec() + host.session.remaining_ms + 1)
	_toggle(g, g.team_char("makiri", 2))
	check(host.session.seats[2].takeover and not host.session.events.any(func(e): return e.kind == "s_activation"), "重连与接管沿用原席位记录")
	check(received[1].filter(func(e): return e.kind == "s_activation" and e.actor.skin == "makiri").size() == 1, "重连不回放历史演出")

func _longspring_continuity() -> void:
	for screen in screens:
		screen._leave()
	await process_frame
	var host = screens[0].lan
	var guest = screens[1].lan
	var port := 24000 + (OS.get_process_id() + 1) % 16000
	if not check(host.host("127.0.0.1", port, "长泉镇演出", "甲", 2, 0).is_empty(), "长泉镇演出房间"):
		return
	guest.join("127.0.0.1", port, "乙")
	if not check(await until(func(): return guest.state == "connected", 10), "长泉镇来宾连接"):
		return
	var roster: Array = Roster.duplicate()
	roster[roster.find("hibisc")] = "makiri"
	for screen in screens:
		screen.lan.send("set_roster", {"roster":roster})
	if not check(await until(func(): return host.session.seats.values().all(func(s): return s.roster_ready), 10), "演出用编队确认"):
		return
	host.send("start", {"level":Game.Longspring.ID, "difficulty":"normal", "seed":18})
	if not check(await until(func(): return guest.view.stage == "setup", 10), "长泉镇部署"):
		return
	for screen in screens:
		var picks: Array = screen.lan.view.setup.filter(func(c): return c.key != "makiri").slice(0, 2)
		screen.lan.send("deploy", {"keys":picks.map(func(c): return c.key)})
	if not check(await until(func(): return guest.view.stage == "longspring_map", 10), "部署结束，两个视口进入宏观地图"):
		return
	g = host.session.game
	var market: int = 0
	for attempt in range(16):
		var decision: int = g.longspring.decision
		host.send("longspring_vote", {"option":0, "decision":decision})
		guest.send("longspring_vote", {"option":0, "decision":decision})
		if not check(await until(func(): return guest.view.battle.longspring.decision > decision, 5), "有效探索同步新实例"):
			return
		var id := int(g.longspring.last.node)
		if g.longspring.nodes[id].template == "market":
			market = id
			break
	if not check(market > 0, "种子 18 揭示集市"):
		return
	var entry: int = g.longspring.decision
	host.send("longspring_vote", {"option":market, "decision":entry})
	guest.send("longspring_vote", {"option":market, "decision":entry})
	if not check(await until(func(): return guest.view.stage == "planning", 10), "两端进入集市战斗"):
		return
	host.set_process(false)
	var styles := [screens[0].battle.performance, screens[1].battle.performance]
	for fx in styles:
		fx.set_process(false)
	var actor: Dictionary = g.team_char("makiri", 1)
	# The reward and hit go through the real engine. Supply legal cards and damage to keep timing predictable.
	g.recruit(actor.key)
	_toggle(g, actor)
	if g.modal != null and g.modal.type == "upgrade":
		g.auto_assign_upgrades()
	g.longspring.first_ordinary = true # Isolate the standard market upgrade reward.
	var leaders: Array = g.enemies.filter(func(e): return String(e.get("spawnTag", "")).ends_with("node_target"))
	if not check(leaders.size() == 2, "集市两区各有一个领队"):
		return
	var activation := g.presentation_event_seq
	host._publish()
	if not check(await until(func(): return guest._last_event >= activation, 8), "S 开始帧同步"):
		return
	styles[0]._process(0.01)
	styles[0]._process(0.30)
	await process_frame
	var stage_age: float = styles[0].s_cut_in.age
	print("Longspring S start age=", stage_age, " sound=", styles[0].activation_player.playing,
		" guest_visible=", styles[1].s_cut_in.visible, " pending=", styles[0].activations.size())
	check(styles[0].s_cut_in.is_active() and styles[0].activation_player.playing and not styles[1].s_cut_in.is_active(), "房主正在播 S，来宾只收到战报")
	g.damage_enemy(leaders[0], 999, {"source":actor})
	host.session._sync_longspring_transition()
	host._publish()
	if not check(await until(func(): return guest.view.battle.longspring.nodes[market].get("goals", {}).size() == 1, 8), "首席达标但仍留在战斗"):
		return
	styles[0]._process(0.07)
	styles[1]._process(0.07)
	styles[1]._process(0.21)
	var guest_kill_age: float = styles[1].cut_in.age
	check(screens[0].battle.modal_layer.visible and not styles[0].s_cut_in.visible and styles[0].s_cut_in.age == stage_age,
		"即时升级弹窗暂停原 S 帧并接收输入")
	await _check_snapshot(screens[0], "market-host-upgrade")
	var session = host.session
	if not _allocate_market_upgrades(session):
		return
	var kroos: Dictionary = g.team_char("kroos", 1)
	if not kroos.on_field:
		g.recruit(kroos.key)
	kroos.upgrade = [card(1), card(1), card(6), card(6)]
	g.refresh_char(kroos)
	g.damage_enemy(leaders[1], 999, {"source":actor})
	session._sync_longspring_transition()
	if not _allocate_market_upgrades(session):
		return
	var last_kill: Array = session.events.filter(func(e): return e.kind == "kill" and e.target.uid == leaders[1].uid)
	if not check(session.stage == "longspring_map" and last_kill.size() == 1, "最后一杀及宏观状态同批投递"):
		return
	host._publish()
	if not check(await until(func(): return guest.view.stage == "longspring_map" and guest._last_event >= last_kill[0].number, 10), "来宾接收同批事件和状态"):
		return
	for index in 2:
		var screen = screens[index]
		var fx = styles[index]
		var macro: Control = screen.battle._longspring_map
		check(macro.visible and fx.canvas.effects.is_empty() and not screen.battle.modal_layer.visible,
			"两端清除战场坐标效果并显示宏观地图")
		check(screen._turn_bar.get_parent() == macro.timer_dock and fx.cut_in.get_index() > macro.get_index()
			and fx.cut_in.get_index() < screen.battle.modal_layer.get_index(), "宏观操作栏与演出、弹窗的叠层顺序")
		fx._process(0.01)
		if index == 0:
			check(fx.s_cut_in.visible and fx.s_cut_in.age == stage_age and not fx.activation_player.playing,
				"房主从宏观原帧继续 S，短音不重播")
			check(fx.activations.size() == 1 and fx.activations[0].skin == "kroos" and fx.activations[0].number < last_kill[0].number,
				"同批送达的克洛丝 S 排在最终击杀之前")
			await _check_snapshot(screen, "market-host-map-s")
		else:
			check(not fx.s_cut_in.is_active() and fx.activations.is_empty() and fx.cut_in.cue.get("credit", {}).get("seat") == 1
				and is_equal_approx(fx.cut_in.age, guest_kill_age + 0.01), "来宾无他席 S，已播的击杀从原帧继续并署房主席")
			await _check_snapshot(screen, "market-guest-map-kill")
		var started_kroos := false
		for i in range(100):
			if fx.cut_in.cue.get("number") == last_kill[0].number:
				break
			fx._process(0.10)
			if fx.s_cut_in.cue.get("skin") == "kroos":
				started_kroos = true
		check(started_kroos == (index == 0), "同批 S 仅在房主席位开播，最终击杀随后播放")
		print("Longspring map view=", index + 1, " kill=", fx.cut_in.cue.get("number"), " expected=", last_kill[0].number,
			" duration=", fx.cut_in.duration, " board=", screen.battle.game.presentation_board)
		check(fx.cut_in.cue.get("number") == last_kill[0].number and is_equal_approx(fx.cut_in.duration, 3.0),
			"两端后续播放与宏观同批的最终击杀卡")
		fx._process(0.2)
		await _check_snapshot(screen, "market-view%d-final-kill" % (index + 1))
		for down in [true, false]:
			var press := InputEventMouseButton.new()
			press.position = macro._balance.get_global_rect().get_center()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = down
			screen.get_viewport().push_input(press, true)
		check(screen.battle.map_info_layer.visible, "演出期间仍可查敌情")
		screen.battle._close_map_info()
	var remaining: Array = g.longspring.nodes.values().filter(func(node): return not node.done)
	if not remaining.is_empty():
		var request := {"option":int(remaining.front().id), "decision":int(g.longspring.decision)}
		host.send("longspring_vote", request)
		guest.send("longspring_vote", request)
		host.set_process(true)
		if not check(await until(func(): return guest.view.stage == "planning", 10), "继续进入新节点"):
			return
		for fx in styles:
			check(fx.kills.is_empty() and fx.cut_in.cue.is_empty() and fx.activations.is_empty() and not fx.s_cut_in.is_active(),
				"新节点清理过期演出队列与画面")

func _allocate_market_upgrades(session) -> bool:
	for i in 5:
		var view: Dictionary = session.view(session.current_slot)
		if view.battle.pending_upgrades.is_empty():
			return true
		var result: String = session._handle_request(session.current_slot, {
			"op":"battle_input", "method":"auto_assign_upgrades", "turn_id":view.turn_id,
			"choice_revision":view.choice_revision, "args":{"card_id":view.battle.pending_upgrades[0].card.id}})
		if not check(result.is_empty(), "正常升级分配协议结算即时或节点奖励"):
			return false
	return check(false, "升级队列全部清空")

func _check_snapshot(screen: Control, name_: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(screen.get_viewport().get_texture().get_image().save_png(shots.path_join(name_ + ".png")) == OK, name_)
