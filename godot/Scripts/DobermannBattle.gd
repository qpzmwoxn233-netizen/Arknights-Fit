extends "res://Scripts/BattleScreen.gd"
## Only the lesson route instantiates this screen. The normal battle owns every
## game action. The coach checks the input and the committed state afterwards.
const Scenario := preload("res://Scripts/DobermannScenario.gd")
const Guide := preload("res://Scripts/DobermannGuide.gd")
const MANUAL := preload("res://Scripts/DobermannManual.gd")
const STEPS := [
	["ally", "点【玫兰莎】的头像，看她的攻击力和射程。"],
	["task", "点补给站的【详情】，查明需要占领几次才能领到补给。"],
	["foe", "点【源石虫】查看敌情，击败它就能完成本关。"],
	["core", "点顶部的【核心 HP】，全队共用这条生命，归零就会失败。"],
	["rank", "堆顶是红桃 3，点【黑桃 3】用相同点数接牌。"],
	["move", "黑桃调度了玫兰莎，点【移行】靠近补给站。"],
	["cell", "点高亮的【1-2 补给站】移行一格，让敌人进入射程。"],
	["suit", "堆顶变成黑桃 3，点【黑桃 4】靠相同花色再次调度。"],
	["attack", "待机会放弃这次行动，现在点【攻击】查看射程内的目标。"],
	["hit", "同格距离为零，相邻距离为一，点【源石虫】看它实际扣血。"],
	["supply_card", "源石虫受伤了，打出【黑桃 5】调度补给站里的玫兰莎。"],
	["occupy", "点【占领】选择玫兰莎同格的任务。"],
	["claim", "点任务格【领取补给】，完成一次占领即可获得调度牌和升级牌。"],
	["assign", "手牌负责调度，把方块 4 分给【玫兰莎】，升级区的三张 4 会点亮拔刀斩。"],
	["armed", "打出补给中的【黑桃 6】，试用刚解锁的战术。"],
	["tactic", "点行动栏里的【战术】，查看已激活的招式。"],
	["slash", "选【拔刀斩】，它能斩击一个方向上的敌人。"],
	["front", "源石虫还在前方，点【向前】结算这次斩击。"],
	["end", "点【结束出牌】，观察敌方行动和下一轮抽到的四张牌。"],
	["enemy1", "观察【核心 HP】，敌方行动结束后会自动抽牌。"],
	["pass", "四张新牌都接不上黑桃 6，点行动栏【弃首张并结束出牌】，弃掉方块 2 后交给敌方行动。"],
	["enemy2", "记住新的【弃牌堆顶】，下轮由你独立完成战斗。"],
	["free", "独立演练：守住核心，击败源石虫；招募、前线上限和藏品可在【规则速查】查阅。"],
]
const CARD_STEPS := {"rank":3, "suit":4, "supply_card":5, "armed":6}
const ACTION_STEPS := {"move":"move", "attack":"attack", "occupy":"occupy", "tactic":"tactic"}
const ACTION_CONTROLS := {"move":"Action_move", "attack":"Action_attack", "occupy":"Action_occupy", "tactic":"Action_tactic",
	"slash":"Tactic_a4", "front":"TacticFront", "pass":"StuckPass"}
var step := 0
var guide: Guide
var focus_core: Control
var focus_upgrade: Control
var rejected := 0

func setup(m: Control, _args: Dictionary) -> void:
	super.setup(m, {"official_run":false})
	guide = Guide.new()
	guide.mount(self)
	_sync_guide()

func _configure_solo_game(_args: Dictionary) -> void:
	Scenario.prepare(game)

func _backdrop_path() -> String:
	return Scenario.BACKGROUND

func restart_lesson() -> void:
	App.goto("battle", {"lesson":"dobermann"})

func open_lesson_manual(resume: Callable) -> Control:
	hand_box.cancel_grab()
	var manual := MANUAL.new()
	manual.process_mode = Node.PROCESS_MODE_ALWAYS
	main.add_child(manual)
	manual.setup(main, {"return_to_lesson":resume})
	manual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	manual.tree_exiting.connect(show, CONNECT_ONE_SHOT)
	hide()
	return manual

func stage() -> String:
	return STEPS[step][0]

func _next() -> void:
	step += 1
	if stage() == "rank":
		_refresh_hand()
		_refresh_actions()
	_sync_guide()

func _reading_map() -> bool:
	return stage() in ["ally", "task", "foe", "core"]

func _populate_actions() -> void:
	if not _reading_map():
		super._populate_actions()

func _refresh_hand_glow_block() -> void:
	hand_box.set_glow_blocked(_reading_map() or _presentation_modal_open())

func _refresh_hand() -> void:
	super._refresh_hand()
	var reading := _reading_map()
	hand_box.modulate.a = 0.38 if reading else 1.0
	end_btn.modulate.a = 0.28 if reading else 1.0
	end_btn.focus_mode = Control.FOCUS_NONE if reading else Control.FOCUS_ALL
	hint_label.visible = not reading
	_refresh_hand_glow_block()

func _sync_guide() -> void:
	if guide != null:
		guide.message(STEPS[step][1])
		guide.target = _focus_target()

func _reject(reason := "先完成蓝框中的操作。") -> void:
	rejected += 1
	guide.message(reason + " " + String(STEPS[step][1]))

func _refresh() -> void:
	super._refresh()
	if stage() == "enemy1" and game.round == 2 and game.phase == "play":
		_next()
	elif stage() == "enemy2" and game.round == 3 and game.phase == "play":
		_next()
	else:
		_sync_guide()

func _refresh_top() -> void:
	super._refresh_top()
	for label: Label in top_right.find_children("*", "Label", true, false):
		if label.text == "核心 HP":
			focus_core = label.get_parent().get_parent().get_parent()
			focus_core.name = "LessonCore"
			focus_core.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			App.bind_tap(focus_core, _inspect_core)
			break

func _inspect_core() -> void:
	_open_map_info("共享核心", "全体干员共用 %d / %d HP。受到攻击时核心会扣血，降到零即演练失败。" % [game.core_hp, game.core_max])
	if stage() == "core" and map_info_layer.visible:
		_next()

func _open_unit_details(kind: String, unit: Dictionary) -> void:
	super._open_unit_details(kind, unit)
	if unit_layer.visible and ((stage() == "ally" and kind == "char" and unit.key == "melan") or (stage() == "foe" and kind == "enemy" and game.is_boss_target(unit.uid))):
		_next()

func _open_task_detail(r: Dictionary, task: Dictionary) -> void:
	super._open_task_detail(r, task)
	if stage() == "task" and task.id == Scenario.TASK and task_detail_layer.visible:
		_next()

func _upgrade_char_card(c: Dictionary, cur: Dictionary) -> Control:
	focus_upgrade = super._upgrade_char_card(c, cur)
	return focus_upgrade

func _focus_target() -> Control:
	var key := stage()
	if game.game_over:
		return null
	if key in CARD_STEPS:
		for i in game.hand.size():
			if game.hand[i].rank == CARD_STEPS[key] and game.hand[i].suit == "S":
				return hand_box.card_at(i)
	if key in ACTION_CONTROLS:
		return action_bar.get_node_or_null(NodePath(ACTION_CONTROLS[key]))
	match key:
		"ally": return unit_nodes.get("c:melan")
		"foe", "hit": return unit_nodes.get("e:" + str(game.final_boss_uid))
		"core", "enemy1": return focus_core
		"task", "claim":
			var tile: Control = _fx_rooms[Vector2i(2,1)]
			var details := tile.find_child("TaskDetails", true, false)
			if key == "task":
				return details
			var parent := details.get_parent()
			while parent != tile and not parent is PanelContainer:
				parent = parent.get_parent()
			return parent
		"cell": return _fx_rooms[Vector2i(2,1)]
		"assign": return focus_upgrade if is_instance_valid(focus_upgrade) else null
		"end": return end_btn
	return null

func _on_card_clicked(i: int) -> void:
	if stage() != "free" and i >= 0 and i < game.hand.size():
		var card: Dictionary = game.hand[i]
		if stage() not in CARD_STEPS or card.rank != CARD_STEPS[stage()] or card.suit != "S":
			_reject("花色和点数都接不上，牌留在手里。" if not game.can_play(card) and stage() in CARD_STEPS else "这步先跟随杜宾的指示。")
			return
	super._on_card_clicked(i)

func _dispatch_game_action(method: String, args: Dictionary, solo_action: Callable) -> void:
	# On touch the emulated mouse release still owns the pressed action button.
	# Let the viewport release it before Game.changed rebuilds the action bar.
	if App.touch_ui():
		_commit_input.call_deferred(method, args, solo_action)
	else:
		_commit_input(method, args, solo_action)

func _commit_input(method: String, args: Dictionary, solo_action: Callable) -> void:
	if is_queued_for_deletion() or not is_inside_tree():
		return
	if stage() == "free":
		super._dispatch_game_action(method, args, solo_action)
		return
	if not _expected_input(method, args):
		_reject()
		return
	var prior := stage()
	var hp_before := int(game.enemies[0].hp)
	super._dispatch_game_action(method, args, solo_action)
	if _committed(prior, args, hp_before):
		_next()

func _expected_input(method: String, args: Dictionary) -> bool:
	var key := stage()
	if key in CARD_STEPS:
		return method == "play_card" and game.hand.any(func(card): return card.id == args.card_id and card.suit == "S" and card.rank == CARD_STEPS[key])
	if key in ACTION_STEPS:
		return method == "do_action" and args.kind == ACTION_STEPS[key]
	match key:
		"cell": return method == "choose_move_target" and args.x == 2 and args.y == 1
		"hit": return method == "choose_attack_target" and args.enemy_uid == game.final_boss_uid
		"claim": return method == "choose_occupy_task" and args.task_id == Scenario.TASK
		"assign": return method == "assign_upgrade" and args.char_key == "melan"
		"slash": return method == "choose_tactic" and args.ability_key == "a4"
		"front": return method == "choose_tactic_dir" and args.direction == "front"
		"end": return method == "end_play_phase"
		"pass": return method == "stuck_pass" and args.card_id == game.hand[0].id
	return false

func _committed(key: String, args: Dictionary, prior_hp: int) -> bool:
	var pending_type: String = game.pending.type if game.pending != null else ""
	if key in CARD_STEPS:
		return pending_type == "action" and game.discard.back().id == args.card_id
	match key:
		"move": return pending_type == "moveTarget"
		"cell": return game.pos_name(game.char_by_key.melan.pos) == "1-2"
		"attack": return pending_type == "attackTarget"
		"hit", "front": return game.enemies[0].hp < prior_hp
		"occupy": return pending_type == "occupyTarget"
		"claim": return game.rooms[1].tasks[0].done and not game.pending_upgrades.is_empty()
		"assign": return game.active(game.char_by_key.melan, "a4")
		"tactic": return pending_type == "tacticPick"
		"slash": return pending_type == "tacticDir"
		"end": return game.phase == "enemy"
		"pass": return game.phase == "enemy" and game.discard.back().id == args.card_id
	return false

func _modal_over() -> void:
	var body := _modal_root(740)
	body.add_child(App.title("教学结算 · " + ("演练通过" if game.level_won else "核心崩解"), 32, App.GOLD))
	body.add_child(App.body_label("第 %d 轮　　核心 HP %d / %d　　通关奖杯 0" % [game.round, game.core_hp, game.core_max], 19))
	body.add_child(App.body_label("源石虫已被击败，可以用相同的牌序再次演练。" if game.level_won else "重练将从集合点与红桃 3 堆顶开始。", 16))
	var row := HBoxContainer.new()
	body.add_child(row)
	var again := App.button("重新演练", 18, true)
	again.pressed.connect(restart_lesson)
	row.add_child(again)
	var back := App.button("返回选关", 18)
	back.pressed.connect(func(): App.goto("levels"))
	row.add_child(back)
