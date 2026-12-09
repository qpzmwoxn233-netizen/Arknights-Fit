extends Control
## 关卡列表：单侧切角卡片网格 + 小件系统（角括号 / 注册角标 / 刻度尺 / 编号）

const CHAPTER_ART := [
	preload("res://Assets/Backgrounds/rhodes_training.png"),
	preload("res://Assets/Backgrounds/chernobog.png"),
	preload("res://Assets/Backgrounds/longmen_outer_ring.png"),
	preload("res://Assets/Backgrounds/Avg_bg_bg_deserttownD.png"),
]
const CHAPTER_INK := [Color("adcddd"), Color("d3b69b"), Color("9ac5de"), Color("f3cc86")]
var main: Control
var selections := {}
var official_run := true

func setup(m: Control, args: Dictionary) -> void:
	main = m
	official_run = bool(args.get("official_run", true))
	var previous := int(args.get("level", -1))
	if previous >= 0:
		selections[previous] = Game.normalize_difficulty(previous, String(args.get("difficulty", "easy")))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(App.page_chrome(0.92, 0.022, 22.0))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 84)
	margin.add_theme_constant_override("margin_right", 84)
	margin.add_theme_constant_override("margin_top", 50)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	margin.add_child(col)

	var crumb := HBoxContainer.new()
	crumb.add_theme_constant_override("separation", 12)
	col.add_child(crumb)
	var cm := App.bar(App.GOLD, 3, 14)
	cm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crumb.add_child(cm)
	crumb.add_child(App.latin("CAMPAIGN  //  MISSION SELECT", 12, App.DIM2))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumb.add_child(csp)
	crumb.add_child(App.index_label("0002", "LEVELS"))

	col.add_child(_gap(12))
	col.add_child(App.deco_rule())
	col.add_child(_gap(26))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	var back := App.button("← 返回", 15)
	back.custom_minimum_size = Vector2(112, 44)
	back.pressed.connect(func(): App.goto("menu"))
	head.add_child(back)
	var bar := App.bar(App.GOLD, 3, 34)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(bar)
	var title := App.title("关卡列表", 34, App.TEXT)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var lesson := App.button("杜宾实战教学", 18, true)
	lesson.name = "DobermannLesson"
	lesson.custom_minimum_size = Vector2(216, 52)
	lesson.pressed.connect(func(): App.goto("battle", {"lesson": "dobermann"}))
	head.add_child(lesson)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 3)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(side)
	var sl := App.latin("CHAPTERS UNLOCKED", 10, App.DIM2)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(sl)
	var sv := App.title("04 / 05", 22, App.GOLD)
	sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(sv)

	col.add_child(_gap(20))
	col.add_child(App.hline(App.LINE2))
	col.add_child(_gap(20))

	var scroll := App.scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	scroll.add_child(grid)

	grid.add_child(_level_card("01", "第零章 · 罗德岛训练室", "1-1 训练室001 → 1-2 训练室002",
		"六道无限任务：招募、藏品、后勤、敌人、恢复、挑战。没有通关条件，反复刷来试手——挑战任务会把你和全部敌人一起丢进 2×5 的挑战领域。",
		0))
	grid.add_child(_level_card("02", "第一章 · 切尔诺伯格", "1-1 石棺 → 1-5 落红之树",
		"五间相连的废墟。占领任务、招募干员，在 T10【险路恶敌】前做好准备 —— 挑战领域里有一名整合运动士兵在等你。",
		1))
	grid.add_child(_level_card("03", "第二章 · 龙门外环", "五层城区 → 封港闸廊",
		"四处随机落点。唤醒或绕开驻守敌人，争夺有限的补给，在 T14 迎战封控指挥官「灰闸」。",
		2))
	grid.add_child(_level_card("04", "萨尔贡·长泉镇", "长泉镇 → 枯泉闸",
		"探索集市、井台、驿站和沙地。首个普通节点提供随机藏品二选一。时之砂耗尽后，完成当前节点并挑战传奇战争幽灵。",
		Game.Longspring.ID))
	grid.add_child(_level_card("05", "第三章 · 乌萨斯", "尚未开放",
		"关卡数据待补充。", -1))

func _gap(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _level_card(no: String, title: String, sub: String, desc: String,
		level: int) -> Control:
	var locked := level < 0
	var accent: Color = App.DIM2 if locked else CHAPTER_INK[level]
	var p := App.chamfer_card(28, 0.86 if not locked else 0.55,
		App.LINE if not locked else App.LINE, accent, 24)
	p.name = "Mission_" + no
	p.custom_minimum_size = Vector2(0, 300 if not locked else 188)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if not locked:
		p.set("hot", App.LINE2)
	App.deco(p, {"emboss": 0.0, "brackets": not locked, "reg": not locked,
		"ruler": false, "scan": 0.0})

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	top.add_child(App.index_label(no, "MISSION", 11,
		Color(1, 1, 1, 0.45) if not locked else Color(1, 1, 1, 0.22)))
	var sp0 := Control.new()
	sp0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp0)
	var chip := App.body_label("✓ 可出战" if not locked else "未开放", 14, App.GOLD_HOT if not locked else App.SECONDARY_TEXT)
	if locked:
		var lock := Control.new()
		lock.custom_minimum_size = Vector2(20, 23)
		lock.draw.connect(func():
			lock.draw_arc(Vector2(10, 10), 5.0, PI, TAU, 10, App.SECONDARY_TEXT, 2.0, true)
			lock.draw_rect(Rect2(3, 10, 14, 10), App.SECONDARY_TEXT, false, 2.0))
		top.add_child(lock)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(chip)
	top.add_child(_gap_h(22))   # 让开右上切角

	if not locked:
		v.add_child(_gap(8))
		v.add_child(_chapter_banner(level, accent))
	v.add_child(_gap(8))
	var t := App.make_rich("[color=#" + ("6b727d" if locked else "e9e7e2") + "]"
		+ title + "[/color]", 26)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)

	v.add_child(_gap(8))
	var sl := App.make_label(sub, 14, accent if not locked else App.DIM2)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sl)

	v.add_child(_gap(16))
	v.add_child(App.hline(App.LINE))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	var hint := App.latin("STANDARD DECK" if not locked else "—", 10, App.DIM2)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(hint)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp2)
	var b := App.button("进入" if not locked else "未开放", 16, not locked)
	b.disabled = locked
	b.custom_minimum_size = Vector2(132, 44)
	if not locked:
		b.pressed.connect(func(): App.goto("team", {"level": level, "difficulty": selections.get(level, "easy"), "official_run": official_run}))
	foot.add_child(b)
	if level > 0:
		v.add_child(_gap(12))
		_add_difficulty(v, level)
	v.add_child(_gap(12))
	var d := App.make_rich(desc, 13)
	d.add_theme_color_override("default_color", App.SECONDARY_TEXT)
	v.add_child(d)
	return p

func _add_difficulty(panel: VBoxContainer, level: int) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	panel.add_child(row)
	row.add_child(App.make_label("作战难度", 13, App.GOLD_DIM))
	var group := ButtonGroup.new()
	var buttons := {}
	var selected: String = selections.get(level, "easy")
	var detail := App.make_label(Game.difficulty_desc(level, selected), 13, App.TEXT)
	detail.name = "DifficultyDescription"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for mode: String in Game.DIFFICULTIES:
		var b := App.button(Game.DIFFICULTY_NAMES[mode], 13)
		b.name = "Difficulty_" + mode
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = mode == selected
		b.text = ("✓ " if mode == selected else "") + Game.DIFFICULTY_NAMES[mode]
		b.add_theme_color_override("font_pressed_color", App.GOLD_HOT)
		buttons[mode] = b
		b.custom_minimum_size = Vector2(68, 34)
		b.tooltip_text = Game.difficulty_desc(level, mode)
		b.pressed.connect(func():
			selections[level] = mode
			detail.text = b.tooltip_text
			for key in buttons:
				buttons[key].text = ("✓ " if key == mode else "") + Game.DIFFICULTY_NAMES[key]
		)
		row.add_child(b)
	panel.add_child(_gap(6))
	panel.add_child(detail)

func _chapter_banner(level: int, ink: Color) -> Control:
	var banner := Control.new()
	banner.name = "ChapterArt"
	banner.custom_minimum_size.y = 86
	banner.clip_contents = true
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var photo := TextureRect.new()
	photo.texture = CHAPTER_ART[level]
	if level == Game.Longspring.ID:
		photo.material = preload("res://Assets/Backgrounds/longspring_street.tres")
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.modulate = Color(0.73, 0.78, 0.84) if level == 2 else Color("d3d5d7")
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.add_child(photo)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(ink.darkened(0.70), 0.25)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.add_child(shade)
	return banner

func _gap_h(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(px, 0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g
