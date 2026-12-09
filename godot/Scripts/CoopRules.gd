extends RefCounted

const DEFAULT_ROSTER := ["melan", "fang", "kroos", "hibisc", "rope", "greyy", "glaze", "snakek"]
const MODULE_LIMIT := 2

static func template_size(template: Array) -> Vector2i:
	var size := Vector2i.ZERO
	for r in template:
		size.x = maxi(size.x, int(r.x))
		size.y = maxi(size.y, int(r.y))
	return size

static func pos_in_region(pos: Dictionary, region: int, size: Vector2i) -> Dictionary:
	return {"x": int(pos.x) + (region % 2) * size.x, "y": int(pos.y) + (region >> 1) * size.y}

static func build_rooms(template: Array, count: int, coop: bool, board: String, wheel: Array) -> Array:
	var result: Array = []
	var size := template_size(template)
	for region in count:
		var prefix := "%s_%d_" % [board, region]
		for source in template:
			var r: Dictionary = source.duplicate(true)
			var pos := pos_in_region(source, region, size)
			r.merge(pos, true)
			r["region"] = region
			r["local_y"] = int(source.y)
			r["local_x"] = int(source.x)
			r["id"] = "%s%d_%d" % [prefix, int(source.y), int(source.x)]
			r["tasks"] = r.get("tasks", [])
			for t in r.tasks:
				t["region"] = region
				if coop:
					t["template_id"] = t.id
					t["id"] = prefix + String(t.id)
					if t.has("guard"):
						t["guard"] = prefix + String(t.guard)
						if t.has("guardName"):
							t["guardName"] = String(t.guardName).replace("%d-%d" % [source.y, source.x], "%d-%d" % [pos.y, pos.x])
				t.merge({"progress": 0, "completed": 0, "done": false, "frozen": false, "guardLocked": t.has("guard")}, true)
				for event in wheel:
					if source.y in event.get("freezeFloors", []):
						t["expiresAt"] = int(event.round)
			if coop:
				for spawn in r.get("spawns", []):
					if spawn is Dictionary and spawn.has("tag"):
						spawn["tag"] = prefix + String(spawn.tag)
			result.append(r)
	return result

static func module_task(region: int, board: String, used: int) -> Dictionary:
	return {"id": "%s_%d_module" % [board, region], "name": "传送模块", "region": region,
		"coop_kind": "module", "need": 1, "limit": MODULE_LIMIT, "progress": int(used >= MODULE_LIMIT),
		"completed": used, "done": used >= MODULE_LIMIT, "frozen": false, "guardLocked": false,
		"contributors": [], "reward": {"t": "module"}}

static func contribution_task(region: int, seats: int, rng: RandomNumberGenerator) -> Dictionary:
	var need := rng.randi_range(2, seats)
	return {"id": "main_%d_contribution" % region, "name": "协作任务", "region": region,
		"coop_kind": "contribution", "need": need, "limit": 1, "progress": 0,
		"completed": 0, "done": false, "frozen": false, "guardLocked": false,
		"contributors": [], "reward": {"t": "contribution", "n": need + 2}}
