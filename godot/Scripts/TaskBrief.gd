extends RefCounted
## 只读任务信息，对应 Game.gd::give_task_reward；不执行奖励或更改 pending。

static func frequency(task: Dictionary) -> String:
	if task.get("infinite", false):
		return "无限任务 · 每次完成后进度归零，可重复完成"
	var limit := int(task.get("limit", 1))
	var kind := {1: "一次性任务", 2: "二次任务", 3: "三次任务"}.get(limit, "%d 次任务" % limit)
	return "%s · 已完成 %d / %d 次" % [kind, int(task.get("completed", 0)), limit]

static func requirement(task: Dictionary) -> String:
	var need := int(task.get("need", 1))
	var progress := int(task.get("progress", 0))
	var completed := "（已完成）" if task.get("done", false) else ""
	var lines := PackedStringArray([
		"在此房间执行「占领」，每累计 %d 点任务进度后结算一次奖励。" % need,
		"当前进度：%d / %d%s" % [progress, need, completed],
	])
	if int(task.get("limit", 1)) > 1:
		lines.append("完成一次后重置进度；达上限后无法再占领。")
	if task.has("guard"):
		var guard := String(task.get("guardName", "指定初始守卫"))
		lines.append("须击败%s才开放（%s）；调离守卫不会解锁。" % [guard, "未击败" if task.get("guardLocked", true) else "已击败"])
	if task.has("expiresAt"):
		lines.append("T%d 开始冻结未完成任务，不影响通行。%s" % [int(task["expiresAt"]), "当前已冻结。" if task.get("frozen", false) else ""])
	return "\n".join(lines)

static func reward(reward_data) -> String:
	if reward_data == null:
		return "无额外奖励。"
	match reward_data.get("t", ""):
		"upgrade":
			return "抽取 %d 张升级牌，并分配到升级区。" % int(reward_data["n"])
		"draw":
			return "立即抽取 %d 张调度牌。" % int(reward_data["n"])
		"ammo":
			return "立即抽取 %d 张调度牌和 %d 张升级牌，可当轮出牌并分配升级。" % [int(reward_data["draw"]), int(reward_data["upgrade"])]
		"heal":
			return "立即恢复核心 %d HP。即使核心满血也消耗一次任务次数。" % int(reward_data["n"])
		"prepare":
			return "T%d 进入封港闸廊时自动恢复核心 %d HP，并在常规抽牌前额外抽取 %d 张调度牌。" % [int(reward_data["round"]), int(reward_data["n"]), int(reward_data["draw"])]
		"recruit":
			return "从最多 2 名随机出现的可招募角色中选择 1 名，在招募位域登场。特定藏品可增加候选；若前线已满，需要先选一名在场角色退役。"
		"relic":
			return "从最多 2 件随机出现的未持有藏品中选择 1 件。若选中装备类藏品，还需指定装备角色。"
		"recruitAll":
			return "从全部符合条件的可招募角色中选择 1 名，在招募位域登场。若前线已满，需要先选一名在场角色退役。"
		"relicAll":
			return "从全部未持有的藏品中选择 1 件。若选中装备类藏品，还需指定装备角色。"
		"logistics":
			return "抽 10 张调度牌，再抽 10 张升级牌并分配。"
		"spawnAll":
			return "从所有敌人类型中选择 1 名，生成到当前任务房间。"
		"healAll":
			return "将我方核心 HP 恢复至上限。"
		"challenge":
			var domain: Dictionary = reward_data.get("domain", {"depth": 2, "width": 5, "carryEnemies": true})
			var w := int(domain.get("width", 5))
			var text := "进入 %d 层 × %d 格的挑战领域，所有我方角色从 1-1 出发。" % [int(domain.get("depth", 1)), w]
			if domain.get("carryEnemies", false):
				text += "主地图上仍存活的敌人会转移到挑战领域的 1-%d。" % w
			return text
	return "暂无此奖励的说明。"
