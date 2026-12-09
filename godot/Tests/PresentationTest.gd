extends SceneTree
## --script res://Tests/PresentationTest.gd [-- --shots=<absolute directory> --require-local-portraits]
const Style := preload("res://Scripts/BattleFxStyle.gd")
const Assets := preload("res://Scripts/SPortraitAssets.gd")
const KillArt := preload("res://Scripts/KillPortraitAssets.gd")
const SLayout := preload("res://Tests/SAbilityLayoutProbe.gd")
var checks := 0
var fails := 0
var _shots := ""
var _listen := false
var _require_local_portraits := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		printerr("[FAIL FX] ", why)

func record(g: Game) -> Array:
	var events := []
	g.presentation.connect(func(e): events.append(e))
	return events

func cards(rank: int, suit := "S") -> Dictionary:
	return Game.make_card({"r": rank, "suit": suit})

func fresh(keys: Array, level := 0) -> Game:
	var g := Game.new()
	g.set_level(level, 41)
	g.begin_setup(keys)
	return g

func only(events: Array, kind: String) -> Array:
	return events.filter(func(e): return e["kind"] == kind)

func _tasks_and_moves() -> void:
	var g := fresh(["kaleido", "kroos"])
	var c: Dictionary = g.char_by_key["kaleido"]
	var events := record(g)
	var t: Dictionary = g.room(1, 1)["tasks"][0]
	t["need"] = 2
	t["reward"] = null
	g.pending = {"type": "action", "char": c}
	g.do_action("occupy")
	g.choose_occupy_task("not-a-task")
	check(only(events, "occupy").is_empty(), "无效占领不播")
	g.choose_occupy_task(t["id"])
	check(only(events, "occupy").size() == 1 and events.back()["cell"] == Vector2i(1, 1) and not events.back()["remote"], "普通占领只反馈一次")
	g.occupy_task(c, t["id"])
	check(only(events, "task_complete").size() == 1 and only(events, "occupy").size() == 1, "最后一步只有任务完成音效")
	g.emit_changed()
	check(only(events, "task_complete").size() == 1, "重复 UI 刷新不会重播完成")
	g.pending = null
	g.modal = null
	var other: Dictionary = g.room(1, 2)["tasks"][0]
	other["reward"] = null
	other["need"] = 2
	g.phase = "dispatch"
	g.run_tactic(c, c["def"]["abilities"][2])
	if g.pending != null and g.pending.get("type") == "remoteOccupy":
		g.skip_choice() # skip first room, no feedback
	if g.pending != null and g.pending.get("type") == "remoteOccupy":
		g.choose_remote_occupy({"x": 2, "y": 1}, other["id"])
	var remote := only(events, "occupy").filter(func(e): return e["remote"])
	check(remote.size() == 1 and remote[0]["actor"]["key"] == "kaleido" and remote[0]["cell"] == Vector2i(2, 1), "镜匠远程占领归镜匠，落点是异地任务格")
	check(only(events, "tactic").size() == 1, "半璀璨加工实际失去 HP 即提交，只播一次")
	g.pending = null
	g.modal = null
	g.move_char(c, {"x": 1, "y": 1}, true)
	check(only(events, "move").is_empty(), "原地更新不播移行")
	g.move_char(c, {"x": 2, "y": 1}, true)
	var move := only(events, "move")
	check(move.size() == 1 and move[0]["from"] == Vector2i(1, 1) and move[0]["cell"] == Vector2i(2, 1), "静默战术位移仍有真实移动快照")
	c["pos"]["x"] = 1
	check(move[0]["actor"]["cell"] == Vector2i(2, 1), "快照不随单位容器变更")

func _commits() -> void:
	var g := fresh(["melan", "fang"])
	var events := record(g)
	var f: Dictionary = g.char_by_key["fang"]
	var ab: Dictionary = f["def"]["abilities"][0]
	g.hand = [cards(5)]
	g.discard = [cards(3, "C")]
	check(g.use_command(f, ab) and only(events, "command").is_empty(), "芬打开选牌不等于统领成功")
	g.cancel()
	check(only(events, "command").is_empty(), "芬取消不播统领")
	g.discard = [cards(3, "H")]
	g.use_command(f, ab)
	check(not g.pick_wild_card(0) and only(events, "command").is_empty(), "芬无效牌与撤销不播统领")
	g.discard = [cards(3, "C")]
	g.use_command(f, ab)
	check(g.pick_wild_card(0) and only(events, "command").size() == 1 and only(events, "command")[0]["actor"]["key"] == "fang", "芬实际出牌后统领一次")
	var c: Dictionary = g.char_by_key["melan"]
	g.pending = null
	g.run_tactic(c, c["def"]["abilities"][3])
	check(only(events, "tactic").is_empty(), "方向选择不预播拔刀斩")
	g.cancel()
	check(only(events, "tactic").is_empty(), "取消方向不播战术")
	g.run_tactic(c, c["def"]["abilities"][3])
	g.choose_tactic_dir("back")
	check(only(events, "tactic").size() == 1 and only(events, "tactic")[0]["direction"] == -1, "确认方向才播一次战术")
	g.run_tactic(c, {"key": "eq_r16"})
	g.run_tactic(c, {"key": "makiri_shared_heal"})
	var ts := only(events, "tactic")
	check(ts.size() == 3 and ts[1]["variant"] == "equipment" and ts[2]["variant"] == "shared" and ts[2]["actor"]["key"] == "melan", "装备与共享战术都归实际发动人且各一次")

	var g2 := fresh(["kroos", "chen"])
	var e2 := record(g2)
	var k: Dictionary = g2.char_by_key["kroos"]
	k["upgrade"] = [cards(3), cards(3, "C")]
	g2.refresh_char(k)
	check(g2.use_command(k, k["def"]["abilities"][1]), "翻滚进入选格")
	check(only(e2, "command").is_empty() and only(e2, "move").is_empty(), "选格前仍无移行音效")
	var before_invalid := e2.size()
	g2.choose_move_target(99, 99)
	check(e2.size() == before_invalid, "翻滚无效目标不播")
	if g2.pending != null and not g2.pending["targets"].is_empty():
		var dst: Dictionary = g2.pending["targets"][0]
		g2.choose_move_target(dst["y"], dst["x"])
	check(only(e2, "command").size() == 1 and only(e2, "move").size() == 1, "翻滚实际移行后音效各一次")
	var ch: Dictionary = g2.char_by_key["chen"]
	ch["flags"]["chenA5"] = {"left": ["a2", "a4"]}
	g2.pending = {"type": "chenA5", "char": ch}
	g2.choose_chen_a5_run("a2")
	g2.choose_chen_a5_run("a4")
	var chain := only(e2, "tactic").filter(func(e): return e["variant"] == "chain")
	check(chain.size() == 2 and only(e2, "command").size() == 2, "绝影第一次子战术提交统领，之后只播独立子战术")

func _kills() -> void:
	var g := fresh(["folivo", "melan"])
	var ev := record(g)
	var c: Dictionary = g.char_by_key["melan"]
	var owner: Dictionary = g.char_by_key["folivo"]
	var e: Dictionary = g.spawn_enemy("soldier", c["pos"])
	e["hp"] = 1
	g.perform_attack(c, e)
	var deaths := only(ev, "kill")
	check(deaths.size() == 1 and deaths[0]["source"]["key"] == "melan" and deaths[0]["target"]["uid"] == e["uid"], "普攻实际死亡，快照记录真实角色与敌人 UID")
	g.damage_enemy(e, 10, {"source": c})
	check(only(ev, "kill").size() == 1, "同一死敌多段不重复记击杀")
	g.recruit("camera_2", c["pos"])
	var cam: Dictionary = g.char_by_key["camera_2"]
	var enemy: Dictionary = g.spawn_enemy("soldier", cam["pos"])
	enemy["hp"] = 1
	g._start_assist(owner, [cam], "attack", "改良镜头")
	g.do_action("attack")
	g.choose_attack_target(enemy["uid"])
	var a: Array = only(ev, "attack")
	deaths = only(ev, "kill")
	check(a.size() == 2 and a.back()["actor"]["key"] == "camera_2" and a.back()["director"]["key"] == "folivo", "指挥与实际行动者不同，FX 跟随实际小车")
	check(deaths.size() == 2 and deaths.back()["source"]["key"] == "camera_2" and deaths.back()["actor"]["skin"] == "camera", "小车击杀使用召唤物模板而非稀音")
	var poison: Dictionary = g.spawn_enemy("soldier", c["pos"])
	g.true_damage_enemy(poison, 999, true, null, "poison")
	check(only(ev, "kill").back()["actor"].is_empty() and only(ev, "kill").back()["source"].is_empty(), "无来源击败不编造立绘归属")
	g.recruit("yanyou", c["pos"])
	var y: Dictionary = g.char_by_key["yanyou"]
	var burn: Dictionary = g.spawn_enemy("soldier", c["pos"])
	g.damage_enemy(burn, 999, {"source": y})
	var flare: Dictionary = only(ev, "kill").back()
	check(flare["cause"] == "burn" and flare["source"].is_empty() and flare["actor"]["key"] == "yanyou", "炎息规则无伤害来源，演出可归触发该次燃烧的炎佑")
	var g2 := fresh(["melan", "chen"], 2)
	var e2 := record(g2)
	var board := g2.presentation_board
	g2.round = 13
	g2.start_round()
	check(g2.presentation_board > board and only(e2, "kill").is_empty(), "换图清除旧敌人不产生击杀")
	var boss: Dictionary = g2.enemies[0]
	g2.damage_enemy(boss, 999, {"source": g2.char_by_key["chen"]})
	var k := only(e2, "kill")
	check(k.size() == 1 and k[0]["boss"] and k[0]["challenge"] and k[0]["level"] == 2 and g2.level_won and g2.game_over, "灰闸真实击败同步通关与演出快照")

func _rng_trace(observe: bool) -> Array:
	seed(98417)
	var g := fresh(["melan", "kroos"], 2)
	var events := record(g) if observe else []
	var c: Dictionary = g.char_by_key["melan"]
	var e: Dictionary = g.spawn_enemy("longmen_patrol", c["pos"])
	e["arc"] = {"bonus": 2}
	g.damage_enemy(e, 999, {"source": c})
	if observe:
		check(only(events, "kill").size() == 1, "固定种子鉴别时观察到真实事件")
	return [g.enemies.map(func(unit): return [unit["uid"], unit.get("arc")]), randi()]

func _rng_isolation() -> void:
	check(_rng_trace(true) == _rng_trace(false), "有、无演出监听时弧光转移和后续随机序列完全相同")

func _full_upgrade() -> Array:
	var upgrades := []
	for i in range(1, 7):
		for suit in Game.SUITS:
			upgrades.append(cards(i, suit))
	return upgrades

func _activations() -> void:
	for def in GameData.DATA["CHARACTERS"]:
		if def.get("token", false):
			continue
		var key: String = def["key"]
		var g: Game
		if def.get("coopOnly", false):
			g = Game.new()
			g.setup_coop(1, 41, "normal", 2, [key, "melan", "rope", "fang", "kroos", "glaze", "hibisc", "chen"])
			g.recruit(g.team_char(key).key)
		else:
			g = fresh([key, "fang" if key == "melan" else "melan"])
		var c: Dictionary = g.team_char(key)
		if key == "makiri":
			c["upgrade"] = [cards(5, "H")]
			g.refresh_char(c)
		var events := record(g)
		var banners := []
		g.ability_activated.connect(func(_c, ab): banners.append(ab["key"]))
		if key == "makiri":
			c["upgrade"] = [cards(1, "D")]
			g.refresh_char(c)
			check(g.active(c, "a4") and not g.active(c, "a5") and only(events, "s_activation").is_empty(), "松桐非 S 级高能激活不播")
		c["upgrade"] = [cards(6), cards(6), cards(6)] if key == "wayfarer" else _full_upgrade()
		g.refresh_char(c)
		g.refresh_char(c)
		var upgrades := only(events, "s_activation").filter(func(event): return event.actor.skin == key)
		check(g.active(c, "a5") and upgrades.size() == 1 and upgrades[0]["actor"]["skin"] == key and upgrades[0]["ability_name"] == def["abilities"][4]["name"] and "a5" not in banners, key + " 真实 S 激活只发一次事件且无重复横幅")
		if key == "melan":
			g.run_tactic(c, def["abilities"][4])
			check(c["flags"].has("melanA5") and only(events, "s_activation").size() == 1, "玫兰莎发动已激活高能战术不再次演出")
		if key == "rope":
			g.phase = "play"
			check(g.use_command(c, def["abilities"][4]) and only(events, "s_activation").size() == 1, "发动暗索 S 级统领不再次演出")

func _assets() -> void:
	var sfx := root.get_node("Sfx")
	var inks := {}
	var sounds := {}
	var cut_in = load("res://Scripts/KillCutIn.gd").new()
	var manifest: Dictionary = {}
	var manifest_path: String = Assets.LOCAL_DIR + "sources.json"
	if FileAccess.file_exists(manifest_path):
		manifest = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	for key in Style.PLAYER_KEYS:
		var art: Texture2D = cut_in.portrait(key)
		if KillArt.Manifest.ENTRIES.has(key):
			var row: Dictionary = KillArt.Manifest.ENTRIES[key]
			if art != null or _require_local_portraits:
				check(art != null and art.resource_path == row.private_path and FileAccess.get_sha256("res://" + row.source) == row.source_sha256, "%s 使用已登记的精零击杀图" % key)
		elif key == "yanyou":
			check(art != null and art.resource_path == "res://Assets/Avatars/yanyou.png", "炎佑保留藏品召唤物图标")
		else:
			check(art == null, "%s 没有独立干员立绘" % key)
		if Assets.ENTRIES.has(key):
			var s_png := Assets.local_cut_in_path(key)
			var s_source: Dictionary = manifest.get(key, {}).get("s_activation", {})
			if FileAccess.file_exists(s_png):
				var stage: String = s_source.get("stage", "")
				var valid_stage := stage.begins_with("时装·") if key in ["melan", "kroos", "fang", "hibisc"] else stage == "精英二"
				check(valid_stage and FileAccess.get_sha256(s_png) == s_source.get("sha256") and FileAccess.get_sha256(s_png) != manifest.get(key, {}).get("sha256"), key + " S 级使用单独登记的精二或时装原图")
			else:
				check(not _require_local_portraits, key + " 无 S 级原图时允许回退")
		check(not FileAccess.file_exists("res://Assets/Presentation/Portraits/" + key + ".svg"), "%s 自绘立绘已移除" % key)
		var form: String = Style.profile(key)[0]
		check(not inks.has(form), "%s VFX 编排不同" % key)
		inks[form] = true
		for slot in Style.SLOTS:
			if key == "wayfarer" and slot == "command":
				check(sfx.presentation_clip(key, String(slot)) == null, "旅骨无统领，不播放不存在的统领音效")
				continue
			var w: AudioStreamWAV = sfx.presentation_clip(key, String(slot))
			var digest := "" if w == null else w.data.hex_encode().sha256_text()
			check(w != null and w.get_length() > 0.15 and not sounds.has(digest), "%s %s 是独立、可加载的片段" % [key, slot])
			sounds[digest] = true
	check(cut_in.portrait("neutral") == null and cut_in.caption() == "敌人退场", "无来源击杀只显示退场提示")
	cut_in.cue = {"skin": "missing-art", "name": "测试角色"}
	check(cut_in.portrait("missing-art") == null and cut_in.caption() == "测试角色", "没有立绘的有归属击杀仍显示角色名")
	cut_in.free()
	for key in GameData.DATA["ENEMIES"]:
		var form: String = Style.profile(key)[0]
		check(form != "neutral" and not inks.has(form), "敌人不同编排：" + key)
		inks[form] = true

func _frame() -> void:
	await process_frame
	await process_frame

func _snap(view: SubViewport, filename: String) -> void:
	if _shots == "":
		return
	RenderingServer.force_draw(false)
	var im := view.get_texture().get_image()
	check(im != null and not im.is_empty() and im.save_png(_shots.path_join(filename + ".png")) == OK, "记录真实击杀截图：" + filename)

func _rendered() -> void:
	var settings := root.get_node("Settings")
	var original: String = settings.config_path
	settings.config_path = "user://presentation-test-%d.cfg" % OS.get_process_id()
	settings.reload()
	var view := SubViewport.new()
	view.size = Vector2i(1600, 920)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	view.add_child(main)
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	await _frame()
	var battle = main.current_screen
	var g: Game = battle.game
	var c: Dictionary = g.char_by_key["melan"]
	var fx = battle.performance
	fx.set_process(false) # Deterministic presentation frames; game events and rendering still run normally.
	battle.banner_layer.hide()
	var melodies := [0]
	fx.kill_player.finished.connect(func(): melodies[0] += 1)
	var enemy: Dictionary = g.spawn_enemy("longmen_patrol", c["pos"])
	enemy["hp"] = 1
	g.emit_changed()
	await _frame()
	var kill_group := g._next_kill_group()
	g.perform_attack(c, enemy, {"kill_group": kill_group})
	fx._process(0.05)
	fx._process(0.08)
	check(fx.cut_in.cue.get("skin") == "melan" and fx.cut_in.caption() == "玫兰莎" and int(fx.cut_in.cue.get("count", 0)) == 1 and fx.kill_player.bus == settings.EFFECTS_BUS and fx.kill_player.playing, "单杀呈现实际击杀角色，短音走 Effects")
	fx._process(0.025)
	await _frame()
	_snap(view, "单杀-玫兰莎")
	var second: Dictionary = g.spawn_enemy("longmen_patrol", c["pos"])
	second["hp"] = 1
	var started_age: float = fx.cut_in.age
	g.perform_attack(c, second, {"kill_group": kill_group})
	check(fx.cut_in.cue.get("count") == 2 and fx.cut_in.age == started_age, "卡已入场后合并第二杀，不重置计时")
	await _s_rendered(view, g, c, battle, fx)
	var resumed_age: float = fx.cut_in.age
	fx._process(0.02)
	check(fx.cut_in.visible and (fx.cut_in.cue.is_empty() or fx.cut_in.age > resumed_age), "S 结束后击杀卡继续计时，未卡在遮挡状态")
	await create_timer(fx.kill_player.stream.get_length() + 0.12).timeout
	check(melodies[0] == 1 and not fx.kill_player.playing, "合并和被 S 遮挡均不重复播放击杀乐句")
	# Start a fresh, independent kill: the first one can finish during the long S sequence.
	fx._process(3.01)
	var timed_enemy: Dictionary = g.spawn_enemy("longmen_patrol", c["pos"])
	g.damage_enemy(timed_enemy, 999, {"source": c})
	fx._process(0.05)
	check(is_equal_approx(fx.cut_in.duration, 3.00), "击杀卡总时长 3.00 秒")
	fx._process(3.0 - fx.cut_in.age - 1.0 / 120.0)
	check(not fx.cut_in.cue.is_empty() and fx.cut_in.age >= 3.0 - 1.0 / 60.0 - 0.001, "接近三秒的最后一帧仍在退场")
	fx._process(1.0 / 60.0 + 0.000001)
	check(fx.cut_in.cue.is_empty(), "满三秒后一帧清除")
	# Choose a real directional attack that strikes both targets on the same floor.
	g.recruit("melan", g.room(1, 2))
	c["pos"] = {"y": 1, "x": 2}
	c["facing"] = 1
	var to_ids := []
	for x in [3, 4]:
		var spawned: Dictionary = g.spawn_enemy("longmen_patrol", {"y": 1, "x": x})
		spawned["hp"] = 1
		to_ids.append(spawned["uid"])
	var ev := record(g)
	g.emit_changed()
	await _frame()
	battle.map_view.center_on(Vector2i(3, 1))
	g.run_tactic(c, c["def"]["abilities"][3])
	g.choose_tactic_dir("front")
	fx._process(0.05)
	fx._process(0.23)
	var death_targets := only(ev, "kill").map(func(e): return e["target"]["uid"])
	check(death_targets == to_ids and fx.cut_in.cue.get("count") == 2 and fx.cut_in.cue.get("key") == "melan", "真实范围多杀两条事件、一张 ×2 击杀卡")
	check(fx.cut_in.mouse_filter == Control.MOUSE_FILTER_IGNORE and fx.canvas.mouse_filter == Control.MOUSE_FILTER_IGNORE, "图层不抢键鼠/触屏")
	await _frame()
	_snap(view, "多杀-玫兰莎")
	var room := Vector2i(3, 1)
	var ratio := Vector2(0.69, 0.72)
	var initial: Vector2 = battle._fx_project(room, ratio)
	battle.map_view.step_zoom(+1)
	await _frame()
	var tile: Control = battle._fx_rooms[room]
	check(not initial.is_equal_approx(battle._fx_project(room, ratio)) and (battle._fx_project(room, ratio) as Vector2).is_equal_approx(tile.get_global_transform_with_canvas() * (tile.size * ratio)), "特效以实时房间投影跟随龙门缩放")
	fx._process(3.00)
	settings.set_value("fast_mode", true)
	settings.set_value("shake", false)
	settings.set_value("mute", true)
	var e2: Dictionary = g.spawn_enemy("longmen_patrol", c["pos"])
	g.damage_enemy(e2, 999, {"source": c})
	fx._process(0.06)
	check(is_equal_approx(fx.cut_in.duration, 3.00) and fx.cut_in.reduced and AudioServer.is_bus_mute(0), "快节奏仍为三秒；关抖屏降低强度；静音走主总线")
	var repeat_char: Dictionary = g.char_by_key["rope"]
	repeat_char["upgrade"].clear()
	g.refresh_char(repeat_char)
	repeat_char["upgrade"] = _full_upgrade()
	g.refresh_char(repeat_char)
	check(g.active(repeat_char, "a5") and fx.activations.is_empty(), "暗索再次满足 CD 后生效，同局不重播")
	var first_kroos: Dictionary = g.char_by_key["kroos"]
	first_kroos.upgrade = _full_upgrade()
	g.refresh_char(first_kroos)
	fx._process(0.02)
	check(fx.s_cut_in.cue.get("skin") == "kroos" and fx.s_cut_in.fast and fx.s_cut_in.reduced, "快节奏与关闭震屏保留克洛丝首次 S 级演出")
	fx._process(fx.s_cut_in.INTRO + fx.s_cut_in.HOLD)
	check(is_equal_approx(fx.s_cut_in.self_modulate.a, 1.0), "快速和低动效仍保持完整 2.00 秒")
	var old_board: int = g.presentation_board
	fx.activations.append({"board": old_board, "skin": "melan", "unit": "旧场景", "name": "不应播放"})
	g.enter_challenge_domain({"depth": 2, "width": 5, "carryEnemies": false}, null)
	fx._process(0.01)
	check(g.presentation_board != old_board and not fx.s_cut_in.is_active() and fx.activations.is_empty() and not fx.activation_player.playing, "真实同局换板清除旧 S 画面、待播队列和声音")
	fx.activations.append({"board": g.presentation_board, "skin": "melan", "unit": "旧局", "name": "不应播放"})
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 42})
	await _frame()
	var fresh_fx = main.current_screen.performance
	check(not is_instance_valid(fx) and fresh_fx.kills.is_empty() and fresh_fx.cut_in.cue.is_empty() and not fresh_fx.kill_player.playing and fresh_fx.activations.is_empty() and not fresh_fx.s_cut_in.is_active() and not fresh_fx.activation_player.playing, "重开清除旧击杀与 S 队列、画面和播放器")
	fresh_fx.set_process(false)
	var finale: Game = main.current_screen.game
	var avatar: Dictionary = finale.char_by_key["melan"]
	var source_less: Dictionary = finale.spawn_enemy("longmen_patrol", avatar["pos"])
	finale.true_damage_enemy(source_less, 999, true, null, "poison")
	fresh_fx._process(0.06)
	check(fresh_fx.cut_in.cue.get("skin") == "neutral" and fresh_fx.cut_in.duration < 0.5, "无来源退场仍保持短提示")
	finale.round = 13
	finale.start_round()
	var boss: Dictionary = finale.enemies[0]
	finale.damage_enemy(boss, 999, {"source": avatar})
	fresh_fx._process(0.06)
	check(finale.level_won and main.current_screen.modal_layer.visible and fresh_fx.cut_in.cue.get("boss", false) and is_equal_approx(fresh_fx.cut_in.duration, 3.0), "真实 Boss 击杀跨棋盘保留三秒且不延迟胜利弹窗")
	check(fresh_fx.cut_in.get_index() < main.current_screen.modal_layer.get_index(), "胜利弹窗在击杀卡上层")
	view.queue_free()
	await _frame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	settings.config_path = original
	settings.reload()

func _s_rendered(view: SubViewport, g: Game, c: Dictionary, battle: Control, fx) -> void:
	var r: Dictionary = g.char_by_key["rope"]
	g.recruit("rope", c["pos"])
	c["upgrade"] = [cards(1), cards(2)]
	g.refresh_char(c)
	r["upgrade"] = _full_upgrade()
	g.refresh_char(r)
	var cut = fx.s_cut_in
	var settings := root.get_node("Settings")
	settings.set_value("font_scale", 125)
	fx._process(0.016)
	check(cut.cue.get("skin") == "melan" and cut.cue.get("name") == "跃步连环斩" and fx.activations.size() == 1, "真实 S 激活依次入场")
	check(not fx.activation_player.playing and cut.mouse_filter == Control.MOUSE_FILTER_IGNORE and cut.get_index() < battle.modal_layer.get_index(), "首帧仍透明不播音，S 不拦输入且位于弹窗下")
	var band: Rect2 = cut.get_rect()
	check(absf(band.position.y - 92) < 1.0 and absf(band.size.y - 736) < 1.0 and absf(band.end.y - 828) < 1.0 and band.size.x == 1600, "1600×920 演出为 92 / 736 / 92，铺满宽度")
	if _require_local_portraits:
		check(cut.art != null, "玫兰莎时装立绘实际渲染")
	fx._process(cut.INTRO)
	check(is_equal_approx(cut.self_modulate.a, 1.0), "入场结束后全不透明")
	var sfx := root.get_node("Sfx")
	var audio: AudioStream = sfx.presentation_clip("", "s_activation")
	check(fx.activation_player.bus == settings.EFFECTS_BUS and (audio == null or (fx.activation_player.playing and fx.activation_player.stream == audio)), "真实可见入场将专属短音提交到 Effects")
	if audio != null:
		check(audio is AudioStreamMP3 and absf(audio.get_length() - 0.792) < 0.06 and FileAccess.get_sha256(sfx.LOCAL_ACTIVATION) == "320353d4810c2aca4331576c20dae40ecc0e4c48a4ef864dc4c5a97983ae908b", "本地 MP3 可解码，时长及 SHA-256 与原音一致")
	await _frame()
	_snap(view, "S-1-玫兰莎-清晰")
	var solid := _capture(view)
	cut.hide()
	var bare := _capture(view)
	cut.show()
	var upper := Vector2i(38, floori(band.position.y * 0.5))
	var lower := Vector2i(upper.x, floori(lerpf(band.end.y, view.size.y, 0.5)))
	var middle := Vector2i(upper.x, int(band.get_center().y))
	check(_unchanged(solid, bare, upper) and _unchanged(solid, bare, lower) and solid.get_pixelv(middle) != bare.get_pixelv(middle), "像素验证：只改变带内，不覆盖上下游戏画面")
	var pause_age: float = cut.age
	battle.main.open_pause()
	await _frame()
	check(paused and cut.age == pause_age and battle.main.pause_screen.get_index() > battle.get_parent().get_index(), "80% 横带在暂停面板下，暂停冻结演出")
	battle.main.close_pause()
	await _frame()
	var old_position: Vector2 = fx.cut_in.position
	fx.cut_in.position.y = band.position.y - 89.0
	var kill_age: float = fx.cut_in.age
	fx._process(0.02)
	check(not fx.cut_in.visible and fx.cut_in.age == kill_age, "真实几何重叠时才暂停击杀卡")
	fx.cut_in.position.y = -280.0
	fx._process(0.02)
	check(fx.cut_in.visible and fx.cut_in.age > kill_age, "矩形不重叠时击杀继续计时")
	fx.cut_in.position = old_position
	fx._process(1.95)
	check(is_equal_approx(cut.age, cut.INTRO + 1.99) and is_equal_approx(cut.self_modulate.a, 1.0), "S 清晰保持到 2.00 秒边界")
	g.open_relic_choice(2)
	var s_age: float = cut.age
	fx._process(0.29)
	check(battle.modal_layer.visible and not cut.visible and cut.age == s_age and fx.cut_in.visible and not fx.activation_player.playing, "真实藏品奖励优先显示，暂存 S 并停短音")
	g.modal = null
	g.emit_changed()
	fx._process(0.016)
	check(cut.visible and cut.age == s_age and not fx.activation_player.playing, "关闭奖励后恢复原帧且不重播")
	fx._process(0.16)
	check(cut.visible and cut.self_modulate.a > 0.42 and cut.self_modulate.a < 0.58, "S 淡出中点还在，整条带半透明")
	await _frame()
	_snap(view, "S-2-玫兰莎-淡出中")
	var fading := _capture(view)
	cut.hide()
	var bare_during_fade := _capture(view)
	cut.show()
	check(_unchanged(fading, bare_during_fade, upper) and _unchanged(fading, bare_during_fade, lower), "淡出中也不染色带外游戏画面")
	fx._process(0.16)
	fx._process(cut.INTRO)
	check(cut.cue.get("skin") == "rope" and fx.activations.is_empty(), "首张完整淡出后才展示第二张")
	if _require_local_portraits:
		check(cut.art != null, "暗索精二原图实际渲染")
	await _frame()
	_snap(view, "S-暗索-精二")
	fx._process(cut.HOLD + cut.FADE + 0.00001)
	check(not cut.visible and not cut.is_active() and is_zero_approx(cut.self_modulate.a), "淡出归零后才隐藏")
	var title := "“浮世”神灵降生之时"
	cut.begin({"skin": "makiri", "unit": "松桐", "name": title, "board": g.presentation_board}, true, false)
	fx._process(cut.INTRO)
	await _frame()
	RenderingServer.force_draw(false)
	var long_layout := SLayout.inspect(cut, title, "松桐", "", 125)
	check(long_layout.errors.is_empty(), "125% 松桐长标题 " + str(long_layout.errors))
	await _frame()
	_snap(view, "S-3-松桐-125pct")
	fx._process(cut.HOLD + cut.FADE + 0.00001)
	cut.begin({"skin": "unavailable", "unit": "测试干员", "name": "暂无原立绘的能力", "board": g.presentation_board}, true, false)
	fx._process(cut.INTRO)
	check(cut.art == null and cut.is_active() and is_equal_approx(cut.self_modulate.a, 1.0), "无立绘仍有完整 S 卡，不用其它立绘")
	await _frame()
	_snap(view, "S-4-无图回退")
	fx._process(cut.HOLD + cut.FADE + 0.00001)
	# Same cue and settings at two sizes. A fixed font would pass a single-size check.
	settings.set_value("font_scale", 100)
	var solo_credit := {"seat":0, "nickname":"测试博士"}
	cut.begin({"skin":"melan", "unit":"玫兰莎", "name":"跃步连环斩", "board":g.presentation_board, "credit":solo_credit}, true, false)
	fx._process(cut.INTRO)
	var sizes: Array[int] = []
	for dimensions: Vector2i in [Vector2i(1600, 920), Vector2i(960, 540)]:
		view.size = dimensions
		await _frame()
		fx._process(0.016)
		await _frame()
		RenderingServer.force_draw(false)
		var layout := SLayout.inspect(cut, "跃步连环斩", "玫兰莎", "测试博士", 100)
		check(layout.errors.is_empty(), "短标题 " + str(dimensions) + " " + str(layout.errors))
		if layout.rows.size() >= 2:
			var row: Dictionary = layout.rows[1]
			check(row.lines == 1, "玫兰莎短标题在 " + str(dimensions) + " 单行")
			sizes.append(row.px)
		print("S resize ", dimensions, " ", JSON.stringify(layout))
		_snap(view, "S-玫兰莎-100pct-%dx%d" % [dimensions.x, dimensions.y])
	check(sizes.size() == 2 and sizes[0] > sizes[1] and absi(sizes[0] - 142) <= 2, "同一标题随视口缩放，1600×920 约 142 px：" + str(sizes))
	cut.clear()
	view.size = Vector2i(1920, 800)
	await _frame()
	cut.begin({"skin": "unavailable", "unit": "测试", "name": "测试宽屏", "board": g.presentation_board}, true, false)
	fx._process(cut.INTRO)
	band = cut.get_rect()
	check(band.is_equal_approx(Rect2(0, 80, 1920, 640)), "实时调整至 1920×800 后仍以战斗视口计 10/80/10")
	cut.clear()
	view.size = Vector2i(1600, 920)
	await _frame()
	settings.set_value("font_scale", 100)

func _capture(view: SubViewport) -> Image:
	RenderingServer.force_draw(false)
	return view.get_texture().get_image()

func _unchanged(a: Image, b: Image, point: Vector2i) -> bool:
	for y in range(-3, 4):
		for x in range(-3, 4):
			var at := point + Vector2i(x, y)
			if a.get_pixelv(at) != b.get_pixelv(at):
				return false
	return true

func _audition() -> void:
	var sfx := root.get_node("Sfx")
	var settings := root.get_node("Settings")
	var old_mute := AudioServer.is_bus_mute(0)
	var bus := AudioServer.get_bus_index(settings.EFFECTS_BUS)
	var old_bus_mute := AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_mute(bus, false)
	var player: AudioStreamPlayer = sfx.make_presentation_player(root)
	var cases := [["kroos", "occupy"], ["rope", "move"], ["kaleido", "task_complete"], ["greyy", "tactic"], ["fang", "command"], ["chen", "kill"], ["camera", "kill"], ["neutral", "kill"]]
	if sfx.presentation_clip("", "s_activation") != null:
		cases.append(["", "s_activation"])
	for pair in cases:
		var done := [false]
		player.finished.connect(func(): done[0] = true, CONNECT_ONE_SHOT)
		check(sfx.play_presentation(player, pair[0], pair[1], -6), "试听队列开始播放：%s/%s" % pair)
		await create_timer(player.stream.get_length() + 0.22, true, false, true).timeout
		check(done[0] and not player.playing, "设备播放完成：%s/%s" % pair)
	player.queue_free()
	AudioServer.set_bus_mute(0, old_mute)
	AudioServer.set_bus_mute(bus, old_bus_mute)
	print("Audition completed on ", AudioServer.get_driver_name())

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--require-local-portraits":
			_require_local_portraits = true
		if arg == "--listen":
			_listen = true
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	_tasks_and_moves()
	_commits()
	_kills()
	_rng_isolation()
	_activations()
	_assets()
	if DisplayServer.get_name() != "headless":
		await _rendered()
		if _listen:
			await _audition()
	print("Presentation: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
