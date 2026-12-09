extends RefCounted
## One private board and two independently stacked decks. All later draws,
## task rewards, combat and victory pass through the normal Game methods.
const LEVEL_ID := -2
const TASK := "training_ammo"
const BACKGROUND := "res://Assets/Presentation/SAbilityTest/dobermann_ceo.webp"
const PORTRAIT := "res://Assets/Presentation/SAbilityTest/dobermann_instructor.webp"

static func prepare(g: Game) -> void:
	g.level_id = LEVEL_ID
	g.LEVEL = {"name": "杜宾实战教学", "coreHp": 12, "slugDrop": false,
		"rooms": [
			{"x":1, "y":1, "name":"集合点", "recruit":true},
			{"x":2, "y":1, "name":"补给站", "tasks":[{"id":TASK, "name":"领取补给",
				"need":1, "limit":1, "reward":{"t":"ammo", "draw":1, "upgrade":1}}]},
			{"x":3, "y":1, "name":"观察区"}]}
	g._rules_rng = RandomNumberGenerator.new()
	g._rules_rng.seed = 12071024
	g.roster = ["melan"]
	g.new_game()
	g.setup_choices.clear()
	g.logs.clear()
	g.draw_deck.append(g.discard.pop_back())
	g.discard = [_take(g.draw_deck, "H3")]
	_stack(g.draw_deck, ["S3", "S4", "S5", "S6", "D2", "C1", "H4", "D5", "S2", "S1", "S5", "S6"])
	g.recruit("melan")
	var unit: Dictionary = g.char_by_key.melan
	unit.upgrade = [_take(g.upg_deck, "H4"), _take(g.upg_deck, "C4")]
	g.refresh_char(unit)
	_stack(g.upg_deck, ["D4", "C1", "D2", "H3", "S4"])
	g.spawn_enemy("slug", {"x":3, "y":1}, true, "", true)
	g.phase = "play"
	g.round = 1
	g.draw(3)
	g.log_line("杜宾：占领补给站，守住核心，击败观察区的源石虫。", "sys")

static func _take(deck: Array, code: String) -> Dictionary:
	for i in deck.size():
		if deck[i].suit == code.left(1) and deck[i].rank == int(code.right(1)):
			return deck.pop_at(i)
	assert(false, "Missing lesson card " + code)
	return {}

static func _stack(deck: Array, order: Array) -> void:
	var packet := []
	for code in order:
		packet.push_front(_take(deck, code))
	deck.append_array(packet)
