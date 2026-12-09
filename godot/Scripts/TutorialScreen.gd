extends Control
## 规则教程：左侧步骤轨 + 右侧单侧切角详情面板（分页）

var main: Control
var idx := 0
var rail: VBoxContainer
var detail: VBoxContainer
var step_label: Label
var prev_btn: Button
var next_btn: Button

const SECTIONS := [
	["目标", "用调度牌指挥干员探索、升级并迎战各关卡的最终敌人。全队共享核心 HP，归零即失败。罗德岛训练室不设通关条件。"],
	["回合结构", "① 抽牌阶段：抽 4 张调度牌进入调度区（手牌）\n② 出牌阶段：打出任意张牌，每张必须与弃牌堆顶「同点数」或「同花色」\n③ 调度：打出的牌的花色决定哪些角色行动，每名角色执行一次基础行动或战术。打出牌后无单位被调度，则调度进度 +1；满 3 层清零并抽 1 张调度牌，进度跨轮保留。\n④ 弃牌阶段：弃至 8 张，然后进入敌方回合"],
	["基础行动", "攻击：对距离内的敌人造成等同攻击力的伤害\n移行：移动 1 格（朝后移动会转向）\n占领：推进所在房间的任务\n待机：什么也不做，直接结束该角色的调度"],
	["招募与前线", "普通任务可以提供招募或藏品。招募时从候选中选一名干员，登场后可用对应花色调度。\n顶部的「前线」显示当前人数与上限；满员再招募时，需要选择一名前线干员退役。\n点「已有藏品」可查看本局所得和装备状态。"],
	["楼层通道", "多层地图只有每层第一格与最后一格可以上下层移行。相邻层同列间移动花 1 步，不改变朝向。\n地图以双箭头标记通道，选择移行后可达的房间以薄荷青高亮。\n我方和敌方的攻击距离、敌人的追击都按实际可通行的最短路径计算。"],
	["藏品升级", "装备类藏品没有独立升级区：把牌分给持有者，装备和角色能力就会用同一批牌判定 CD。\n已有藏品面板只显示装备角色；获得新装备时才会出现装备对象的选择。\n非装备类藏品仍有自己的升级区。"],
	["CD 语法", "X / Y / Z 任意点数且互不相同　　X+1、2X 与 X 成代数关系\n同一组中重复 X 要求不同实体牌且点数相同，默认不限花色：镜匠⑤要四张同点，白金⑤还需一张比该点数大 1 的牌。\nA = 1~3　　B = 4~5　　C = 6\n红色牌 / 黑色牌 / ♦牌 / ♣牌\n「3 张牌」只看数量　　「点数之和 ≥ 25」指升级区全部牌\nCD① + CD② 同时满足（各算各的，牌可重叠）"],
	["关键词", "力量：造成的伤害 + 层数\n防护：抵挡等量伤害，单位回合开始时消失\n点燃：施加时立即结算等于当前层数的无来源伤害，可被缓冲和防护抵消\n中毒：单位回合结束时受到层数伤害\n缓冲：受到一次会减少 HP 的伤害时，消耗 1 层完全抵消该次伤害\n操控：该行为由玩家全权选择，哪怕只有一个选项\n无限升级：每多凑齐一组 CD 就多一层效果\n限定战术：每局一次　　高能战术：发动时弃置满足 CD 的一组牌"],
	["关卡 1 · 切尔诺伯格", "1-1 石棺：无限任务「唤醒」需求 2 → 抽 3 张升级牌\n1-2 尘烟小径：任务「救助伤员」需求 3 → 招募\n1-3 废墟街道：初始源石虫\n1-4 灰色公园：封锁，击败源石虫后解锁，无限任务「清理障碍」需求 2 → 抽 4 张\n1-5 落红之树：任务「摘取果实」需求 1 → 二选一藏品"],
	["切尔诺伯格 · 时间之轮", "T10【险路恶敌】：进入挑战领域 1-5（1 层 × 5 室，与主地图互不通行，房间内空无一物）。全体角色从 1-1 出发，整合运动士兵在 1-5 登场。击败他即通关。"],
	["关卡 2 · 龙门外环", "五层城区，只有每层首尾可跨层。滚轮缩放、左键拖图；点击干员头像定位，「全图」缩回概览。右击任务查看需求、次数与奖励。驻军实际受伤或有我方距离不超过 1 格时永久警戒。\nT7 可能投放增援；T11 冻结外层任务但不封路；T14 迎战灰闸。半血后的新预告范围更大，主炮至多攻击两个房间。若预告附带「重炮余震」，标记格内所有角色会在主炮后各受 3 点伤害，退出标记区可躲避两段。"],
	["操作提示", "· 单击手牌出牌；也可以按住牌向上拖出手牌区后松手，拖回则取消\n· 点击角色或敌人查看详情和关键词释义\n· 右击任务查看需求和完成奖励\n· 出牌阶段可以随时点「战术翻滚」发动克洛丝②\n· 无牌可接时，可从行动栏弃首张，或点选一张手牌弃置；两种方式都会结束本席出牌\n· 战斗中按 H，或点「暂停 → 规则速查」；查阅不会结束本局，返回继续
· Esc 取消当前选择；规则速查打开时先关闭速查
· 触屏：拖动和双指缩放龙门地图，轻点顶部时间之轮／调度进度查看详情，拖动战场记录可回看"],
]

func setup(m: Control, args: Dictionary) -> void:
	main = m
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
	crumb.add_child(App.latin("FIELD MANUAL  //  TUTORIAL", 12, App.DIM2))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumb.add_child(csp)
	crumb.add_child(App.index_label("0005", "MANUAL"))

	col.add_child(_gap(12))
	col.add_child(App.deco_rule())
	col.add_child(_gap(24))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	var back := App.button("← 返回", 15)
	back.custom_minimum_size = Vector2(112, 44)
	if args.has("return_to_lesson"):
		back.text = "← 继续实战"
		back.pressed.connect(args.return_to_lesson)
	else:
		back.pressed.connect(func(): App.goto("menu"))
	head.add_child(back)
	var bar := App.bar(App.GOLD, 3, 34)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(bar)
	var ttl := App.title("规则教程", 34, App.TEXT)
	ttl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ttl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	step_label = App.latin("", 12, App.GOLD_DIM)
	step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(step_label)

	col.add_child(_gap(18))
	col.add_child(App.hline(App.LINE2))
	col.add_child(_gap(20))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	col.add_child(body)

	var rail_wrap := VBoxContainer.new()
	rail_wrap.custom_minimum_size = Vector2(360, 0)
	rail_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(rail_wrap)
	rail_wrap.add_child(App.latin("CONTENTS", 10, App.DIM2))
	rail_wrap.add_child(_gap(10))
	rail = VBoxContainer.new()
	rail.add_theme_constant_override("separation", 3)
	var contents := App.scroll()
	contents.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	contents.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_wrap.add_child(contents)
	rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_child(rail)

	var dp := App.chamfer_card(28, 0.88, App.LINE, App.GOLD, 30)
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(dp)
	App.deco(dp, {"emboss": 0.0, "brackets": true, "reg": true, "ruler": true, "scan": 0.05})
	var dscroll := App.scroll()
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.custom_minimum_size = Vector2(0, 340)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 0)
	dp.add_child(pv)
	pv.add_child(dscroll)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	dscroll.add_child(detail)
	pv.add_child(_gap(10))
	pv.add_child(App.hline(App.LINE))
	pv.add_child(_gap(8))
	var pfoot := HBoxContainer.new()
	pfoot.add_theme_constant_override("separation", 10)
	pv.add_child(pfoot)
	pfoot.add_child(App.latin("SOURCE  /  FIELD MANUAL REV.2", 10, App.DIM2))
	var pfs := Control.new()
	pfs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pfoot.add_child(pfs)
	pfoot.add_child(App.latin("战斗中按 H 速查", 10, App.DIM2))
	pfoot.add_child(_gap_h(20))

	col.add_child(_gap(14))
	col.add_child(App.hline(App.LINE))
	col.add_child(_gap(8))
	var band := HBoxContainer.new()
	band.add_theme_constant_override("separation", 28)
	col.add_child(band)
	for kv in [["SECTIONS", str(SECTIONS.size())], ["REVISION", "2.0"]]:
		band.add_child(App.latin(String(kv[0]), 10, App.DIM2))
		band.add_child(App.latin(String(kv[1]), 10, App.GOLD_DIM))
	band.add_child(_gap_h(24))
	var bsp := Control.new()
	bsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	band.add_child(bsp)
	band.add_child(App.latin("点击下方按钮翻页", 10, App.DIM2))

	col.add_child(_gap(16))
	col.add_child(App.hline(App.LINE))
	col.add_child(_gap(10))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	col.add_child(foot)
	prev_btn = App.button("← 上一步", 15)
	prev_btn.custom_minimum_size = Vector2(130, 44)
	prev_btn.pressed.connect(func(): _page(-1))
	foot.add_child(prev_btn)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp2)
	foot.add_child(App.latin("左上角继续实战" if args.has("return_to_lesson") else "左上角返回主菜单", 10, App.DIM2))
	foot.add_child(_gap_h(16))
	next_btn = App.button("下一步 →", 15, true)
	next_btn.custom_minimum_size = Vector2(150, 44)
	next_btn.pressed.connect(func(): _page(1))
	foot.add_child(next_btn)

	_render()

func _gap(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _gap_h(px: int) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(px, 0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _page(d: int) -> void:
	idx = clampi(idx + d, 0, SECTIONS.size() - 1)
	_render()

func _render() -> void:
	step_label.text = "STEP  " + str(idx + 1).pad_zeros(2) + " / " + str(SECTIONS.size()).pad_zeros(2)

	for c in rail.get_children():
		rail.remove_child(c)
		c.queue_free()
	for i in SECTIONS.size():
		rail.add_child(_rail_item(i, String(SECTIONS[i][0])))
	var contents := rail.get_parent() as ScrollContainer
	contents.ensure_control_visible.call_deferred(rail.get_child(idx))

	var reader := detail.get_parent() as ScrollContainer
	reader.scroll_vertical = 0
	for c in detail.get_children():
		detail.remove_child(c)
		c.queue_free()
	var s: Array = SECTIONS[idx]
	detail.add_child(App.index_label(str(idx + 1).pad_zeros(2), "SECTION", 10))
	detail.add_child(_gap(10))
	var big := App.make_label(str(idx + 1).pad_zeros(2), 58, Color(App.GOLD.r, App.GOLD.g, App.GOLD.b, 0.16))
	big.add_theme_font_override("font", App.head_font())
	detail.add_child(big)
	detail.add_child(App.title(String(s[0]), 28, App.TEXT))
	detail.add_child(_gap(6))
	detail.add_child(App.hline(App.LINE2))
	detail.add_child(_gap(8))
	var body := App.make_rich("[color=#c9ccd1]" + App.retext(RuleText.mark(String(s[1]))) + "[/color]", 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_constant_override("line_separation", 8)
	detail.add_child(body)

	prev_btn.disabled = idx == 0
	next_btn.disabled = idx >= SECTIONS.size() - 1
	prev_btn.modulate.a = 1.0 if not prev_btn.disabled else 0.42
	next_btn.modulate.a = 1.0 if not next_btn.disabled else 0.42

func _rail_item(i: int, name: String) -> Control:
	var on := i == idx
	var p := App.chamfer_card(0, 0.0, Color(0, 0, 0, 0), App.GOLD if on else Color(0, 0, 0, 0), 14)
	p.custom_minimum_size = Vector2(0, 46)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.emboss = 0.0 if not on else 0.35
	p.shadow = 0.0
	if on:
		p.fill = Color(App.CYAN_DEEP.r, App.CYAN_DEEP.g, App.CYAN_DEEP.b, 0.85)
		p.set("hot", Color(0, 0, 0, 0))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	var no := App.latin(str(i + 1).pad_zeros(2), 11, App.GOLD if on else App.DIM2)
	no.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(no)
	var nm := App.make_label(name, 17, App.TEXT if on else App.DIM)
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(nm)
	var arrow := App.make_label("›", 18, App.GOLD if on else Color(0, 0, 0, 0))
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	for ch in row.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	App.bind_tap(p, func():
		idx = i
		_render())
	if App.touch_ui():
		p.custom_minimum_size.y = 58
	return p
