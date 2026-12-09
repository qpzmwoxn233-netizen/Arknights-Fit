extends Control
## 暂停面板：半透明遮罩 + 居中面板；内置图鉴浏览（不替换战斗界面，局面不会丢）

signal continued     ## 点了「继续游戏」或按 ESC
signal abandoned     ## 二次确认后点了「放弃本局」

const Tutorial := preload("res://Scripts/TutorialScreen.gd")
const Archive := preload("res://Scripts/CodexText.gd")
const TABS := [["chars", "干员"], ["enemies", "敌人"], ["relics", "藏品"]]

var battle: Control = null

var panel: Control
var page: VBoxContainer
var detail_box: VBoxContainer

var view := "menu"      # "menu" / "codex" / "settings" / "rules"
var tab := "chars"
var confirming := false
var manages_pause := false
var coop := false

## 与项目其它界面同签名：setup(main, args)；args 可带 {"battle": 战斗界面}
## 接线：continued → 关闭面板；abandoned → 回主菜单
func setup(m: Control, args: Dictionary = {}) -> void:
	battle = args.get("battle", null)
	manages_pause = args.get("manages_pause", false)
	coop = args.get("coop", false)
	if battle == null and m != null:
		battle = m.get("current_screen")
	# 注意：进来时已在树上且尺寸为 0，必须同时设 offsets，否则 right/bottom 会变成 -父尺寸
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	resized.connect(_fit_codex)

## 兜底：任何路径离开这棵树，都不把暂停状态留在场景树上
func _exit_tree() -> void:
	if manages_pause:
		return
	var t := get_tree()
	if t != null:
		t.paused = false
	Engine.time_scale = 1.0

func show_codex(t: String = "chars") -> void:
	view = "codex"
	tab = t
	confirming = false
	_refresh()

## 点了「继续游戏」或按 ESC
func _continue() -> void:
	if continued.get_connections().is_empty():
		queue_free()  # 没人接线（单独使用）时自己收尾，_exit_tree 负责解冻
		return
	continued.emit()

## 二次确认后点了「放弃本局」
func _abandon() -> void:
	if abandoned.get_connections().is_empty():
		get_tree().paused = false
		Engine.time_scale = 1.0
		queue_free()
		App.goto("menu")
		return
	abandoned.emit()

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.045, 0.76)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var tex := App.texture_backdrop(0.035, 0.028, 0.030)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tex)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	panel = App.chamfer_card(28, 0.97, App.LINE2, Color(0, 0, 0, 0), 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	App.marks(panel, true, true, false, 11.0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(margin)

	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(page)

	_refresh()

## 小标题：金色竖条 + 标题（中文不加字距）
func _heading(text: String, size: int = 28) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var b := App.bar(App.GOLD, 3, size + 2)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	var t := App.title(text, size, App.TEXT)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	return h

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func show_rules() -> void:
	view = "rules"
	confirming = false
	_refresh()

func show_settings() -> void:
	view = "settings"
	confirming = false
	_refresh()

func _back_to_menu() -> void:
	view = "menu"
	_refresh()

func _refresh() -> void:
	_clear(page)
	if view == "codex":
		_build_codex()
	elif view == "rules":
		_build_rules()
	elif view == "settings":
		panel.custom_minimum_size = Vector2.ZERO
		var form := preload("res://Scripts/SettingsForm.gd").new()
		page.add_child(form)
		form.build()
		form.back_requested.connect(_back_to_menu, CONNECT_DEFERRED)
	else:
		_build_menu()

# ---------------------------------------------------------------- 暂停菜单

func _build_menu() -> void:
	panel.custom_minimum_size = Vector2(640, 0)

	var crumb := HBoxContainer.new()
	crumb.add_theme_constant_override("separation", 12)
	page.add_child(crumb)
	var cm := App.bar(App.ALERT, 3, 13)
	cm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crumb.add_child(cm)
	crumb.add_child(App.latin("SYSTEM  //  CO-OP" if coop else "SYSTEM  //  PAUSED", 11, App.DIM2))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumb.add_child(csp)
	crumb.add_child(App.index_label("SYS", "LIVE" if coop else "HALT"))

	page.add_child(_gap(6))
	page.add_child(_heading("局内菜单" if coop else "已暂停", 32))

	var st := HBoxContainer.new()
	st.add_theme_constant_override("separation", 10)
	page.add_child(st)
	st.add_child(App.latin("STATE", 10, App.DIM2))
	st.add_child(App.make_label(_state_text(), 14, App.GOLD_DIM))
	if coop:
		st.add_child(App.make_label("联机回合继续计时", 14, App.GOLD_DIM))

	page.add_child(_gap(2))
	page.add_child(App.hline(App.LINE2))
	page.add_child(_gap(6))

	var cont := App.button("继续游戏", 18, true)
	cont.custom_minimum_size = Vector2(0, 50)
	cont.pressed.connect(_continue)
	page.add_child(cont)

	var codex := App.button("图鉴", 17)
	codex.custom_minimum_size = Vector2(0, 46)
	codex.pressed.connect(show_codex, CONNECT_DEFERRED)
	page.add_child(codex)

	var rules := App.button("规则速查", 17)
	rules.name = "BattleRules"
	rules.custom_minimum_size.y = 46.0
	rules.pressed.connect(func(): show_rules.call_deferred())
	page.add_child(rules)

	var settings := App.button("设置", 17)
	settings.custom_minimum_size = Vector2(0, 46)
	settings.pressed.connect(show_settings, CONNECT_DEFERRED)
	page.add_child(settings)

	var quit := App.button("放弃本局", 17)
	quit.custom_minimum_size = Vector2(0, 46)
	quit.pressed.connect(ask_quit, CONNECT_DEFERRED)
	page.add_child(quit)

	if confirming:
		page.add_child(_confirm_box())

	page.add_child(_gap(6))
	page.add_child(App.hline(App.LINE))
	page.add_child(_gap(4))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	page.add_child(foot)
	var tip := App.latin("ESC  CONTINUE", 10, App.DIM2)
	tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(tip)
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fsp)
	var version := str(ProjectSettings.get_setting("application/config/version"))
	foot.add_child(App.latin("BUILD %s" % version, 10, App.DIM2))

func _build_rules() -> void:
	panel.custom_minimum_size = Vector2.ZERO
	page.add_child(_heading("规则速查"))
	page.add_child(App.make_label("联机回合继续计时" if coop else "战斗已冻结 · 返回后从当前位置继续", 14, App.DIM))
	var scroll := App.scroll()
	scroll.name = "BattleRulesScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(780.0, size.x * 0.83), minf(510.0, size.y * 0.53))
	page.add_child(scroll)
	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 9)
	scroll.add_child(sections)
	for section in Tutorial.SECTIONS:
		sections.add_child(App.make_label(section[0], 18, App.GOLD))
		sections.add_child(App.make_rich(App.num(section[1]), 16))
		sections.add_child(App.deco_rule())
	var close := App.button("返回战场", 17, true)
	close.custom_minimum_size.y = 48.0
	close.pressed.connect(_continue)
	page.add_child(close)

func _gap(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func ask_quit() -> void:
	confirming = true
	_refresh()

func _cancel_quit() -> void:
	confirming = false
	_refresh()

func _state_text() -> String:
	var g = battle.get("game") if battle != null else null
	if g == null:
		return "联机中" if coop else "战斗已冻结"
	return "第 " + str(int(g.round)) + " 轮 · 核心 HP " + str(int(g.core_hp)) + "/" + str(int(g.core_max))

func _confirm_box() -> Control:
	var p := App.chamfer_card(0, 0.8, Color(App.ALERT.r, App.ALERT.g, App.ALERT.b, 0.75), App.ALERT, 16)
	p.emboss = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(App.latin("CONFIRM  //  ABORT", 10, App.ALERT))
	var msg := App.make_label("放弃本局会丢失当前局面，本局合成玉不会带出，龙门币也会清空。确定返回主菜单？", 14, App.TEXT)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var yes := App.button("确定放弃", 15, true)
	yes.custom_minimum_size = Vector2(132, 40)
	yes.pressed.connect(_abandon)
	row.add_child(yes)
	var no := App.button("取消", 15)
	no.custom_minimum_size = Vector2(100, 40)
	no.pressed.connect(_cancel_quit, CONNECT_DEFERRED)
	row.add_child(no)
	return p

# ---------------------------------------------------------------- 图鉴

func _fit_codex() -> void:
	if view == "codex":
		panel.custom_minimum_size = Vector2(minf(1360, size.x * 0.94), minf(820, size.y * 0.92))

func _build_codex() -> void:
	_fit_codex()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	page.add_child(head)
	var back := App.button("← 返回", 15)
	back.custom_minimum_size = Vector2(100, 42)
	back.pressed.connect(_back_to_menu, CONNECT_DEFERRED)
	head.add_child(back)
	var hb := App.bar(App.GOLD, 3, 26)
	hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hb)
	var ht := App.title("图鉴", 26, App.TEXT)
	ht.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ht)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	for t in TABS:
		var b := App.button(t[1], 15, String(t[0]) == tab)
		b.custom_minimum_size = Vector2(88, 42)
		var key: String = String(t[0])
		b.pressed.connect(show_codex.bind(key), CONNECT_DEFERRED)
		head.add_child(b)

	page.add_child(App.hline(App.LINE))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	page.add_child(body)

	var scroll := App.scroll()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	var dp := App.chamfer_card(24, 0.9, App.LINE, App.GOLD_DEEP, 20)
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.size_flags_stretch_ratio = 1.25
	body.add_child(dp)
	App.deco(dp, {"emboss": 0.0, "brackets": true, "reg": true, "scan": 0.04})
	var dscroll := App.scroll()
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dp.add_child(dscroll)
	detail_box = VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 8)
	dscroll.add_child(detail_box)
	var resize_grid := func():
		grid.columns = clampi(int(scroll.size.x / (94 + App.font_px(App.FONT_MAIN) * 5)), 1, 3)
	scroll.resized.connect(resize_grid)

	if tab == "chars":
		_fill_chars(grid)
	elif tab == "enemies":
		_fill_enemies(grid)
	else:
		_fill_relics(grid)

func _fill_chars(grid: GridContainer) -> void:
	var first: Dictionary = {}
	for c in GameData.DATA["CHARACTERS"]:
		if first.is_empty():
			first = c
		grid.add_child(_entry(_pic(String(c.get("avatar", ""))), Archive.list_title("characters", c), String(c["cls"]) + " · " + String(CardDB.SUIT_SYM.get(String(c.get("suit", "")), "")), App.SUIT_COLOR.get(String(c.get("suit", "")), App.DIM), func(): _show_char(c), "" if c.get("token", false) else c.key))
	if not first.is_empty():
		_show_char(first)

func _fill_enemies(grid: GridContainer) -> void:
	var first: Dictionary = {}
	for k in GameData.DATA["ENEMIES"]:
		var e: Dictionary = GameData.DATA["ENEMIES"][k]
		if first.is_empty():
			first = e
		grid.add_child(_entry(_pic("res://Assets/Enemies/" + String(k) + ".png"), App.make_label(e.name, 17), "HP " + str(e["hp"]) + " · 攻 " + str(e["atk"]), App.RED, func(): _show_enemy(e)))
	if not first.is_empty():
		_show_enemy(first)

func _fill_relics(grid: GridContainer) -> void:
	for r in GameData.DATA["RELICS"]:
		var sub := "装备" if r.get("equip", false) else "藏品"
		grid.add_child(_entry(App.relic_icon(String(r["name"]), int(r["no"]), 64), Archive.list_title("relics", r), sub, App.GOLD, func(): _show_relic(r)))
	_show_relic(GameData.DATA["RELICS"][0])

func _pic(path: String) -> Control:
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(64, 64)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := App.avatar_texture(path)
	if tex != null:
		pic.texture = tex
	return pic

func _entry(icon: Control, title: Control, sub: String, accent: Color, cb: Callable, operator := "") -> Control:
	var p := App.chamfer_card(0, 0.55, App.LINE, accent, 12)
	p.custom_minimum_size = Vector2(0, 88)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.shadow = 0.0
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set("hot", App.CYAN)
	App.bind_tap(p, cb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	if title is Label:
		title.clip_text = true
	col.add_child(title)
	var sl := App.make_label(sub, 13, accent)
	sl.clip_text = true
	col.add_child(sl)
	if not operator.is_empty():
		var badge := preload("res://Scripts/TrophyBadge.gd").new(Profiles.store, operator)
		badge.alignment = BoxContainer.ALIGNMENT_BEGIN
		col.add_child(badge)
	# 子节点不拦截鼠标，点击由卡片本体接收
	for ch in p.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_children(ch)
	return p

## 让容器本身接收点击：子孙一律不拦截鼠标事件
func _ignore_children(n: Node) -> void:
	for ch in n.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_children(ch)

# ---------------------------------------------------------------- 图鉴详情

func _show_char(c: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	Archive.detail(detail_box, c, "characters")

func _show_enemy(e: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	detail_box.add_child(App.latin("HOSTILE FILE", 10, App.DIM2))
	detail_box.add_child(App.make_label(String(e["name"]), 22, App.TEXT))
	detail_box.add_child(App.make_label("HP " + str(e["hp"]) + "　攻击 " + str(e["atk"]) + "　升级值 " + str(e["upgrade"]), 13, App.RED))
	detail_box.add_child(App.hline(App.LINE))
	detail_box.add_child(App.make_label("行动表", 15, App.GOLD))
	for a in e.get("actions", []):
		detail_box.add_child(App.make_rich("[color=#e9e7e2]" + String(a["name"]) + "[/color]：[color=#c3c6cc]" + App.retext(RuleText.mark(String(a["desc"]))) + "[/color]", 14))
	detail_box.add_child(App.make_label("能力", 15, App.GOLD))
	for ab in e.get("abilities", []):
		_ability_block(ab)

func _show_relic(r: Dictionary) -> void:
	_clear(detail_box)
	detail_box.get_parent().set("scroll_vertical", 0)
	Archive.detail(detail_box, r, "relics")

func _ability_block(ab: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	detail_box.add_child(head)
	var nm := App.ability_title(RuleText.ability_name(ab), 16, RuleText.ability_color(ab, App.GOLD if ab.get("core", false) else App.TEXT))
	head.add_child(nm)
	var tag := _ab_tag(ab)
	if tag != "":
		head.add_child(App.make_label(tag, 11, App.GOLD_DIM))
	var cd_txt := ""
	if ab.has("cd"):
		cd_txt = CardDB.text(ab["cd"])
		if cd_txt.length() <= 12:
			head.add_child(App.make_label(cd_txt, 12, App.BLUE))
			cd_txt = ""
	for line in _lines(ab.get("desc", [])):
		detail_box.add_child(App.make_rich("[color=#c3c6cc]" + App.retext(RuleText.mark(String(line))) + "[/color]", 24))
	if cd_txt != "":
		detail_box.add_child(App.make_rich("[color=#d0af62]" + App.num(cd_txt) + "[/color]", 12))

## desc 有的数据是字符串、有的是字符串数组，统一成数组
func _lines(v) -> Array:
	if v is Array:
		return v
	return [v]

func _ab_tag(ab: Dictionary) -> String:
	var tag := ""
	if ab.get("core", false):
		tag = "核心"
	elif ab.get("command", false):
		tag = "统领"
	elif ab.get("high", false):
		tag = "高能"
	elif ab.get("limited", false):
		tag = "限定"
	elif ab.get("tactic", false):
		tag = "战术"
	if ab.get("exclusive", false):
		tag = "专属" if tag == "" else tag + "·专属"
	return tag

# ---------------------------------------------------------------- 输入

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if not k.pressed or k.echo or (k.keycode != KEY_ESCAPE and not (k.keycode == KEY_H and view == "rules")):
		return
	get_viewport().set_input_as_handled()
	if view in ["codex", "settings"]:
		_back_to_menu()
	elif confirming:
		confirming = false
		_refresh()
	else:
		_continue()
