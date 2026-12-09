extends SceneTree
## Windows/Android-safe paths; every file touched is an isolated fixture, not the live store.
const Economy := preload("res://Scripts/RunEconomy.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
const Settlement := preload("res://Scripts/RunSettlement.gd")

var checks := 0
var fails := 0
var fixture := "user://economy-test-%s" % Store.new_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, desc: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		printerr("[FAIL ECONOMY] ", desc)

func _fresh(level: int, difficulty: String) -> Game:
	var g := Game.new()
	g.set_level(level, 41, difficulty)
	g.begin_setup(["melan", "kroos"])
	return g

func _kill(g: Game, key := "longmen_patrol") -> Dictionary:
	var c: Dictionary = g.char_by_key.melan
	var enemy: Dictionary = g.spawn_enemy(key, c.pos)
	g.true_damage_enemy(enemy, 999, true, null, "poison")
	return enemy

func _rewards() -> void:
	for mode in Game.DIFFICULTIES:
		var g := _fresh(2, mode)
		check(Vector2i(g.run_lmd, g.run_orundum) == Vector2i.ZERO, mode + " 开局为零")
		var enemy := _kill(g)
		var rewards: Vector2i = Economy.PER_KILL[mode]
		check(Vector2i(g.run_lmd, g.run_orundum) == rewards and not g.enemies.has(enemy), mode + " 无来源真实死亡发放")
		g.kill_enemy(enemy)
		check(Vector2i(g.run_lmd, g.run_orundum) == rewards, mode + " 已移除实例不重复发放")
		g.enter_challenge_domain({"depth": 2, "width": 5, "carryEnemies": false}, null)
		g.leave_challenge_domain("测试转场")
		check(Vector2i(g.run_lmd, g.run_orundum) == rewards, mode + " 转场不发、不清零")
		g.new_game(41)
		check(Vector2i(g.run_lmd, g.run_orundum) == Vector2i.ZERO, mode + " 新局清零")
	var t := _fresh(0, "hard")
	_kill(t, "soldier")
	check(t.difficulty == "easy" and not t.game_over and t.run_lmd == 100 and t.run_orundum == 10, "训练室固定简单，士兵死亡也不胜利")
	var m: Dictionary = t.char_by_key.melan
	t.recruit("melan", {"y": 1, "x": 1})
	m.pos = {"y": 1, "x": 1}
	m.facing = 1
	for x in [2, 3]:
		var enemy: Dictionary = t.spawn_enemy("longmen_patrol", {"y": 1, "x": x})
		enemy.hp = 1
	t.run_tactic(m, m.def.abilities[3])
	t.choose_tactic_dir("front")
	check(t.run_lmd == 300 and t.run_orundum == 30, "一次真实范围攻击击败两个实例，各发一份")
	var summon_enemy: Dictionary = t.spawn_enemy("longmen_patrol", m.pos)
	t.recruit("yanyou", m.pos)
	t.damage_enemy(summon_enemy, 99, {"source": t.char_by_key.yanyou})
	check(t.run_lmd == 400 and t.run_orundum == 40, "召唤物炎佑点燃击败同样计入")
	var final := _fresh(2, "hard")
	_kill(final)
	final.round = final.final_battle_round() - 1
	final.start_round()
	var recorded := []
	final.run_ended.connect(func(earned, won): recorded.append([earned, won]))
	final.true_damage_enemy(final.enemies[0], 999, true, null, "poison")
	final.emit_changed()
	check(final.level_won and final.run_lmd == 400 and final.run_orundum == 40 and recorded == [[40, true]], "最终 Boss 最后一杀先发放，终局通知仅一次")

func _accounts() -> void:
	var path := fixture + "/profiles.json"
	var store := Store.new(path)
	check(store.active_id().is_empty() and store.warning.is_empty(), "首次没有档案时为空且无错误")
	var first := store.ensure_active()
	check(first.ok and first.id == store.active_id() and store.profile(first.id).orundum == 0, "默认档案可启用且余额 0")
	if not first.ok:
		return
	var a: String = first.id
	check(not store.create("默认档案").ok and not store.create(" ").ok and not store.create("坏\n昵称").ok, "拒绝同名、空名和控制字符")
	var b: String = store.create("博士二号").id
	check(a != b and store.active_id() == b and store.profile(b).orundum == 0, "第二个账号稳定独立 ID")
	check(store.rename_profile(a, "博士一号").ok and store.profile(a).nick == "博士一号" and not store.rename_profile(a, "博士二号").ok, "改名保留 ID，拒绝改成他人昵称")
	var reopened := Store.new(path)
	check(reopened.active_id() == b and reopened.profile(a).nick == "博士一号", "新存储实例重载账号和当前选项")
	store.select_profile(a)
	var run := Settlement.new(store, true)
	var g := _fresh(2, "normal")
	g.run_ended.connect(run.finish)
	_kill(g)
	_kill(g)
	check(g.run_orundum == 30 and store.profile(a).orundum == 0 and run.outcome.is_empty(), "仅累积待结算，不提前改余额")
	store.select_profile(b)
	# A directory at the next temp target guarantees a real I/O failure, even for an administrator.
	var inactive: String = (path + ".bak" if store._slot == path else path) + ".tmp"
	DirAccess.make_dir_absolute(inactive)
	g.lose_hp(g.char_by_key.melan, 20)
	check(g.game_over and not g.level_won and run.profile_id == a and run.outcome.payout == 9 and not run.result.ok, "两次普通击杀败北，整局向下取整应入 9；写入失败不假报")
	check(store.profile(a).orundum == 0 and Store.new(path).profile(a).orundum == 0, "I/O 失败不修改内存或最近有效档案")
	g.emit_changed()
	check(not run.result.ok, "重复终局刷新不会偷偷重试")
	DirAccess.remove_absolute(inactive)
	run.retry()
	run.retry()
	check(run.result.ok and store.profile(a).orundum == 9 and store.profile(b).orundum == 0, "安全重试只打给开局绑定的账号")
	reopened = Store.new(path)
	check(reopened.settle(run.run_id, a, 9).ok and reopened.profile(a).orundum == 9 and not reopened.settle(run.run_id, b, 9).ok, "从磁盘重读仍能按 run_id 去重，拒绝串档")
	var disk := FileAccess.get_file_as_string(reopened._slot)
	check(not disk.contains("lmd") and not disk.contains("龙门币") and disk.contains(run.run_id), "余额和去重收据写在同一提交，存档无龙门币")
	var abandoned := Settlement.new(store, true)
	var debug := Settlement.new(store, false)
	debug.finish(500, true)
	check(abandoned.outcome.is_empty() and debug.result.is_empty() and store.profile(b).orundum == 0, "放弃无终局通知、调试终局都不发放")
	var victory := Settlement.new(store, true)
	victory.finish(20, true)
	check(victory.result.ok and store.profile(b).orundum == 20 and store.profile(a).orundum == 9, "正式胜利全额带出，两个账号余额隔离")
	var file := FileAccess.open(store._slot, FileAccess.WRITE)
	file.store_string("见证损坏文件")
	file.close()
	check(not Store.new(path).warning.is_empty() and Store.new(path).profile(a).orundum == 9, "最新副本损坏时回到保留的可读副本并告知")
	var lost := fixture + "/damaged.json"
	file = FileAccess.open(lost, FileAccess.WRITE)
	file.store_string("bad data")
	file.close()
	var damaged := Store.new(lost)
	check(not damaged.ensure_active().ok and FileAccess.get_file_as_string(lost) == "bad data", "两份均无有效数据时不静默清空或覆盖")

func _run() -> void:
	DirAccess.make_dir_absolute(fixture)
	_rewards()
	_accounts()
	for file in DirAccess.get_files_at(fixture):
		DirAccess.remove_absolute(fixture.path_join(file))
	DirAccess.remove_absolute(fixture)
	print("Economy/profile: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
