extends SceneTree
## 节点地图镜头不变量 + 云迹⑤已选格。
## 无玩家显式缩放输入时 zoom_factor 不得改变；已选格变红，结算后恢复。
## Godot 4.5 --path <godot> --renderer gl_compatibility --script res://Tests/MapCameraInvariantTest.gd

var battle: Control
var game: Game
var map: Control
var app: Node  ## App 是 autoload；--script 里不能静态引用 App.CONST，会连带把 App.gd 在 autoload 注册前编译掉。
var red: Color
var cyan: Color
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func frames(count := 5) -> void:
	for i in count:
		await process_frame

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("[FAIL] ", label)

func click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)

func wheel(point: Vector2, direction: MouseButton, count: int) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for i in count:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = direction
		for down in [true, false]:
			event.pressed = down
			root.push_input(event, true)

## 在宏观图上探索两次，把节点 1、2 都造出来。进入节点后不能继续探索，所以必须先进作用。
func prepare_nodes() -> Array:
	var guard := 0
	while game.longspring.nodes.size() < 2 and guard < 8:
		game.resolve_longspring_option(0)
		guard += 1
	var ids: Array = game.longspring.nodes.keys()
	ids.sort()
	return ids

func enter_node(id: int) -> Dictionary:
	game.resolve_longspring_option(id)
	await frames(12)
	return game.longspring.nodes[id]

## 反复触发可能引起重排的路径，倍率必须纹丝不动。
func stress_layout(rounds: int) -> bool:
	var zoom: float = map.zoom_factor
	for i in rounds:
		game.log_line("重排压力 %d" % i, "play")
		await process_frame
	for i in 8:
		map.layout_rooms()
		await process_frame
	map._queue_layout()
	await frames(3)
	battle._refresh_continuous_board()
	await frames(3)
	return is_equal_approx(map.zoom_factor, zoom)

func run() -> void:
	var settings := root.get_node("Settings")
	settings.config_path = "user://map-camera-%d.cfg" % OS.get_process_id()
	settings.reload()
	app = root.get_node("App")
	red = app.RED
	cyan = app.CYAN
	check(red == Color("cd4a5f"), "读到 App 的警示红")
	root.size = Vector2i(960, 540)
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.show_screen("battle", {"level": 3, "map_seed": 41, "official_run": false})
	battle = main.current_screen
	game = battle.game
	game.begin_setup(["platinum", "melan"])
	await frames(10)
	map = battle.map_view
	check(map != null and not map._tiles.is_empty(), "长泉镇节点用连续棋盘")

	# 进节点：唯一的显式重置，倍率应等于整盘装下的比例。
	var ids := prepare_nodes()
	check(ids.size() >= 2, "宏观图至少探索出两个节点")
	await enter_node(int(ids[0]))
	check(map.zoom_factor > 0.0 and not map._tiles.is_empty(), "节点一进入即有房间")
	var entered: float = map.zoom_factor
	check(is_equal_approx(entered, map.fit_scale()), "进入新节点重置为全图")

	# 1. 无显式缩放输入时，重排/刷新/战报开合都不得改变倍率。
	check(await stress_layout(24), "反复重排后倍率不变")
	var toggle: Button = battle.find_child("ToggleBattleLog", true, false)
	if toggle != null:
		var before_log: float = map.zoom_factor
		click(toggle)
		await frames(8)
		check(is_equal_approx(map.zoom_factor, before_log), "打开战报不改倍率")
		click(toggle)
		await frames(8)
		check(is_equal_approx(map.zoom_factor, before_log), "合上战报不改倍率")

	# 2. 只有显式输入才缩放。近景模式下 fit_scale() 取的是近景下限，
	#    所以先退到正常装盘状态再测，免得基准本身落在 COMPACT_ZOOM 以下。
	map.fit_board()
	await frames(4)
	if map._schematic:
		map.step_zoom(1)
		await frames(4)
		map.fit_board()
		await frames(4)
	var base: float = map.zoom_factor
	check(not map._schematic and is_equal_approx(base, map.fit_scale()), "全图按钮回到整盘")
	map.step_zoom(1)
	await frames(3)
	var up1: float = map.zoom_factor
	check(up1 > base, "缩放按钮放大")
	check(await stress_layout(6), "放大后重排仍不改倍率")
	check(is_equal_approx(map.zoom_factor, up1), "放大后重排仍不改倍率（终值）")
	map.step_zoom(1)
	await frames(3)
	var up2: float = map.zoom_factor
	check(up2 > up1, "再按一次继续放大")
	var probe: Vector2 = map.get_global_rect().get_center()
	wheel(probe, MOUSE_BUTTON_WHEEL_DOWN, 1)
	await frames(4)
	check(map.zoom_factor < up2 and is_equal_approx(map.zoom_factor, up1), "滚轮缩小一档")
	wheel(probe, MOUSE_BUTTON_WHEEL_UP, 1)
	await frames(4)
	check(is_equal_approx(map.zoom_factor, up2), "滚轮放大一档")

	# 3. 视口变化不得改倍率：窗口尺寸、侧栏折叠、_resized 通知都只许重排。
	var settled: float = map.zoom_factor
	root.size = Vector2i(1600, 920)
	await frames(16)
	check(is_equal_approx(map.zoom_factor, settled), "放大窗口不改倍率")
	root.size = Vector2i(960, 540)
	await frames(16)
	check(is_equal_approx(map.zoom_factor, settled), "缩回窗口不改倍率")
	map._resized()
	await frames(6)
	check(is_equal_approx(map.zoom_factor, settled), "_resized 只重排不改倍率")
	# 4. 失焦/暂停回来不得改倍率。
	map._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	map._notification(Control.NOTIFICATION_PAUSED)
	map._notification(Control.NOTIFICATION_VISIBILITY_CHANGED)
	await frames(6)
	check(is_equal_approx(map.zoom_factor, settled), "失焦回来不改倍率")


	# 5. 显式缩放到近景后进新节点，必须重置回全图。
	map.step_zoom(2)
	await frames(3)
	var near_zoom: float = map.zoom_factor
	check(near_zoom > map.fit_scale(), "先缩到近景")
	game._enter_longspring_node(int(ids[1]))
	await frames(14)
	check(is_equal_approx(map.zoom_factor, map.fit_scale()), "进新节点后重置为全图")

	# 6. 云迹⑤已选格：红边红底 + 形状/文字双通道；结算后不残留。
	await yunji_selection()
	yunji_snapshot()

	main.queue_free()
	await frames()
	print("MapCameraInvariant: ", checks, " checks, ", failures, " failed")
	quit(int(failures > 0))

func yunji_selection() -> void:
	var room: Dictionary = game.rooms.filter(func(r): return not r.get("locked", false))[0]
	if not game.char_by_key.has("yunji"):
		check(false, "云迹在名册内")
		return
	var c: Dictionary = game.char_by_key["yunji"]
	c.on_field = true
	c.pos = {"y": int(room["y"]), "x": int(room["x"])}
	c["_active"]["a5"] = true
	c["_counts"]["a5"] = 1
	game.phase = "dispatch"
	game.pending = {"type": "action", "char": c}
	game.do_action("attack")
	await frames(6)
	if game.pending == null or String(game.pending.get("type", "")) != "yunjiCells":
		check(false, "云迹⑤进入选格")
		return
	var targets: Array = game.pending["targets"].duplicate()
	check(targets.size() >= 2, "云迹⑤至少两个可选格")
	var a: Dictionary = targets[0]
	var b: Dictionary = targets[1]
	var name_a: String = game.pos_name(a)
	var name_b: String = game.pos_name(b)
	check(not battle._selected_cells().has(name_a), "选前没有已选格")
	check(battle._selected_cells().is_empty(), "选前已选集合为空")

	game.choose_yunji_cell(int(a["y"]), int(a["x"]))
	await frames(6)
	check(battle._selected_cells().has(name_a), "已选集合记下第一格")
	check(not battle._selected_cells().has(name_b), "未选格不在已选集合")
	check(game.pending != null and game.pending["picked"].size() == 1, "待选里保留已选格")
	var tile_a: Control = map._tiles[Vector2i(int(a["x"]), int(a["y"]))]
	var tile_b: Control = map._tiles[Vector2i(int(b["x"]), int(b["y"]))]
	check(tile_a.line == red, "已选格边框转红")
	check(tile_a.line_w > tile_b.line_w, "已选格边框更粗（不只靠颜色）")
	check(tile_b.line == cyan, "仍可选格保持青色")
	var summary_a: Control = tile_a.get_meta("summary")
	check(summary_a.find_children("", "Label", true, false).any(func(l): return String(l.text).contains("已选")), "已选格有文字标记")

	# 再选第二格即结算：红色必须全部消失。
	game.choose_yunji_cell(int(b["y"]), int(b["x"]))
	await frames(10)
	check(battle._selected_cells().is_empty(), "结算后已选集合清空")
	var stale := 0
	for cell: Vector2i in map._tiles:
		var tile: Control = map._tiles[cell]
		if tile.line == red and String(tile.get_meta("summary").find_children("", "Label", true, false).map(func(l): return l.text).join(",")).contains("已选"):
			stale += 1
	check(stale == 0, "结算后不残留红色已选格")

	# 取消路径：进入选格后清掉 pending，同样不得残留。
	game.phase = "dispatch"
	game.pending = {"type": "action", "char": c}
	game.do_action("attack")
	await frames(6)
	if game.pending != null and String(game.pending.get("type", "")) == "yunjiCells":
		var first: Dictionary = game.pending["targets"][0]
		game.choose_yunji_cell(int(first["y"]), int(first["x"]))
		await frames(6)
		check(not battle._selected_cells().is_empty(), "取消前确有已选格")
		game.pending = null
		game.emit_changed()
		await frames(6)
		check(battle._selected_cells().is_empty(), "取消选格后已选集合清空")
		var leftover := 0
		for cell: Vector2i in map._tiles:
			var tile: Control = map._tiles[cell]
			if tile.line == red:
				leftover += 1
		check(leftover == 0, "取消选格后不残留红色")

func yunji_snapshot() -> void:
	var view := preload("res://Scripts/CoopBattleView.gd")
	var authority := Game.new()
	var roster := Game.CoopRules.DEFAULT_ROSTER.duplicate()
	roster[1] = "yunji"
	authority.setup_coop(2, 71, "normal", 2, roster)
	authority.set_coop_team(1)
	var actor: Dictionary = authority.team_char("yunji", 1)
	actor.on_field = true
	actor.pos = authority.coop_spawn(1)
	actor._active.a5 = true
	actor._counts.a5 = 1
	authority.phase = "dispatch"
	authority.pending = {"type": "action", "char": actor}
	authority.do_action("attack")
	if not (authority.pending is Dictionary and authority.pending.type == "yunjiCells"):
		check(false, "联机权威进入云迹⑤选格")
		return
	var first: Dictionary = authority.pending.targets[0]
	var second: Dictionary = authority.pending.targets[1]
	authority.choose_yunji_cell(first.y, first.x)
	var packet := view.capture(authority, [], {}, true, false, 1)
	var replica := Game.new()
	view.apply(replica, bytes_to_var(var_to_bytes(packet)))
	check(replica.pending.picked == [first] and not replica.pending.targets.has(first)
		and replica.pending.targets.has(second), "联机接收端区分已选格与可选格")
	check(view.capture(authority, [], {}, false, false, 2).pending == null, "旁观席没有本席待选数据")
	authority.choose_yunji_cell(second.y, second.x)
	check(packet.pending.picked == [first], "权威结算不改动已发快照")
	view.apply(replica, view.capture(authority, [], {}, true, false, 1))
	check(replica.pending == null or not replica.pending.has("picked"), "下一份快照清除已选格")
