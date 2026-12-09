extends SceneTree
## Godot 4.5 desktop. Use --clipboard for a native clipboard run on an idle desktop.
const Store := preload("res://Scripts/ProfileStore.gd")
const SLayout := preload("res://Tests/SAbilityLayoutProbe.gd")
const Roster := preload("res://Tests/CognitionFixture.gd").HISTORICAL_ROSTER
const CJK := "一二三四五六七八九十一二三四五六七八九十"
const MIXED := "[b]0123456789混合长名博士乙"
var host_name := CJK
var guest_name := MIXED
var checks := 0
var failures := 0
var shots := ""
var screens := []
var receivers := []
var received := [[], [], []]
var g: Game
var session

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)
	return ok

func until(condition: Callable, seconds := 40.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return false

func make_window(dimensions: Vector2i) -> Control:
	var view := SubViewport.new()
	view.size = dimensions
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	view.add_child(main)
	return main

func paste(line: LineEdit, value: String) -> void:
	if not "--clipboard" in OS.get_cmdline_user_args():
		line.clear()
		line.insert_text_at_caret(value)
		return
	await create_timer(0.25).timeout
	var previous := DisplayServer.clipboard_get()
	DisplayServer.clipboard_set(value)
	await create_timer(0.25).timeout
	line.clear()
	line.menu_option(LineEdit.MENU_PASTE)
	await create_timer(0.25).timeout
	DisplayServer.clipboard_set(previous)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--cjk-guest":
			host_name = MIXED
			guest_name = CJK
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	var settings := root.get_node("Settings")
	var profiles := root.get_node("Profiles")
	var old_store = profiles.store
	var old_path: String = settings.config_path
	profiles.store = Store.new("user://credits-%d.json" % OS.get_process_id())
	settings.config_path = "user://credits-%d.cfg" % OS.get_process_id()
	settings.reload()
	settings.set_value("font_scale", 150)
	var main := make_window(Vector2i(960, 540))
	main.show_screen("profiles")
	var form: LineEdit = main.current_screen.form
	await paste(form, host_name + "溢")
	check(form.max_length == 20 and form.text == host_name, "档案粘贴只保留前20个字符")
	main.current_screen.find_child("CreateProfile", true, false).pressed.emit()
	var id: String = profiles.store.active_id()
	check(profiles.store.profile(id).get("nick") == host_name, "档案创建回显")
	for invalid in ["", "　 ", "ab\u0085c", "a\u202eb", host_name + "溢"]:
		check(not profiles.store.rename_profile(id, invalid).ok and Store.player_name(invalid).is_empty(), "账号与席位拒绝越界或不可显示的输入")
	check(Store.player_name("　甲 乙　") == "甲 乙" and MIXED.length() == 20, "修剪首尾留白，保留内部空格，混合名20字")
	main.show_screen("battle", {"level":2, "demo":true})
	var solo: Game = main.current_screen.game
	profiles.store.rename_profile(id, "另一个昵称")
	var solo_events := []
	solo.presentation.connect(solo_events.append)
	var solo_actor: Dictionary = solo.char_by_key.melan
	solo_actor.upgrade = []
	solo.refresh_char(solo_actor)
	solo_actor.upgrade = [card(1), card(2)]
	solo.refresh_char(solo_actor)
	strike(solo, solo_actor)
	for kind in ["ability_banner", "s_activation", "kill"]:
		var match_events := solo_events.filter(func(e): return e.kind == kind)
		check(not match_events.is_empty() and Game.credit_text(match_events.back().credit) == host_name, "单人本局账号 "+kind)
	profiles.store.rename_profile(id, host_name)
	for window in [main, make_window(Vector2i(1366, 768)), make_window(Vector2i(960, 540))]:
		window.show_screen("coop", {"official_run":false})
		var screen = window.current_screen
		var index := screens.size()
		screens.append(screen)
		screen.lan.combat.connect(func(event): received[index].append(event))
	await network()
	for screen in screens:
		screen.lan.close()
	for view in root.get_children().filter(func(n): return n is SubViewport):
		view.queue_free()
	var music: AudioStreamPlayer = root.get_node("Music").player
	music.stop()
	music.stream = null
	root.get_node("Sfx").clear_operator_voice_queue()
	await process_frame
	await process_frame
	profiles.store = old_store
	settings.config_path = old_path
	settings.reload()
	print("PresentationCredits: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)

func card(rank: int) -> Dictionary:
	return Game.make_card({"r": rank, "suit": "S"})

func strike(game: Game, actor: Dictionary) -> void:
	var enemy: Dictionary = game.spawn_enemy("slug", actor.pos)
	enemy.hp = 1
	game.perform_attack(actor, enemy)

func network() -> void:
	var host = screens[0]
	var guest = screens[1]
	var observer = screens[2]
	var port := 28000 + OS.get_process_id() % 17000
	check(host.player.text == host_name and host.player.max_length == 20 and host.room.max_length == 24, "档案带入大厅，房间名单独限长")
	await paste(guest.player, guest_name + "溢")
	check(guest.player.text == guest_name, "LAN 输入框粘贴长昵称")
	if not check(host.lan.host("127.0.0.1", port, "署名验收", host_name, 4, 1) == "", "主机监听"):
		return
	guest.lan.join("127.0.0.1", port, guest_name)
	# Override the client's outgoing hello to exercise the authority's validation independently of its GUI.
	guest.lan._player_label = guest_name + "溢"
	if not check(await until(func(): return guest.lan.state == "disconnected"), "超长 hello 被主持端拒绝"):
		return
	check(host.lan.session.seats.size() == 2 and guest.status.text == Store.NICK_ERROR, "拒绝原因回显且无幽灵席")
	guest.lan.close()
	guest.lan.join("127.0.0.1", port, guest_name)
	if not check(await until(func(): return guest.lan.state == "connected"), "二席 ENet 连接"):
		return
	observer.lan.join("127.0.0.1", port, "观察席")
	if not check(await until(func(): return observer.lan.state == "connected"), "三席 ENet 连接"):
		return
	session = host.lan.session
	for screen in screens:
		screen.lan.send("set_roster", {"roster":Roster})
	if not check(await until(func(): return session.seats.values().all(func(s): return s.roster_ready)), "真人三席与开局AI就绪"):
		return
	host.lan.send("start", {"level":1, "difficulty":"easy", "seed":3})
	if not check(await until(func(): return screens.all(func(s): return is_instance_valid(s.battle))), "各席实际战斗视图"):
		return
	for screen in screens:
		screen.lan.send("deploy", {"keys":screen.lan.view.setup.slice(0,2).map(func(c): return c.key)})
	if not check(await until(func(): return screens.all(func(s): return s.lan.view.stage == "planning")), "各席独立首发"):
		print("deployment: ", session.stage, " seats=", session.seats, " peers=", screens.map(func(s): return [s.lan.view.stage,s.status.text]))
		return
	g = session.game
	host.lan.set_process(false) # The test publishes each real batch at an explicit boundary.
	for screen in screens:
		screen.battle.performance.set_process(false)
	receivers = [0, 1]
	for slot in [1, 2]:
		if slot == 2:
			host.lan.send("battle_input", {"method":"end_play_phase","args":{},"choice_revision":host.lan.view.choice_revision})
			host.lan._publish()
			if not check(session.current_slot == 2, "房主交棒给第二席"): return
		var actor: Dictionary = g.team_char("platinum")
		if not actor.on_field:
			g.recruit(actor.key)
		await sequence(actor, "%d号席 · %s" % [slot, session.seats[slot].name], "")
	var ai_actor: Dictionary = g.team_char("platinum", 4)
	if not ai_actor.on_field:
		g.set_coop_team(4)
		g.recruit(ai_actor.key)
	g.on_ability_activated(ai_actor, ai_actor.def.abilities[0])
	check(session.events.back().credit.ai and Game.credit_text(session.events.back().credit) == "4号席 · AI-1", "开局 AI 名称")
	host.lan._publish()
	g.set_coop_team(2)
	var actor: Dictionary = g.team_char("wayfarer")
	if not actor.on_field:
		g.recruit(actor.key)
	g.on_ability_activated(actor, actor.def.abilities[0])
	var prior: Dictionary = session.events.back()
	strike(g, actor)
	var prior_kill: Dictionary = session.events.filter(func(e): return e.kind == "kill").back()
	actor.upgrade = [card(6), card(6), card(6)]
	g.refresh_char(actor)
	var prior_s: Dictionary = session.events.filter(func(e): return e.kind == "s_activation" and e.actor.key == actor.key).back()
	guest.lan.leave_for_reconnect()
	if not check(await until(func(): return not session.seats[2].online), "ENet 实际断开"):
		return
	check(session.tick_offline(Time.get_ticks_msec() + session.remaining_ms + 1) and session.seats[2].takeover, "当前席沿用剩余时间，归零后托管")
	host.lan._publish()
	receivers = [0, 2]
	for old in [prior, prior_kill, prior_s]:
		check(not old.credit.ai and Game.credit_text(old.credit) == "2号席 · " + guest_name, "收包前已排队的真人署名冻结 " + old.kind)
		for receiver in receivers:
			check(await until(func(): return screens[receiver].lan._last_event >= old.number), "接管后同批已处理")
			check(received[receiver].has(old) == (old.kind == "kill"), "接管前积压事件按原席过滤，保留公共击杀 " + old.kind)
	print("timeout batch before takeover delivered afterwards: ", [prior.event_id, prior_kill.event_id, prior_s.event_id])
	await sequence(actor, "2号席 · " + guest_name + "（AI接管）", "takeover-cjk" if guest_name == CJK else "takeover", true)
	await summons_and_groups()

func sequence(actor: Dictionary, expected: String, prefix: String, seen_before := false) -> void:
	# Isolate a fresh ordinary activation, a real attack and the S CD on the same instance.
	actor.upgrade = []
	actor._active = {}
	g.refresh_char(actor)
	actor.upgrade = [card(1)]
	g.refresh_char(actor)
	if not session.events.any(func(e): return e.kind == "ability_banner" and e.actor.key == actor.key):
		g.on_ability_activated(actor, actor.def.abilities[0])
	await verify_cue("ability_banner", actor, expected, prefix)
	strike(g, actor)
	await verify_cue("kill", actor, expected, prefix)
	var rank := 6 if actor.def_key == "wayfarer" else 3
	actor.upgrade = [card(rank), card(rank), card(rank)]
	if actor.def_key == "platinum":
		actor.upgrade.append(card(rank))
		actor.upgrade.append(card(rank + 1))
	g.refresh_char(actor)
	if seen_before:
		check(g.active(actor, "a5") and not session.events.any(func(e): return e.kind == "s_activation" and e.actor.key == actor.key), "AI 接管同席旅骨再次满足 CD 时不重播")
	else:
		await verify_cue("s_activation", actor, expected, prefix)

func verify_cue(kind: String, actor: Dictionary, expected: String, prefix: String) -> void:
	if g.modal != null and g.modal.type == "upgrade":
		g.auto_assign_upgrades()
	var batch: Array = session.events.filter(func(e): return e.kind == kind and e.actor.key == actor.key)
	if not check(not batch.is_empty(), "权威事件 " + actor.key + " " + kind):
		return
	var event: Dictionary = batch.back()
	check(Game.credit_text(event.credit) == expected and event.credit.seat == actor.seat and event.credit.instance == actor.key, "冻结的真实角色和控制者")
	session.events.insert(session.events.find(event) + 1, event.duplicate(true))
	screens[0].lan._publish()
	var shown := {}
	var deadline := Time.get_ticks_msec() + 40000
	while shown.size() < receivers.size() and Time.get_ticks_msec() < deadline:
		await process_frame
		for receiver in receivers:
			if shown.has(receiver):
				continue
			var screen = screens[receiver]
			if screen.lan._last_event < event.number:
				continue
			if kind != "kill" and screen.lan.slot != actor.seat:
				check(not received[receiver].has(event), "队友激活不会进入 UI 队列")
				check(screen.battle.game.logs.filter(func(l): return l.get("event_id") == event.event_id).size() == 1, "快照只留一行对应激活")
				shown[receiver] = false
				continue
			screen.battle.performance._process(0.15)
			if not displayed(screen, kind, actor, expected):
				var tw = screen.battle._ability_tween
				if tw != null and tw.is_valid() and tw.is_running():
					tw.custom_step(0.25)
				continue
			shown[receiver] = true
			print("view=", receiver, " event=", event.event_id, " kind=", kind, " actor=", actor.key, " credit=", expected)
			if DisplayServer.get_name() != "headless" and (kind == "s_activation" or (prefix != "" and receiver == receivers.front())):
				RenderingServer.force_draw(false)
				measure(screen, kind, expected)
				var file := ""
				if prefix != "" and receiver == receivers.front():
					file = prefix + "-" + kind + ".png"
				elif prefix == "" and kind == "s_activation":
					file = "platinum-seat%d-view%d-%s.png" % [actor.seat, receiver, "cjk" if guest_name == CJK else "mixed"]
				if not shots.is_empty() and not file.is_empty():
					var img: Image = screen.get_viewport().get_texture().get_image()
					check(img.save_png(shots.path_join(file)) == OK, "渲染截图 " + file)
	for receiver in receivers:
		var copies: Array = received[receiver].filter(func(e): return e.event_id == event.event_id)
		var visible_here: bool = kind == "kill" or screens[receiver].lan.slot == actor.seat
		check(copies.size() == int(visible_here) and (copies.is_empty() or copies[0] == event), "重复投递按接收席去重")
		check(shown.has(receiver) and shown[receiver] == visible_here, "%d端实际画面 %s %s" % [receiver, kind, expected])

func displayed(screen, kind: String, actor: Dictionary, expected: String) -> bool:
	var fx = screen.battle.performance
	if kind == "ability_banner":
		var label: Label = screen.battle.banner_layer.find_child("AbilityCredit", true, false)
		return is_instance_valid(label) and label.is_visible_in_tree() and label.text == expected and label.get_parent().get_child(1).text.begins_with(actor.def.name) and label.get_parent().get_parent().modulate.a >= 0.95 and not screen.battle._ability_paused_for_cut_in
	var cut = fx.cut_in if kind == "kill" else fx.s_cut_in
	return cut.is_visible_in_tree() and cut.cue.get("skin") == actor.def_key and Game.credit_text(cut.cue.get("credit", {})) == expected and cut.age >= 0.18

func measure(screen, kind: String, expected: String) -> void:
	var fx = screen.battle.performance
	if kind == "ability_banner":
		var label: Label = screen.battle.banner_layer.find_child("AbilityCredit", true, false)
		check(label.text == expected and label.get_theme_font_size("font_size") == 36 and label.get_viewport_rect().encloses(label.get_global_rect()) and label.size.y >= label.get_line_height() * label.get_line_count(), "普通署名实际行高/视口")
		print("banner rect=", label.get_global_rect(), " lines=", label.get_line_count())
		return
	var cut = fx.cut_in if kind == "kill" else fx.s_cut_in
	if kind == "s_activation":
		var layout := SLayout.inspect(cut, cut.cue.name, cut.cue.unit, expected, 150)
		check(layout.errors.is_empty(), "S 演出四行与底部唯一署名 " + str(layout.errors))
		print("S credit layout ", JSON.stringify(layout))
		return
	var box: Rect2 = cut.card_rect(cut.cue)
	var origin: Vector2 = box.position + Vector2(24,12)
	var layout = cut.text_layout
	check(layout.rows.back().text == expected and layout.rows.back().px == 36, "完整署名实际字号")
	for row in layout.rows:
		var p: TextParagraph = row.paragraph
		var y := 0.0
		for i in p.get_line_count():
			var bounds := Rect2(origin + Vector2(0, row.y + y), p.get_line_size(i))
			check(box.encloses(bounds), "排版后的字形边界在卡内 " + str(bounds))
			y += p.get_line_size(i).y
		print(kind, " text=", row.text, " px=", row.px, " lines=", p.get_line_count(), " origin=", origin + Vector2(0,row.y), " bounds=", p.get_size())

func summons_and_groups() -> void:
	var host = screens[0]
	g.set_coop_team(2)
	var cam: Dictionary = g.team_char("camera_2")
	g.recruit(cam.key)
	strike(g, cam)
	var k: Dictionary = session.events.filter(func(e): return e.kind == "kill").back()
	check(k.credit.owner == "2/folivo" and k.credit.instance == cam.key and k.credit.takeover, "摄影器保留实例并归稀音的席")
	var way: Dictionary = g.team_char("wayfarer")
	g.pending = null
	g.modal = null
	way.upgrade = [card(1)]
	g.refresh_char(way)
	var pos: Dictionary = g.floating_engine_targets(way)[0]
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": way}
	g.do_action("tactic")
	g.choose_tactic("a1")
	check(g.choose_engine_cell(pos.y, pos.x), "拍岸真实生成浮游引擎")
	var enemy: Dictionary = g.spawn_enemy("slug", pos)
	enemy.hp = 1
	g._pulse_floating_engines()
	k = session.events.filter(func(e): return e.kind == "kill").back()
	check(k.credit.owner == way.key and String(k.credit.instance).begins_with("2/floating_engine_") and k.credit.takeover, "脉冲归主人且保留引擎实例")
	enemy = g.spawn_enemy("slug", pos)
	g.true_damage_enemy(enemy, 999, false, way, "hp_loss")
	check(session.events.back().credit.owner == way.key, "延迟失血沿用原归属")
	enemy = g.spawn_enemy("slug", pos)
	g.true_damage_enemy(enemy, 999, true, null, "poison")
	check(session.events.back().credit.is_empty(), "无来源环境退场中性")
	var p: Dictionary = g.team_char("platinum")
	strike(g, p)
	strike(g, p)
	host.lan._publish()
	var pending_cards: Array = host.battle.performance.kills
	print("summon kill cards ", JSON.stringify(pending_cards))
	var credit_name := "2号席 · " + guest_name + "（AI接管）"
	check(pending_cards.any(func(c): return c.key == cam.key and c.skin == "folivo" and c.name == "稀音" and Game.credit_text(c.credit) == credit_name), "摄影器击杀卡使用稀音及召唤所在席的昵称")
	check(pending_cards.any(func(c): return c.skin == "wayfarer" and c.credit.instance.get_file().begins_with("floating_engine_") and Game.credit_text(c.credit) == credit_name), "引擎击杀卡使用旅骨及召唤所在席的昵称")
	check(pending_cards.any(func(c): return c.skin == "neutral" and c.name.is_empty() and c.credit.is_empty()), "无源退场卡无立绘和席位署名")
	var separate: Array = pending_cards.filter(func(c): return c.key == p.key)
	check(separate.size() == 2 and separate.all(func(c): return c.count == 1), "同席同实例两个独立攻击即使同帧也分别入队")
	var observer = screens[2]
	if not check(await until(func(): return observer.lan._last_event >= host.lan._last_event), "旁观席收到召唤物整批击杀"):
		return
	for receiver in receivers:
		var fx = screens[receiver].battle.performance
		for owner_skin in ["folivo", "wayfarer"]:
			var matched := false
			for tick in 120:
				fx._process(0.15)
				var cue: Dictionary = fx.cut_in.cue
				var instance: String = cue.get("credit", {}).get("instance", "")
				if cue.get("skin") == owner_skin and instance != way.key and fx.cut_in.is_visible_in_tree():
					check(Game.credit_text(cue.credit) == credit_name and fx.kill_player.playing and fx.kill_player.stream == root.get_node("Sfx").presentation_clip(cue.sound_skin, "kill"), "召唤物按主人署名并播放原击杀短音")
					if not shots.is_empty() and DisplayServer.get_name() != "headless":
						fx._process(0.25)
						RenderingServer.force_draw(false)
						var file := "summon-%s-view%d.png" % [owner_skin, screens[receiver].lan.slot]
						check(screens[receiver].get_viewport().get_texture().get_image().save_png(shots.path_join(file)) == OK, file)
					matched = true
					break
			check(matched, "%d端看到召唤物击杀卡 %s" % [receiver, owner_skin])
