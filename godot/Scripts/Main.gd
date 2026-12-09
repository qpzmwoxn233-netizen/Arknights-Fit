extends Control
## 主控：背景 + 界面切换 + 暂停面板

var screen_holder: Control
var current_screen: Control = null
var current_name := ""
var pause_screen: Control = null
var prev_time_scale := 1.0

func _ready() -> void:
	App.main = self
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	screen_holder = Control.new()
	screen_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_holder)
	show_screen("menu")
	_handle_cli()

## 调试命令行：--screen=battle --demo --rounds=3 --banner --sel=melan --shot=<绝对路径> --pause[=codex]
func _handle_cli() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := {}
	for a in args:
		if not a.begins_with("--"):
			continue
		var body := a.substr(2)
		if "=" in body:
			var kv := body.split("=", true, 1)
			opts[kv[0]] = kv[1]
		else:
			opts[body] = true
	if opts.has("screen"):
		# CLI can preview and finish fabricated games, but never settle them to disk.
		opts["official_run"] = false
		show_screen(String(opts["screen"]), opts)
	if opts.has("pause") and current_name == "battle":
		open_pause()
		var pv := str(opts["pause"])
		if pv.begins_with("codex"):
			var parts := pv.split(":", true, 1)
			pause_screen.call("show_codex", parts[1] if parts.size() > 1 else "chars")
		elif pv == "settings":
			pause_screen.call("show_settings")
		elif pv == "confirm":
			pause_screen.call("ask_quit")
	if opts.has("shot"):
		# 截图要能在暂停（time_scale=0）下照常倒计时
		await get_tree().create_timer(float(opts.get("delay", 1.6)), true, false, true).timeout
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(String(opts["shot"]))
		if err != OK:
			print("screenshot failed: ", err)
		get_tree().quit()

func _build_background() -> void:
	add_child(App.field_backdrop())

func show_screen(name: String, args: Dictionary = {}) -> void:
	if current_name == "battle":
		Sfx.clear_operator_voice_queue()
	if pause_screen != null:
		close_pause()
	if current_screen != null:
		current_screen.queue_free()
		current_screen = null
	current_name = name
	var node: Control = null
	match name:
		"menu":
			node = preload("res://Scripts/MenuScreen.gd").new()
		"squads":
			node = preload("res://Scripts/SquadScreen.gd").new()
		"profiles":
			node = preload("res://Scripts/ProfileScreen.gd").new()
		"cognition":
			node = preload("res://Scripts/CognitionScreen.gd").new()
		"settings":
			node = preload("res://Scripts/SettingsScreen.gd").new()
		"coop":
			node = preload("res://Scripts/CoopScreen.gd").new()
		"levels":
			node = preload("res://Scripts/LevelScreen.gd").new()
		"codex":
			node = preload("res://Scripts/CodexScreen.gd").new()
		"tutorial":
			node = preload("res://Scripts/TutorialScreen.gd").new()
		"team":
			node = preload("res://Scripts/TeamScreen.gd").new()
		"battle":
			if args.get("lesson", "") == "dobermann":
				node = preload("res://Scripts/DobermannBattle.gd").new()
			else:
				node = preload("res://Scripts/BattleScreen.gd").new()
		_:
			node = preload("res://Scripts/MenuScreen.gd").new()
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_holder.add_child(node)
	current_screen = node
	if node.has_method("setup"):
		node.call("setup", self, args)
	if name == "battle" and node.settlement != null and node.settlement.eligible:
		node.settlement.solo_game = weakref(node.game)
	Music.play_for_level(node.game.level_id if name == "battle" else -1)

# ---------------------------------------------------------------- 暂停面板

## 战斗中按 ESC 开关暂停面板（_input 早于 BattleScreen 的 _unhandled_input）
func _input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if not k.pressed or k.echo or k.keycode != KEY_ESCAPE:
		return
	var battle := _current_battle()
	if pause_screen != null or not is_instance_valid(battle):
		return
	if battle.close_info_overlay():
		get_viewport().set_input_as_handled()
		return
	var g = battle.get("game")
	if g != null and g.pending != null:
		return  # 正在选目标：把 ESC 让给战斗界面取消选择
	open_pause()
	get_viewport().set_input_as_handled()

func _current_battle() -> Control:
	if not is_instance_valid(current_screen):
		return null
	if current_name == "battle":
		return current_screen
	if current_name == "coop":
		return current_screen.get("battle")
	return null

## 战斗界面也可以在 ESC 分支里直接调这一行（暂停面板会自己接线、自己解冻）
func open_pause(view := "menu") -> void:
	if pause_screen != null:
		return
	if view == "rules" and current_screen.has_method("open_lesson_manual"):
		pause_screen = current_screen.open_lesson_manual(close_pause)
		prev_time_scale = Engine.time_scale
		get_tree().paused = true
		Engine.time_scale = 0.0
		return
	var ps: Control = preload("res://Scripts/PauseScreen.gd").new()
	var battle := _current_battle()
	if is_instance_valid(battle):
		# Cooperation keeps processing while the local menu is open.
		battle.hand_box.cancel_grab()
	pause_screen = ps
	add_child(ps)
	ps.continued.connect(close_pause)
	ps.abandoned.connect(_on_pause_abandon)
	ps.call("setup", self, {"battle": battle, "manages_pause": true, "coop": current_name == "coop"})
	if view == "rules":
		ps.show_rules()
	prev_time_scale = Engine.time_scale
	if current_name != "coop":
		get_tree().paused = true
		Engine.time_scale = 0.0  # 单人敌方回合靠 SceneTreeTimer 推进。

func close_pause() -> void:
	if pause_screen != null:
		pause_screen.hide()
		pause_screen.queue_free()
		pause_screen = null
	get_tree().paused = false
	Engine.time_scale = prev_time_scale

func _on_pause_abandon() -> void:
	show_screen("menu")

