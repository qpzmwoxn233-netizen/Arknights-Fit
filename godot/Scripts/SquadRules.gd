extends RefCounted
## Shared by manual selection, presets and the save boundary. Never touches the RNG.
const NEED := 8
const SUIT_LIMIT := 3
const SUITS := ["S", "H", "C", "D"]
const Cognition := preload("res://Scripts/Cognition.gd")

# A null entitlement list is for catalog and remote roster shape checks.
static func candidates(unlocked: Variant = null) -> Array:
	return GameData.DATA["CHARACTERS"].filter(func(def):
		return not def.get("token", false) and (unlocked == null or not Cognition.is_locked(def.key, unlocked)))

static func by_key() -> Dictionary:
	var defs := {}
	for def in candidates():
		defs[String(def["key"])] = def
	return defs

static func solo_valid(keys: Array, unlocked: Variant = null) -> bool:
	var defs := by_key()
	return valid(keys, unlocked) and not keys.any(func(k): return defs[k].get("coopOnly", false))

static func valid(keys: Array, unlocked: Variant = null) -> bool:
	return roster_error(keys, unlocked).is_empty()

static func invalid_slots(keys: Array) -> Array[int]:
	var slots: Array[int] = []
	slots.assign(inspect_roster(keys).issues.keys())
	return slots

static func inspect_roster(keys: Array, unlocked: Variant = null) -> Dictionary:
	var defs := by_key()
	var seen := {}
	var counts := {"S": 0, "H": 0, "C": 0, "D": 0}
	var issues := {}
	var unusable: Array[int] = []
	var locked: Array[int] = []
	for i in keys.size():
		var key: Variant = keys[i]
		if i >= NEED:
			issues[i] = "编队最多 %d 名干员" % NEED
		elif not key is String or not defs.has(key):
			issues[i] = "干员不可携带"
		elif seen.has(key):
			issues[i] = "%s 重复入队" % defs[key].name
		if issues.has(i):
			unusable.append(i)
			continue
		seen[key] = true
		var suit: String = defs[key].suit
		counts[suit] += 1
		if unlocked != null and Cognition.is_locked(key, unlocked):
			locked.append(i)
			issues[i] = "%s 尚未解锁 · 前往认知模块" % defs[key].name
		elif counts[suit] > SUIT_LIMIT:
			issues[i] = "%s · %s" % [defs[key].name, suit_full_reason(suit)]
	var reason := ""
	if not issues.is_empty():
		var slot: int = issues.keys()[0]
		reason = "第 %d 槽 · %s" % [slot + 1, issues[slot]]
	elif keys.size() != NEED:
		reason = "每支编队必须有 %d 名不同且可携带的干员。" % NEED
	return {"counts": counts, "issues": issues, "unusable": unusable, "locked": locked, "error": reason}

static func suit_full_reason(suit: String) -> String:
	return "%s%s已满，每队最多 %d 名。" % [CardDB.SUIT_SYM[suit], CardDB.SUIT_NAME[suit], SUIT_LIMIT]

static func addition_error(keys: Array, key: String) -> String:
	var def: Dictionary = by_key().get(key, {})
	if def.is_empty() or keys.has(key):
		return "请选择尚未入队的可携带干员。"
	if inspect_roster(keys).counts[def.suit] >= SUIT_LIMIT:
		return suit_full_reason(def.suit)
	return "编队已满，先移除一名干员。" if keys.size() >= NEED else ""

static func roster_error(keys: Array, unlocked: Variant = null) -> String:
	if keys.size() > NEED:
		return "编队最多 %d 名干员" % NEED
	return inspect_roster(keys, unlocked).error

static func suit_summary(counts: Dictionary) -> String:
	var parts := PackedStringArray(["每种花色最多 %d 名" % SUIT_LIMIT])
	for suit in SUITS:
		parts.append("%s %d/%d" % [CardDB.SUIT_SYM[suit], counts[suit], SUIT_LIMIT])
	return "　".join(parts)
