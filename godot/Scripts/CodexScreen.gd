extends Control
## 图鉴：干员 / 敌人 / 藏品（左网格 + 右详情面板）

var main: Control
const TrophyBadge := preload("res://Scripts/TrophyBadge.gd")
const Archive := preload("res://Scripts/CodexText.gd")
var tab := "chars"
var sel_key := ""
var grid_box: GridContainer
var detail_box: VBoxContainer
var scroll: ScrollContainer
var tab_box: HBoxContainer

func setup(m: Control, _args: Dictionary) -> void:
	main = m
	if _args.has("tab"):
		tab = String(_args["tab"])
	if _args.has("sel"):
		sel_key = String(_args["sel"])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(App.page_chrome(0.9, 0.022, 22.0))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	crumb.add_child(App.latin("ARCHIVE  //  CODEX", 12, App.DIM2))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumb.add_child(csp)
	crumb.add_child(App.index_label("0004", "CODEX"))

	var crumb_gap := _gap(12)
	var crumb_rule := App.deco_rule()
	var head_gap := _gap(24)
	col.add_child(crumb_gap)
	col.add_child(crumb_rule)
	col.add_child(head_gap)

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
	var ttl := App.title("图鉴", 34, App.TEXT)
	ttl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ttl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	tab_box = HBoxContainer.new()
	tab_box.add_theme_constant_override("separation", 8)
	tab_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tab_box)

	var rule_before := _gap(18)
	var rule_after := _gap(18)
	col.add_child(rule_before)
	col.add_child(App.hline(App.LINE2))
	col.add_child(rule_after)
	var fit_margins := func():
		var compact := size.y < 680
		for node in [crumb, crumb_gap, crumb_rule, head_gap]:
			node.visible = not compact
		var side := 20 if size.x < 1100 else 84
		margin.add_theme_constant_override("margin_left", side)
		margin.add_theme_constant_override("margin_right", side)
		margin.add_theme_constant_override("margin_top", 12 if compact else 50)
		margin.add_theme_constant_override("margin_bottom", 12 if compact else 40)
		rule_before.custom_minimum_size.y = 6 if compact else 18
		rule_after.custom_minimum_size.y = 6 if compact else 18
	resized.connect(fit_margins)
	fit_margins.call()

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	col.add_child(body)

	scroll = App.scroll()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	grid_box = GridContainer.new()
	grid_box.columns = 4
	grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_box.add_theme_constant_override("h_separation", 12)
	grid_box.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid_box)

	var dp := App.chamfer_card(28, 0.9, App.LINE, App.GOLD_DEEP, 24)
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.size_flags_stretch_ratio = 1.2
	dp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(dp)
	App.deco(dp, {"emboss": 0.0, "brackets": true, "reg": true, "ruler": false, "scan": 0.0})
	var dscroll := App.scroll()
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dscroll)
	detail_box = VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 8)
	dscroll.add_child(detail_box)
	scroll.resized.connect(_grid_columns)
	Settings.changed.connect(func(key): if key == "font_scale": _grid_columns())
	_refresh()

func _grid_columns() -> void:
	grid_box.columns = clampi(int(scroll.size.x / (109 + App.font_px(App.FONT_MAIN) * 5)), 1, 4)

func _gap(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func _select_tab(key: String) -> void:
	tab = key
	_refresh()

func _refresh() -> void:
	scroll.scroll_vertical = 0
	_clear(grid_box)
	_clear(detail_box)
	for b in tab_box.get_children():
		tab_box.remove_child(b)
		b.queue_free()
	for t in [["chars", "干员"], ["enemies", "敌人"], ["relics", "藏品"]]:
		var key: String = t[0]
		var b := App.button(t[1], 16, key == tab)
		b.custom_minimum_size = Vector2(96, 42)
		b.pressed.connect(_select_tab.bind(key), CONNECT_DEFERRED)
		tab_box.add_child(b)
	if tab == "chars":
		for c in GameData.DATA["CHARACTERS"]:
			grid_box.add_child(_entry(c["avatar"], Archive.list_title("characters", c), c["cls"] + (" · 多人合作专属" if c.get("coopOnly", false) else "") + " · " + CardDB.SUIT_SYM.get(c.get("suit", ""), "无花色"), App.SUIT_COLOR.get(c.get("suit", ""), App.DIM), func(): _show_char(c), "" if c.get("token", false) else c.key))
		var first: Dictionary = GameData.DATA["CHARACTERS"][0]
		for c in GameData.DATA["CHARACTERS"]:
			if String(c["key"]) == sel_key:
				first = c
		_show_char(first)
	elif tab == "enemies":
		for k in GameData.DATA["ENEMIES"]:
			var e: Dictionary = GameData.DATA["ENEMIES"][k]
			grid_box.add_child(_entry(_enemy_art(k), App.make_label(e.name, 17), "HP " + str(e["hp"]) + " · 攻 " + str(e["atk"]), App.ALERT, func(): _show_enemy(e)))
		_show_enemy(GameData.DATA["ENEMIES"]["soldier"])
	else:
		for r in GameData.DATA["RELICS"]:
			var sub := "装备" if r.get("equip", false) else "藏品"
			grid_box.add_child(_entry_node(App.relic_icon(String(r["name"]), int(r["no"]), 72), Archive.list_title("relics", r), sub, App.GOLD, func(): _show_relic(r)))
		_show_relic(GameData.DATA["RELICS"][0])

func _enemy_art(key: String) -> String:
	return "res://Assets/Enemies/" + key + ".png"

func _entry(avatar: String, title: Control, sub: String, accent: Color, cb: Callable, operator := "") -> Control:
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(72, 72)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture = App.avatar_texture(avatar)
	return _entry_node(pic, title, sub, accent, cb, operator)

func _entry_node(pic: Control, title: Control, sub: String, accent: Color, cb: Callable, operator := "") -> Control:
	var p := App.chamfer_card(14, 0.78, App.LINE, accent, 12)
	p.custom_minimum_size = Vector2(0, 100)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set("hot", App.LINE2)
	App.bind_tap(p, cb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	if title is Label:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var sll := App.make_label(sub, 13, accent)
	sll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sll)
	if not operator.is_empty():
		var badge := TrophyBadge.new(Profiles.store, operator)
		badge.alignment = BoxContainer.ALIGNMENT_BEGIN
		col.add_child(badge)
	return p

func _show_char(c: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	Archive.detail(detail_box, c, "characters")

func _show_enemy(e: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	detail_box.add_child(App.index_label("0" + str(int(e.get("no", 1))), "HOSTILE", 10))
	detail_box.add_child(_gap(6))
	detail_box.add_child(App.title(String(e["name"]), 26, App.TEXT))
	detail_box.add_child(App.make_label("HP " + str(e["hp"]) + "　攻击 " + str(e["atk"]) + "　升级值 " + str(e["upgrade"]), 14, App.ALERT))
	detail_box.add_child(_gap(4))
	detail_box.add_child(App.hline(App.LINE2))
	detail_box.add_child(_gap(4))
	detail_box.add_child(App.make_label("行动表", 15, App.GOLD))
	for a in e.get("actions", []):
		detail_box.add_child(App.make_rich("[color=#e9e7e2]" + a["name"] + "[/color]：[color=#8d95a1]" + App.retext(RuleText.desc_line(String(a["desc"]))) + "[/color]", 14))
	detail_box.add_child(_gap(4))
	detail_box.add_child(App.hline(App.LINE))
	detail_box.add_child(App.make_label("能力", 15, App.GOLD))
	for ab in e.get("abilities", []):
		detail_box.add_child(App.ability_title("【" + String(ab["name"]) + "】", 16, App.GOLD))
		if ab.has("cd"):
			detail_box.add_child(App.make_rich("[color=#d2dde8]〖CD〗" + CardDB.text(ab["cd"]) + "[/color]", 13))
		var el := App.make_rich("[color=#bbc8d6]●" + App.retext(RuleText.desc_line(String(ab["desc"]))) + "[/color]", 24)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail_box.add_child(el)

func _show_relic(r: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	Archive.detail(detail_box, r, "relics")
