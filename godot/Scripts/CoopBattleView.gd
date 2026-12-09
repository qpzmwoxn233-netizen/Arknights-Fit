extends RefCounted
## Seat-filtered data consumed by the shared battle renderer.

const PUBLIC_FIELDS := [
	"play_mode", "coop_seats", "coop_slots", "coop_team",
	"level_id", "difficulty", "round", "core_hp", "core_max", "rooms", "chars",
	"enemies", "relics", "setup_pick", "roster", "landing_pos", "map_seed",
	"presentation_board", "run_lmd", "run_orundum", "dispatch_progress",
	"wheel_fired", "in_challenge", "arena_name", "level_won", "game_over",
	"used_limited", "used_tactic_types", "makiri_dispatches", "makiri_heal_round", "first_recruit_key",
	"shared_upgrade_enabled", "shared_upgrade_cards", "turn_flags", "makiri_first_paid", "current_rank",
	"longspring",
]

static func capture(game: Game, hand: Array, top: Dictionary, controls_choice: bool, ended: bool, viewer_slot := 0) -> Dictionary:
	var snapshot := {}
	var team := game.coop_team_state(viewer_slot if viewer_slot > 0 else game.coop_team)
	for field in PUBLIC_FIELDS:
		snapshot[field] = team.get(field, game.get(field))
	if viewer_slot > 0:
		snapshot.coop_team = viewer_slot
		snapshot.chars = game.chars.filter(func(c): return c.get("on_field", false) or c.get("seat") == viewer_slot)
		snapshot.landing_pos = game.coop_spawn(viewer_slot)
	snapshot["hand"] = hand
	snapshot["discard"] = game.discard
	snapshot["projected_top"] = top
	snapshot["draw_count"] = game.draw_deck.size()
	snapshot["logs"] = game.logs
	snapshot["phase"] = "play" if game.phase == "dispatch" and not controls_choice else game.phase
	var candidates: Array = team.get("setup_choices", game.setup_choices)
	snapshot["setup_keys"] = candidates.map(func(c): return c.key) if game.phase == "setup" else []
	snapshot["pending"] = team.get("pending", game.pending) if controls_choice else null
	snapshot["modal"] = team.get("modal", game.modal) if controls_choice else null
	snapshot["pending_upgrades"] = team.get("pending_upgrades", game.pending_upgrades) if controls_choice else []
	var rewards: Array = game.coop_rewards.get(viewer_slot, [])
	if not rewards.is_empty():
		snapshot.pending_upgrades = rewards
		snapshot.modal = {"type": "upgrade"}
		snapshot.pending = null
	var assist: Dictionary = team.get("assist", game.assist)
	snapshot["assist"] = {"actor": assist.get("actor", ""), "mode": assist.get("mode", "")}
	snapshot["hand_discards"] = team.get("hand_discards_this_round", game.hand_discards_this_round)
	snapshot["turn_ended"] = ended
	var result := snapshot.duplicate(true)
	# A teammate's board stats are public. Its relic inventory stays with its owner.
	for c in result.chars:
		if c.on_field and c.seat != result.coop_team:
			c["snapshot_atk"] = game.atk_of(game.char_by_key[c.key])
			var owner := game.coop_team_state(c.seat)
			var remaining := {}
			var abilities: Array = c.def.abilities.duplicate()
			var equipment := game.equip_tactic(c)
			if not equipment.is_empty():
				abilities.append(equipment)
			for ab in abilities:
				var uses := preload("res://Scripts/AbilityUses.gd").remaining(game, c, ab, owner)
				if uses >= 0:
					remaining[ab.key] = uses
			c["snapshot_uses"] = remaining
	return result

static func apply(game: Game, snapshot: Dictionary, allow_choices := true) -> void:
	for field in PUBLIC_FIELDS:
		# Preserve collection identity when the map has not changed.
		if game.get(field) != snapshot[field]:
			var value = snapshot[field]
			game.set(field, value.duplicate(true) if value is Array or value is Dictionary else value)
	game.LEVEL = game.LEVELS[str(game.level_id)]
	var board_number := game.presentation_board
	game._index_rooms()
	game.presentation_board = board_number
	game.char_by_key.clear()
	for c in game.chars:
		game.char_by_key[c.key] = c
	game.setup_choices = snapshot.setup_keys.map(func(key): return game.char_by_key[key])
	game.hand = snapshot.hand.duplicate(true)
	game.discard = snapshot.discard.duplicate(true)
	game.draw_deck = []
	game.draw_deck.resize(int(snapshot.draw_count))
	_apply_logs(game, snapshot.logs)
	game.phase = snapshot.phase
	game.pending = snapshot.pending.duplicate(true) if allow_choices and snapshot.pending != null else null
	if game.pending != null and game.pending.get("kind", game.pending.get("type", "")) == "coopTeleport":
		game.pending["type"] = "coopTeleport"
		var cells: Array = []
		for target in game.pending.targets:
			var pos: Dictionary = target.get("pos", target)
			cells.append({"y":int(pos.get("y", pos.get("floor"))), "x":int(pos.get("x", pos.get("col")))})
		game.pending.targets = cells
	game.modal = snapshot.modal.duplicate(true) if allow_choices and snapshot.modal != null else null
	game.pending_upgrades = snapshot.pending_upgrades.duplicate(true) if allow_choices else []
	game.assist = snapshot.assist.duplicate()
	game.hand_discards_this_round = snapshot.hand_discards.duplicate()
	if game.pending != null and game.pending.has("rooms"):
		game.pending["rooms"] = game.rooms

static func _apply_logs(game: Game, entries: Array) -> void:
	if game.logs == entries:
		return
	var shared := mini(game.logs.size(), entries.size())
	# Reuse the overlapping entries so the scrolling log can append in place.
	while shared > 0 and game.logs.slice(-shared) != entries.slice(0, shared):
		shared -= 1
	var updated: Array = game.logs.slice(-shared) if shared > 0 else []
	updated.append_array(entries.slice(shared).duplicate(true))
	game.logs = updated
