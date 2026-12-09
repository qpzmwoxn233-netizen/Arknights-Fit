extends SceneTree

const Rules := preload("res://Scripts/CoopRules.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _module(game: Game, region: int) -> Dictionary:
	for room in game.rooms:
		if room.region == region:
			for task in room.tasks:
				if task.get("coop_kind") == "module":
					return {"pos":{"y":room.y, "x":room.x}, "task":task}
	return {}

func _occupy(game: Game, actor: Dictionary, module: Dictionary) -> void:
	actor.pos = module.pos.duplicate()
	game.pending = {"type":"action", "char":actor}
	game.do_action("occupy")
	game.choose_occupy_task(module.task.id)

func _initialize() -> void:
	for level in [1, 2]:
		for n in range(1, 5):
			_run(level, n)
	_remote_sequence()
	print("CoopModuleTest checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 100 else 0)

func _run(level: int, n: int) -> void:
	var game := Game.new()
	game.setup_coop(level, 72431, "easy", n, Rules.DEFAULT_ROSTER)
	var roster: Array = Rules.DEFAULT_ROSTER
	for seat in range(1, n + 1):
		check(game.deploy_coop_team(seat, roster, ["melan", "fang"]), "部署 %d / %d" % [level, seat])
	game.phase = "play"
	game.set_coop_team(1)
	var actor: Dictionary = game.team_char("melan")
	var a := _module(game, 0)
	var b := _module(game, 1)
	check(not a.is_empty(), "主地图 A 模块")
	if a.is_empty(): return
	_occupy(game, actor, a)
	if n == 1:
		check(game.module_uses.get(0, 0) == 0 and game.pending == null, "无其他模块时保留次数")
		check(game.logs.any(func(line): return "没有其他" in line.text), "说明无目的地")
		return
	check(not b.is_empty() and game.pending.type == "coopTeleport", "可选跨区目的地")
	var teammate: Dictionary = game.team_char("fang")
	var before: Dictionary = teammate.pos.duplicate()
	check(not game.choose_coop_teleport(a.pos.y, a.pos.x), "拒绝当前模块作为目的地")
	game.cancel()
	check(game.pending.type == "occupyTarget" and int(a.task.completed) == 0, "取消后可重新选任务，次数不变")
	game.choose_occupy_task(a.task.id)
	check(game.choose_coop_teleport(b.pos.y, b.pos.x), "A → B")
	check(actor.pos == b.pos and teammate.pos == before and game.module_uses[0] == 1 and game.module_uses[1] == 0, "只移动实际占领者，只消耗 A")
	check(not game.choose_coop_teleport(b.pos.y, b.pos.x), "同一确认重发无效")
	for i in 2:
		_occupy(game, actor, b)
		check(game.choose_coop_teleport(a.pos.y, a.pos.x), "从 B 出发 %d" % i)
	check(b.task.done and not game.task_available(b.task), "B 耗尽不可启动")
	var wheel: Dictionary = game.LEVEL.timeWheel.filter(func(w): return w.has("domain")).back()
	game.enter_challenge_domain(wheel.domain, wheel)
	var domain_a := _module(game, 0)
	var domain_b := _module(game, 1)
	check(domain_a.task.completed == 1 and domain_b.task.completed == 2, "主地图次数按区域带入领域")
	if n >= 3: check(_module(game, 2).task.completed == 0, "未使用的 C 保留两次")
	check(domain_a.task.id != a.task.id, "跨地图的模块实例 ID 不同")
	check(game.rooms.all(func(r): return r.tasks.all(func(t): return t.get("coop_kind") == "module")), "领域无常规或协作任务")
	_occupy(game, actor, domain_a)
	check(game.choose_coop_teleport(domain_b.pos.y, domain_b.pos.x), "可传送至耗尽的 B 模块")
	if game.parked != null:
		game.leave_challenge_domain("回归验收")
		check(_module(game, 0).task.completed == 2 and _module(game, 0).task.done, "离开领域时继承领域用量")

func _remote_sequence() -> void:
	var game := Game.new()
	game.setup_coop(1, 72431, "easy", 2, Rules.DEFAULT_ROSTER)
	game.deploy_coop_team(1, Rules.DEFAULT_ROSTER, ["melan", "fang"])
	game.set_coop_team(1)
	game.phase = "play"
	var actor: Dictionary = game.team_char("melan")
	var source := _module(game, 0)
	var dest := _module(game, 1)
	var adjacent: Dictionary = game.move_targets(actor)[0]
	actor.pos = adjacent.duplicate()
	game._continue_occupy_sequence(actor, [source.pos, adjacent], game.rooms)
	var original: Dictionary = game.pending
	game.choose_remote_occupy(source.pos, source.task.id)
	check(game.pending.type == "coopTeleport", "远程占领可打开模块")
	game.cancel()
	check(is_same(game.pending, original) and actor.pos == adjacent and game.module_uses[0] == 0,
		"撤销远程传送保留原任务与待执行序列")
	game.choose_remote_occupy(source.pos, source.task.id)
	check(game.choose_coop_teleport(dest.pos.y, dest.pos.x) and actor.pos == dest.pos, "远程执行者传送")
	check(game.pending == null or game.pending.type == "remoteOccupy",
		"远程占领序列从下一格继续")
