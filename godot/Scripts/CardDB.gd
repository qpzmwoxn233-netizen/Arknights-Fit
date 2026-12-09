class_name CardDB
extends RefCounted
## 升级牌「CD」牌型匹配器（cd.js 的 GDScript 移植）

const SUIT_SYM := {"S": "♠", "H": "♥", "D": "♦", "C": "♣"}
const SUIT_COLOR_HEX := {"S": "7fb2f0", "H": "f28aa8", "D": "f0a95e", "C": "6fd08c"}
const SUIT_NAME := {"S": "黑桃", "H": "红桃", "D": "方片", "C": "梅花"}

static func is_red(card: Dictionary) -> bool:
	return card["suit"] == "H" or card["suit"] == "D"

static func is_black(card: Dictionary) -> bool:
	return card["suit"] == "S" or card["suit"] == "C"

static func _weight(t: Dictionary) -> int:
	if t.has("r"):
		return 0
	if t.has("cls"):
		return 1
	if t.has("color") or t.has("suit"):
		return 2
	if t.has("v"):
		return 3
	return 4

static func _token_fits(card: Dictionary, tok: Dictionary, vars: Dictionary) -> bool:
	if tok.has("suit") and card["suit"] != tok["suit"]:
		return false
	var color: String = tok.get("color", "")
	if color == "red" and not is_red(card):
		return false
	if color == "black" and not is_black(card):
		return false
	var rank := int(card["rank"])
	if tok.has("r") and rank != int(tok["r"]):
		return false
	if tok.has("cls"):
		var cls: String = tok["cls"]
		if cls == "A" and not (rank >= 1 and rank <= 3):
			return false
		if cls == "B" and not (rank >= 4 and rank <= 5):
			return false
		if cls == "C" and rank != 6:
			return false
	if tok.has("v"):
		var v: String = tok["v"]
		var mul := int(tok.get("mul", 1))
		var add := int(tok.get("add", 0))
		var base := (float(rank) - float(add)) / float(mul)
		if absf(base - round(base)) > 0.0001 or base < 1.0 or base > 6.0:
			return false
		if vars.has(v) and int(round(base)) != int(vars[v]):
			return false
	return true

static func _solve(cards: Array, tokens: Array, order: Array, depth: int,
		used: Array, vars: Dictionary, chosen: Array) -> bool:
	if depth == order.size():
		return true
	var ti: int = order[depth]
	var tok: Dictionary = tokens[ti]
	for k in cards.size():
		if used[k]:
			continue
		if not _token_fits(cards[k], tok, vars):
			continue
		used[k] = true
		chosen[ti] = k
		var added: Array = []
		if tok.has("v") and not vars.has(tok["v"]):
			var mul := int(tok.get("mul", 1))
			var add := int(tok.get("add", 0))
			var base := int(round((float(cards[k]["rank"]) - float(add)) / float(mul)))
			vars[tok["v"]] = base
			added.append(tok["v"])
		if _solve(cards, tokens, order, depth + 1, used, vars, chosen):
			return true
		for key in added:
			vars.erase(key)
		chosen[ti] = -1
		used[k] = false
	return false

## 返回 {ok: bool, picks: Array[card], vars: Dictionary, sum: int}
static func check(cards: Array, spec) -> Dictionary:
	if spec == null or (spec is Dictionary and (spec.is_empty() or spec.get("empty", false))):
		return {"ok": true, "picks": [], "vars": {}}
	var s: Dictionary = spec

	if s.has("withPair"):
		# Non-token CD keeps its own rule and adds a disjoint pair. A full-zone sum
		# still sees every card; the pair is a condition, not a subtraction.
		var base_spec: Dictionary = s["withPair"]
		for i in cards.size():
			for j in range(i + 1, cards.size()):
				if cards[i]["rank"] != cards[j]["rank"]:
					continue
				var candidates := cards.duplicate()
				candidates.remove_at(j)
				candidates.remove_at(i)
				var matched := check(cards if base_spec.has("sumMin") or base_spec.has("sumMultiple") else candidates, base_spec)
				if matched["ok"]:
					matched["picks"].append_array([cards[i], cards[j]])
					return matched
		return {"ok": false, "picks": [], "vars": {}}

	if s.has("sumMin") or s.has("sumMultiple"):
		var sum := 0
		for c in cards:
			sum += int(c["rank"])
		var divisor := int(s.get("sumMultiple", 1))
		var ok := sum >= int(s.get("sumMin", 0)) and divisor > 0 and sum % divisor == 0
		return {"ok": ok, "picks": [], "vars": {}, "sum": sum}

	if s.has("anyOf"):
		for sub in s["anyOf"]:
			var r := check(cards, sub)
			if r["ok"]:
				return r
		return {"ok": false, "picks": [], "vars": {}}

	if s.has("allOf"):
		var picks: Array = []
		for sub in s["allOf"]:
			var r2 := check(cards, sub)
			if not r2["ok"]:
				return {"ok": false, "picks": [], "vars": {}}
			for p in r2["picks"]:
				if picks.find(p) < 0:
					picks.append(p)
		return {"ok": true, "picks": picks, "vars": {}}

	if s.has("distinctRanks") or s.has("minDistinctRanks"):
		var ranks := {}
		for c in cards:
			if not ranks.has(c["rank"]):
				ranks[c["rank"]] = c
			if (ranks.size() >= int(s["minDistinctRanks"]) if s.has("minDistinctRanks") else ranks.size() == int(s["distinctRanks"])):
				return {"ok": true, "picks": ranks.values().slice(0, int(s.get("minDistinctRanks", ranks.size()))), "vars": {}}
		return {"ok": false, "picks": [], "vars": {}}

	if s.has("count"):
		var pool: Array = []
		for c in cards:
			var color: String = s.get("color", "")
			if color == "red" and not is_red(c):
				continue
			if color == "black" and not is_black(c):
				continue
			if s.has("suit") and c["suit"] != s["suit"]:
				continue
			var cls: String = s.get("cls", "")
			if cls == "A" and int(c["rank"]) > 3:
				continue
			if cls == "B" and not (int(c["rank"]) >= 4 and int(c["rank"]) <= 5):
				continue
			if cls == "C" and int(c["rank"]) != 6:
				continue
			if s.has("rank") and int(c["rank"]) != int(s["rank"]):
				continue
			pool.append(c)
		return {"ok": pool.size() >= int(s["count"]), "picks": pool.slice(0, int(s["count"])), "vars": {}}

	if s.has("tokens"):
		var tokens: Array = s["tokens"]
		var order: Array = []
		for i in tokens.size():
			order.append(i)
		order.sort_custom(func(a, b): return _weight(tokens[a]) < _weight(tokens[b]))
		var used := []
		used.resize(cards.size())
		used.fill(false)
		var chosen := []
		chosen.resize(tokens.size())
		chosen.fill(-1)
		var vars := {}
		if not _solve(cards, tokens, order, 0, used, vars, chosen):
			return {"ok": false, "picks": [], "vars": {}}
		var picks2: Array = []
		for ci in chosen:
			if ci >= 0:
				picks2.append(cards[ci])
		return {"ok": true, "picks": picks2, "vars": vars}

	return {"ok": true, "picks": [], "vars": {}}

## 无限升级：最多能凑出几次
static func count_matches(cards: Array, spec, limit := 12) -> int:
	if spec == null or (spec is Dictionary and not (spec.has("tokens") or spec.has("count") or spec.has("distinctRanks") or spec.has("withPair"))):
		return 0
	var pool: Array = cards.duplicate()
	var n := 0
	while n < limit:
		var r := check(pool, spec)
		if not r["ok"]:
			break
		n += 1
		var picks: Array = r["picks"]
		if picks.is_empty():
			break
		for p in picks:
			var idx := pool.find(p)
			if idx >= 0:
				pool.remove_at(idx)
		if pool.is_empty():
			break
	return n

static func add_pair(spec: Dictionary) -> Dictionary:
	if spec.has("tokens") or spec.is_empty() or spec.get("empty", false):
		var tokens: Array = spec.get("tokens", []).duplicate()
		tokens.append_array([{"v": "X"}, {"v": "X"}])
		return {"tokens": tokens}
	if spec.has("anyOf"):
		return {"anyOf": spec["anyOf"].map(func(part): return add_pair(part))}
	return {"withPair": spec}

static func _tok_text(t: Dictionary) -> String:
	var s := ""
	if t.has("r"):
		s = str(int(t["r"]))
	elif t.has("cls"):
		s = t["cls"]
	elif t.has("v"):
		var multiplier := int(t.get("mul", 1))
		s = (str(multiplier) if multiplier != 1 else "") + String(t["v"])
		if int(t.get("add", 0)) != 0:
			var a := int(t["add"])
			s += ("+" if a > 0 else "") + str(a)
	else:
		s = "X"
	if t.has("suit"):
		s = SUIT_SYM[t["suit"]] + s
	return s

static func text(spec) -> String:
	if spec == null or (spec is Dictionary and (spec.is_empty() or spec.get("empty", false))):
		return "无"
	var s: Dictionary = spec
	if s.has("anyOf"):
		var parts: Array = []
		for sub in s["anyOf"]:
			parts.append(text(sub))
		return " / ".join(parts)
	if s.has("allOf"):
		var parts2: Array = []
		var marks := ["①", "②", "③"]
		var i := 0
		for sub in s["allOf"]:
			parts2.append("CD" + marks[i] + " " + text(sub))
			i += 1
		return " + ".join(parts2)
	if s.has("withPair"):
		return text(s["withPair"]) + " + X  X"
	if s.has("sumMultiple") and int(s.get("sumMin", 0)) == 1:
		return "总点数为 " + str(s["sumMultiple"]) + " 的正倍数"
	if s.has("sumMin"):
		return "点数之和 ≥ " + str(int(s["sumMin"]))
	if s.has("sumMultiple"):
		return "总点数为偶数" if int(s["sumMultiple"]) == 2 else "总点数为 " + str(s["sumMultiple"]) + " 的倍数"
	if s.has("tokens"):
		var parts3: Array = []
		for t in s["tokens"]:
			parts3.append(_tok_text(t))
		return "  ".join(parts3)
	if s.has("distinctRanks") or s.has("minDistinctRanks"):
		return "X  ".repeat(int(s.get("minDistinctRanks", s.get("distinctRanks", 0)))).strip_edges() + "（点数各不相同）"
	if s.has("count"):
		var extra := ""
		if s.get("color", "") == "red":
			extra = "红色牌"
		elif s.get("color", "") == "black":
			extra = "黑色牌"
		elif s.has("suit"):
			extra = SUIT_SYM[s["suit"]] + "牌"
		elif s.has("cls"):
			var cls: String = s["cls"]
			extra = cls + "（" + ("1~3" if cls == "A" else ("4~5" if cls == "B" else "6")) + "）"
		else:
			extra = "牌"
		return str(int(s["count"])) + " 张" + extra
	return "—"
