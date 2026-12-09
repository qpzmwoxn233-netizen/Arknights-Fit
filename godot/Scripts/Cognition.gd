extends RefCounted
## The station indices and the order of the box pool are part of the persisted route.
const BOX_POOL := ["kaleido", "makiri", "istina", "yunji"]
const BOX_REFUND := 35
const STATIONS := [
	{"cost": 40, "operator": "platinum"},
	{"cost": 55, "box": true},
	{"cost": 65, "operator": "folivo"},
	{"cost": 70, "refund": 25},
	{"cost": 80, "operator": "chen"},
	{"cost": 90, "box": true},
	{"cost": 100, "operator": "wayfarer"},
	{"cost": 110, "box": true},
	{"cost": 120, "operator": "fengxu"},
	{"cost": 130, "refund": 40},
	{"cost": 140, "box": true},
	{"cost": 75, "box": true},
]

static func is_locked(key: String, unlocked: Array) -> bool:
	if key in unlocked:
		return false
	return key in BOX_POOL or STATIONS.any(func(station): return station.get("operator") == key)

static func fresh(seed_value: String) -> Dictionary:
	return {"seed": seed_value, "stations": 0, "boxes": 0, "opened": [],
		"pool": BOX_POOL.duplicate(), "unlocked": []}

static func reward_station(state: Dictionary, station: Dictionary) -> void:
	state.stations = int(state.stations) + 1
	if station.has("operator"):
		state.unlocked.append(station.operator)
		state.unlocked.sort()
	if station.get("box", false):
		state.boxes = int(state.boxes) + 1

static func draw_box(state: Dictionary) -> String:
	var key := ""
	if not state.pool.is_empty():
		var digest := ("%s/%d" % [state.seed, state.opened.size()]).sha256_text()
		var index := digest.left(8).hex_to_int() % int(state.pool.size())
		key = state.pool.pop_at(index)
		state.unlocked.append(key)
		state.unlocked.sort()
	state.boxes = int(state.boxes) - 1
	state.opened.append(key)
	return key

static func receipt_id(account: String, kind: String, index: int) -> String:
	return ("%s/cognition/%s/%d" % [account, kind, index]).sha256_text().left(32)
