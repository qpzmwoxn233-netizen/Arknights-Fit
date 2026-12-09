extends Control
## Shared briefing for a manual roster or a validated preset; the battle gets only a copy.
const Rules := preload("res://Scripts/SquadRules.gd")
const View := preload("res://Scripts/SquadView.gd")
const Picker := preload("res://Scripts/SquadPicker.gd")
const NEED := Rules.NEED
var level := 1
var difficulty := "easy"
var official_run := true
var map_seed := -1
var profile_id := ""
var preset_id := ""
var manual := true
var chars: Array = []
var picked: Array = []
var body: VBoxContainer
var picker: Picker
var go_btn: Button
var grid: GridContainer
var feedback: Label
var choices: HBoxContainer
var manual_tab: Button
var preset_tab: Button

func setup(_main: Control, args: Dictionary) -> void:
	official_run = bool(args.get("official_run", true))
	level = int(args.get("level", 1))
	difficulty = Game.normalize_difficulty(level, String(args.get("difficulty", "easy")))
	map_seed = int(args.get("map_seed", -1))
	profile_id = Profiles.store.active_id()
	var unlocked := Profiles.store.unlocked_operators(profile_id)
	chars = Rules.candidates(unlocked).filter(func(c): return not c.get("coopOnly", false))
	var pre: Variant = args.get("pick")
	if pre is String or pre is Array:
		var keys := Array(pre.split(",", false)) if pre is String else Array(pre)
		var defs := {}
		for candidate in chars:
			defs[candidate.key] = candidate
		for k in keys:
			if picked.size() < NEED and not picked.has(k) and defs.has(k):
				picked.append(k)
	var squads := Profiles.store.squads(profile_id)
	manual = bool(args.get("manual", squads.is_empty() or pre is String))
	preset_id = String(args.get("preset_id", ""))
	if not squads.has(preset_id):
		preset_id = ""
		for id in squads:
			if Rules.solo_valid(squads[id].keys, unlocked):
				preset_id = id
				break
		if preset_id.is_empty() and not squads.is_empty():
			preset_id = squads.keys()[0]
	var col := View.page(self)
	col.add_child(App.latin("RHODES ISLAND  /  DEPLOYMENT DOSSIER", 11, App.DIM))
	var header := HBoxContainer.new()
	col.add_child(header)
	var back := App.button("← 返回", 15)
	back.pressed.connect(func(): App.goto("levels", {"level": level, "difficulty": difficulty, "official_run": official_run}))
	header.add_child(back)
	var title := App.title("携带干员", 31)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var labels := ["罗德岛训练室", "切尔诺伯格", "龙门外环"]
	var mission: String = Game.Longspring.LEVEL.name if level == Game.Longspring.ID else (labels[level] if level >= 0 and level < labels.size() else "切尔诺伯格")
	header.add_child(App.make_label(mission + ("　·　难度 · " + Game.DIFFICULTY_NAMES[difficulty] if level > 0 else ""), 16, App.GOLD))
	choices = HBoxContainer.new()
	col.add_child(choices)
	preset_tab = App.button("预设编队", 16)
	preset_tab.toggle_mode = true
	preset_tab.pressed.connect(func(): _mode(false))
	choices.add_child(preset_tab)
	manual_tab = App.button("手动选择", 16)
	manual_tab.toggle_mode = true
	manual_tab.pressed.connect(func(): _mode(true))
	choices.add_child(manual_tab)
	if not profile_id.is_empty():
		var manage := App.button("管理编队", 15)
		manage.pressed.connect(_manage)
		choices.add_child(manage)
	col.add_child(App.hline(App.LINE2))
	body = View.column(col)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var foot := HBoxContainer.new()
	col.add_child(foot)
	feedback = App.make_label("", 15, App.DIM)
	feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(feedback)
	go_btn = App.button("开始挑战", 17, true)
	go_btn.custom_minimum_size = Vector2(190, 50)
	go_btn.pressed.connect(_start)
	foot.add_child(go_btn)
	_mode(manual)

func _mode(use_manual: bool) -> void:
	manual = use_manual
	View.clear(body)
	picker = null
	grid = null
	preset_tab.set_pressed_no_signal(not manual)
	manual_tab.set_pressed_no_signal(manual)
	preset_tab.text = "✓ 预设编队" if not manual else "预设编队"
	manual_tab.text = "✓ 手动选择" if manual else "手动选择"
	if manual:
		picker = Picker.new()
		picker.coop_allowed = false
		body.add_child(picker)
		picker.build(picked, [], Profiles.store)
		picked = picker.picked
		grid = picker.grid
		picker.updated.connect(_refresh_go)
	else:
		_build_presets()
	_refresh_go()

func _build_presets() -> void:
	var squads := Profiles.store.squads(profile_id) if Profiles.store.active_id() == profile_id else {}
	if squads.is_empty():
		body.add_child(App.title("没有可用预设编队", 24))
		body.add_child(App.make_label("可手动选择出战，也可在玩家账号中创建第一支编队。", 17, App.DIM))
		return
	var profile := Profiles.store.profile(profile_id)
	var title := App.make_label("档案 · " + String(profile.nick), 16, App.DIM)
	title.clip_text = true
	body.add_child(title)
	var sc := View.scroll(body)
	var list := View.column(sc)
	var unlocked := Profiles.store.unlocked_operators(profile_id)
	for id in squads:
		var entry: Dictionary = squads[id]
		var active: bool = id == preset_id
		var panel := App.vgrad_panel(Color("293743"), Color("141e2a"), App.GOLD if active else App.LINE2, 12, 16)
		list.add_child(panel)
		var card := View.preset_card(entry.name, entry.keys, active, unlocked)
		panel.add_child(card)
		if not active:
			var choose := App.button("查看此编队", 15)
			choose.size_flags_horizontal = Control.SIZE_SHRINK_END
			choose.pressed.connect(func(): preset_id = id; _mode.call_deferred(false))
			card.add_child(choose)
		else:
			if Rules.valid(entry.keys, unlocked) and not Rules.solo_valid(entry.keys, unlocked):
				card.add_child(App.make_label("此编队无法单人出战。请检查合作专属干员和编队条件。", 15, App.WARN_INK))
			sc.ensure_control_visible.call_deferred(panel)

func _manage() -> void:
	if profile_id.is_empty() or Profiles.store.active_id() != profile_id:
		return
	App.goto("squads", {"return_team": {"level": level, "difficulty": difficulty,
		"official_run": official_run, "map_seed": map_seed, "pick": picked.duplicate(),
		"manual": manual, "preset_id": preset_id}})

func _toggle(key: String) -> void:
	if manual and is_instance_valid(picker):
		picker.toggle(key)

func _preset_keys() -> Array:
	if profile_id.is_empty() or Profiles.store.active_id() != profile_id:
		return []
	return Profiles.store.squad(profile_id, preset_id).get("keys", [])

func _refresh_go() -> void:
	go_btn.text = "开始挑战" if manual else "使用此编队出战"
	go_btn.disabled = not Rules.solo_valid(picked if manual else _preset_keys(), Profiles.store.unlocked_operators(profile_id))
	feedback.text = "携带 8 人进入关卡；开局仍从随机四名候选中招募两名。"

func _start() -> void:
	var roster: Array = picked if manual else _preset_keys()
	if Profiles.store.active_id() != profile_id or not Rules.solo_valid(roster, Profiles.store.unlocked_operators(profile_id)):
		_refresh_go()
		return
	App.goto("battle", {"level": level, "difficulty": difficulty, "roster": roster.duplicate(),
		"official_run": official_run, "map_seed": map_seed,
		"cognition_unlocked": Profiles.store.unlocked_operators(profile_id)})
