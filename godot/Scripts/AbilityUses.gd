extends RefCounted
## Public use counters for a single unit. Team-scoped limits belong to its owner.

static func remaining(game: Game, c: Dictionary, ab: Dictionary, team: Dictionary) -> int:
	var key: String = ab.key
	match "%s:%s" % [c.def_key, key]:
		"makiri:a3":
			return int(team.makiri_heal_round != game.round)
		"makiri:a5":
			return maxi(0, team.used_tactic_types.size() - int(team.makiri_dispatches))
		"folivo:a5":
			return 4 - team.hand_discards_this_round.size()
	if ab.get("command", false):
		if ab.get("repeatCommand", false):
			return -1
		return int(c.flags.get("cmd_" + key, -1) != game.round)
	if ab.get("limited", false) or ab.get("oncePerGame", false):
		return int(not team.used_limited.get(c.key + ":" + key, false))
	if ab.get("tactic", false):
		return int(not game.tactic_used(c, ab))
	return -1
