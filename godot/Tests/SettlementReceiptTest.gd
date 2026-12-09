extends SceneTree
## Source-only receipt regression. Separate processes for --role=host and --role=guest.
const Store := preload("res://Scripts/ProfileStore.gd")
const ROSTER := preload("res://Scripts/CoopRules.gd").DEFAULT_ROSTER
var store: Store
var main: Control
var out := ""
var role := "solo"
var port := 0
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func frames(n := 4) -> void:
	for i in n:
		await process_frame

func expect(ok: bool, description: String) -> bool:
	checks += 1
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ",description)
	return ok

func until(test: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 22000
	while not test.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return expect(test.call(),description)

func shot(name_tag: String) -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await frames()
	await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_jpg(out.path_join(name_tag+".jpg"),0.93) == OK,"capture "+name_tag)

func captions(host: Node) -> String:
	var texts := PackedStringArray()
	for c in host.find_children("*", "Control", true, false):
		if c is Label and c.is_visible_in_tree():
			texts.append(c.text)
	return "\n".join(texts)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--port="): port = arg.trim_prefix("--port=").to_int()
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var path := OS.get_temp_dir().path_join("receipt-audit-" + Store.new_id())
	DirAccess.make_dir_recursive_absolute(path)
	store = Store.new(path.path_join("accounts.json"))
	root.get_node("Profiles").store = store
	var settings := root.get_node("Settings")
	settings.config_path = path.path_join("settings.cfg")
	settings.set_value("font_scale",125)
	settings.set_value("fast_mode", true)
	if not out.is_empty(): DirAccess.make_dir_recursive_absolute(out)
	var nick := "异地来宾测试档案" if role == "guest" else "主持测试档案"
	store.create(nick)
	main = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	await frames()
	print("role=",role," size=",root.size," scale=",settings.value("font_scale"))
	if role == "solo":
		await solo()
	else:
		await network(nick)
	main.queue_free()
	root.get_node("Music").player.stop()
	await frames()
	print("RECEIPTS ",role," checks=",checks," failures=",errors)
	quit(int(errors > 0))

func solo() -> void:
	for shared in [false,true]:
		main.show_screen("battle",{"level":1,"demo":true,"official_run":false})
		var b: Control = main.current_screen
		var g: Game = b.game
		for key in ["hibisc","rope"]:
			g.recruit(key)
		if shared: g._enable_shared_upgrade()
		var old: Dictionary = g.char_by_key.melan
		var card: Dictionary = g.upg_deck.pop_back()
		old.upgrade.append(card)
		g.open_recruit_all()
		g.choose_pick_all("fang")
		await frames()
		expect(g.modal.type == "retire" and captions(b.modal_layer).contains("芬登场"),"pending recruit named")
		expect(captions(b.modal_layer).contains("共享升级区") == shared,"correct zone for current team")
		await shot("retire-shared" if shared else "retire-personal")
		g.retire_front("melan")
		expect(old.upgrade.has(card) and g.char_by_key.fang.upgrade.has(card) == shared,"retired marker %d shared=%s" % [card.id,shared])
		if shared:
			expect(is_same(g.char_by_key.fang.upgrade,g.shared_upgrade_cards),"same shared zone object")

	var account := store.active_id()
	main.show_screen("battle",{"level":2,"difficulty":"hard","roster":ROSTER,"official_run":true,"map_seed":41})
	var battle: Control = main.current_screen
	var game: Game = battle.game
	var pair: Array = game.setup_choices.slice(0,2).map(func(c): return c.key)
	game.begin_setup(pair)
	store.create("结算时另一个档案")
	var block := block_next_write()
	game.round = 13
	game.start_round()
	game.true_damage_enemy(game.enemies[0],999)
	await frames()
	var ui := captions(battle.modal_layer)
	expect(ui.contains("暂无本局") and ui.contains("未入账") and not ui.contains("+4"),"failed write makes no award claim")
	await shot("unpaid")
	DirAccess.remove_absolute(block)
	var retry: Button = battle.modal_layer.find_child("RetrySettlement",true,false)
	if not expect(is_instance_valid(retry),"retry control present"): return
	retry.pressed.emit()
	await frames()
	ui = captions(battle.modal_layer)
	expect(ui.contains("单人挑战") and ui.contains("本局龙门币 200") and ui.contains("实际入账 20") and ui.contains("第 14 轮"),"settled economy and mode")
	expect(ui.contains("主持测试档案") and not ui.contains("结算时另一个档案"),"opening account retained")
	for key in pair:
		expect(ui.contains(game.char_by_key[key].def.name + " +4") and store.cups(account,key)==4,"credited " + key)
	var summary := store.local_trophy_summary(account,battle.settlement.run_id,0)
	summary.operators.clear()
	expect(store.local_trophy_summary(account,battle.settlement.run_id,0).operators.size()==2,"reader is detached")
	expect(store.local_trophy_summary(store.active_id(),battle.settlement.run_id,0).is_empty() and store.local_trophy_summary(account,battle.settlement.run_id,1).is_empty(),"other account and seat excluded")
	expect(Store.new(store.path).local_trophy_summary(account,battle.settlement.run_id,0).operators.size()==2,"durable receipt")
	battle.settlement.retry()
	game.emit_changed()
	await frames()
	expect(store.cups(account,pair[0])==4,"refresh and retry idempotent")
	await shot("solo-win")
	print("solo modal: ",captions(battle.modal_layer))
	var saved = battle.settlement
	battle.settlement = null
	battle._refresh_modal()
	ui = captions(battle.modal_layer)
	expect(ui.contains("本局获得合成玉 20") and ui.contains("暂无本局合成玉入账回执") and not ui.contains("实际入账"),"missing receipt preserves only known earnings")
	battle.settlement = saved
	main.show_screen("battle",{"level":1,"demo":true,"official_run":false})
	var demo: Control = main.current_screen
	var enemy = demo.game.spawn_enemy("soldier",demo.game.char_by_key.melan.pos)
	demo.game.true_damage_enemy(enemy,999)
	await frames()
	expect(captions(demo.modal_layer).contains("奖杯不入账"),"preview victory")
	main.show_screen("battle",{"level":2,"demo":true,"official_run":true})
	var lost: Control = main.current_screen
	lost.game.lose_hp(lost.game.char_by_key.melan,lost.game.core_hp)
	await frames()
	expect(captions(lost.modal_layer).contains("败北 · 奖杯 +0"),"defeat")
	await shot("solo-loss")

func block_next_write() -> String:
	var path := (store.path+".bak" if store._slot == store.path else store.path) + ".tmp"
	expect(DirAccess.make_dir_absolute(path) == OK,"isolated temporary write conflict")
	return path

func network(nick: String) -> void:
	main.show_screen("coop")
	var screen: Control = main.current_screen
	var lan = screen.lan
	var host := role == "host"
	if host:
		if not expect(lan.host("127.0.0.1",port,"回执测试","甲",2,0).is_empty(),"ENet listening"): return
		if not await until(func(): return lan.view.seats.get(2,{}).get("roster_ready",false),"guest confirmed"): return
		lan.send("start",{"level":2,"difficulty":"hard","seed":41,"roster":ROSTER})
	else:
		lan.join("127.0.0.1",port,"乙")
		if not await until(func(): return lan.state=="connected","guest connected"): return
		lan.send("set_roster",{"roster":ROSTER})
	if not await until(func(): return is_instance_valid(screen.battle),"deployment"): return
	var b: Control = screen.battle
	var pair: Array = b.game.setup_choices.slice(0,2).map(func(c): return c.def_key)
	var obstruction := "" if host else block_next_write()
	lan.send("deploy",{"keys":pair})
	if not await until(func(): return lan.view.stage in ["planning","over"],"deployed"): return
	if host:
		var auth: Game = lan.session.game
		var enemy = auth.spawn_enemy("longmen_boss",auth.coop_spawn(1),true,"",true)
		auth.true_damage_enemy(enemy,999)
	if not await until(func(): return is_instance_valid(b.modal_layer.find_child("SettlementTrophies",true,false)),"settlement displayed"): return
	var label: Label = b.modal_layer.find_child("SettlementTrophies",true,false)
	if not host:
		expect(label.text.contains("暂无本局") and not label.text.contains("+4"),"no award before local receipt")
		await shot("guest-pending")
		DirAccess.remove_absolute(obstruction)
		if not await until(func(): return label.text.contains("+4"),"late receipt updates open label"): return
	var text := captions(b.modal_layer)
	var other := "异地来宾测试档案" if host else "主持测试档案"
	expect(label.text.contains(nick) and not text.contains(other),"only own local account")
	expect(label.text.count("+4") == pair.size(),"only own operators")
	for key in pair:
		expect(label.text.contains(Game.SquadRules.by_key()[key].name+" +4") and store.cups(store.active_id(),key)==4,"own seat credited "+key)
	expect(text.contains("局域网合作 · %d 号席"%lan.slot) and text.contains("本局龙门币 200"),"cooperative mode and public LMD")
	expect(text.contains("实际入账 20") == host and text.contains("由房主档案结算") != host,"currency ownership")
	expect(not text.contains(store.active_id()) and not text.contains(lan.nonce),"no internal ids")
	print("local modal: ",text)
	await shot(role+"-win")
	if host:
		if not await until(func(): return not lan.view.seats[2].online,"guest finished"): return
	lan.close()
