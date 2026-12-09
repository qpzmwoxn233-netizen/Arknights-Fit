extends RefCounted
## Test-only progression through the supported store entry points.
const Store := preload("res://Scripts/ProfileStore.gd")
const Route := Store.Cognition
const HISTORICAL_ROSTER := ["melan", "fang", "kroos", "hibisc", "rope", "greyy", "platinum", "wayfarer"]

static func unlock_through(store: Store, id: String, last: int, open_boxes := false) -> bool:
	var current: Dictionary = store.profile(id).cognition
	var cost := 0
	for index in range(int(current.stations), last + 1):
		var station: Dictionary = Route.STATIONS[index]
		cost += int(station.cost) - int(station.get("refund", 0))
	# A refund at the final station requires its full price up front.
	if int(current.stations) <= last:
		cost += int(Route.STATIONS[last].get("refund", 0))
	if cost > 0 and not store.settle(Store.new_id(), id, cost).ok:
		return false
	for index in range(int(current.stations), last + 1):
		if not store.unlock_cognition_station(id, index).ok:
			return false
	if open_boxes:
		current = store.profile(id).cognition
		for index in range(current.opened.size(), current.opened.size() + int(current.boxes)):
			if not store.open_cognition_box(id, index).ok:
				return false
	return true
