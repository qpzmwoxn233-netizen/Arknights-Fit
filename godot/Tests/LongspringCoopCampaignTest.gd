extends SceneTree
## Reproducible two-seat takeover playthrough. A defeat is a recorded outcome.
## Run with user arguments <difficulty> <map seed>.

const Session := preload("res://Scripts/CoopSession.gd")
const Rules := preload("res://Scripts/Longspring.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var difficulty := args[0] if args.size() > 0 else "normal"
	var map_seed := int(args[1]) if args.size() > 1 else 18
	seed(7091)
	var session := Session.new()
	for slot in [1, 2]:
		session.add_seat(slot, "演练%d" % slot, true)
	if not session.start(Rules.ID, difficulty, map_seed):
		quit(1)
		return
	var game: Game = session.game
	game.log_added.connect(func(entry): print("EVENT ", entry.text))
	print("START coop difficulty=", difficulty, " seed=", map_seed, " global_rng=7091 roster=",
		Session.Rules.DEFAULT_ROSTER, " deployed=", game.chars.filter(func(c): return c.on_field).map(func(c): return c.key))
	var active := 0
	var entry := {}
	for i in 12000:
		session.advance()
		var current := int(game.longspring.active)
		if active != current or (active > 0 and session.stage == "over"):
			if active > 0:
				_trace_leave(game, active, entry)
			if current > 0 and session.stage != "over":
				entry = _trace_entry(game, current)
			active = current
		if session.stage == "over":
			break
	print("SETTLEMENT stage=", session.stage, " win=", game.level_won, " boss=", game.in_challenge,
		" round=", game.round, " hp=", game.core_hp, " sand=", game.longspring.balance, " nodes=", game.longspring.entered)
	quit(0 if session.stage == "over" else 1)

func _trace_entry(game: Game, id: int) -> Dictionary:
	var node: Dictionary = game.longspring.nodes[id]
	print("ENTER #", id, " ", node.template, " ", node.route, " sand=", game.longspring.balance,
		" round=", game.round, " core=", game.core_hp, " enemies=",
		game.enemies.map(func(e): return [e.key, e.region, e.hp, game.enemy_attack_value(e), e.def.upgrade]))
	return {"sand":game.longspring.balance, "core":game.core_hp}

func _trace_leave(game: Game, id: int, entry: Dictionary) -> void:
	print("LEAVE #", id, " ", game.longspring.nodes[id].template, " sand=", game.longspring.balance,
		" completed_rounds=", int(entry.sand) - int(game.longspring.balance), " core=", game.core_hp,
		" core_net_loss=", int(entry.core) - game.core_hp, " done=", game.longspring.nodes[id].done)
