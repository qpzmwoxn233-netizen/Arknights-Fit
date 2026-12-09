extends RefCounted

const LIMITS := [0, 5, 15, 30, 50, 75, 105, 140]
const DIFFICULTIES := ["easy", "normal", "hard"]
const Squads := preload("res://Scripts/SquadRules.gd")

static func level(total: int) -> int:
	var tier := 1
	for i in range(1, LIMITS.size()):
		if total < LIMITS[i]:
			break
		tier += 1
	return tier

static func amount(map: int, difficulty: String) -> int:
	if map not in Game.COOP_LEVELS or difficulty not in DIFFICULTIES:
		return 0
	return map + DIFFICULTIES.find(difficulty)

static func snapshot(game, run: String, seat: int, account: String) -> Dictionary:
	var operators := []
	var roster := Squads.by_key()
	for unit in game.chars:
		if unit.on_field and int(unit.seat) == seat and not game.is_summon(unit) and roster.has(unit.def_key) and unit.def_key not in operators:
			operators.append(String(unit.def_key))
	operators.sort()
	return {"run": run, "seat": seat, "account": account, "map": game.level_id,
		"difficulty": game.difficulty, "operators": operators}

static func id(r: Dictionary) -> String:
	return "%s/%d" % [r.run, int(r.seat)]

static func hex(value: Variant, length: int) -> bool:
	return value is String and value.length() == length and value.is_valid_hex_number(false)

static func valid(r: Variant) -> bool:
	if not r is Dictionary or r.size() != 6 or not hex(r.get("run"), 32) or not hex(r.get("account"), 32):
		return false
	if not _integer_in(r.get("seat"), 0, 4) or not _integer_in(r.get("map"), 1, Game.Longspring.ID) or r.get("difficulty") not in DIFFICULTIES:
		return false
	if not r.get("operators") is Array or r.operators.size() > 64:
		return false
	var prev := ""
	for key in r.operators:
		if not key is String or key.length() > 64 or key <= prev:
			return false
		prev = key
	return true

static func _integer_in(n: Variant, low: int, high: int) -> bool:
	return (n is int or n is float) and n >= low and n <= high and int(n) == n

static func credit(data: Dictionary, r: Dictionary) -> bool:
	if not valid(r) or not data.profiles.has(r.account):
		return false
	var rid := id(r)
	if data.trophy_local.has(rid):
		return matches(data.trophy_local[rid], r)
	var cups: Dictionary = data.profiles[r.account].cups
	var award := amount(int(r.map), r.difficulty)
	for key in r.operators:
		cups[key] = int(cups.get(key, 0)) + award
	data.trophy_local[rid] = r.duplicate(true)
	return true

static func matches(a: Variant, b: Dictionary) -> bool:
	# JSON reads numbers as floats. Deep Dictionary equality is type-sensitive.
	return valid(a) and valid(b) and a.run == b.run and a.seat == b.seat and a.account == b.account and a.map == b.map and a.difficulty == b.difficulty and a.operators == b.operators

static func valid_ledger(data: Dictionary) -> bool:
	if not hex(data.get("station"), 32) or not data.get("trophy_host") is Dictionary or not data.get("trophy_local") is Dictionary:
		return false
	var totals := {}
	for account in data.profiles:
		var p: Dictionary = data.profiles[account]
		if not hex(p.get("claim_secret"), 32) or not p.get("cups") is Dictionary:
			return false
		totals[account] = {}
	for rid in data.trophy_local:
		var r: Variant = data.trophy_local[rid]
		if not valid(r) or id(r) != rid or not totals.has(r.account):
			return false
		for key in r.operators:
			totals[r.account][key] = int(totals[r.account].get(key, 0)) + amount(int(r.map), r.difficulty)
	for account in totals:
		var cups: Dictionary = data.profiles[account].cups
		if cups.size() != totals[account].size():
			return false
		for key in totals[account]:
			if cups.get(key) != totals[account][key]:
				return false
	for rid in data.trophy_host:
		var entry: Variant = data.trophy_host[rid]
		if not entry is Dictionary or not valid(entry.get("receipt")) or id(entry.receipt) != rid or not hex(entry.get("owner"), 64) or not hex(entry.get("ticket"), 64) or not entry.get("done") is bool:
			return false
	return true
