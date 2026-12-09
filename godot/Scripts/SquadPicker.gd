extends VBoxContainer
## Reused by the manual and preset editors. The draft never references a store-owned array.
signal updated
const View := preload("res://Scripts/SquadView.gd")
const Rules := preload("res://Scripts/SquadRules.gd")
const Portrait := preload("res://Scripts/RecruitPortrait.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
const TrophyBadge := preload("res://Scripts/TrophyBadge.gd")
var coop_allowed := true
var picked: Array = []
var chars: Array = []
var grid: GridContainer
var strip: VBoxContainer
var title_label: Label
var suit_label: Label
var status: Label
var repair_hint := ""
var report: PanelContainer
var detail: VBoxContainer
var card_buttons := {}
var profile_store: Store
var unlocked: Array = []

func build(draft: Array, damaged: Array[int] = [], store: Store = null, account: Variant = null) -> void:
	profile_store = store
	if store != null:
		unlocked = store.unlocked_operators(store.active_id() if account == null else String(account))
	picked.assign(draft)
	chars = Rules.candidates(unlocked).filter(func(c): return coop_allowed or not c.get("coopOnly", false))
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	add_child(head)
	title_label = App.title("", 23, App.GOLD)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	head.add_child(App.make_label("可携带干员 · %d" % chars.size(), 15, App.DIM))
	suit_label = App.make_label("", 19, App.TEXT)
	suit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(suit_label)
	strip = VBoxContainer.new()
	add_child(strip)
	status = App.body_label("", 14, App.WARN_INK)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not damaged.is_empty():
		var positions := PackedStringArray(damaged.map(func(i): return str(i + 1)))
		repair_hint = "编队需修复 · 失效位置：%s。请选择替补，再保存新阵容。" % "、".join(positions)
	add_child(status)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	add_child(body)
	var sc := View.scroll(body)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid = GridContainer.new()
	grid.columns = 3 if App.touch_ui() else 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)
	for def in chars:
		grid.add_child(_candidate(def))
	report = App.vgrad_panel(Color("253141"), Color("111a23"), App.LINE2, 6, 13)
	report.custom_minimum_size.x = 345
	body.add_child(report)
	report.hide()
	var rs := View.scroll(report)
	detail = View.column(rs)
	_refresh()

func toggle(key: String) -> void:
	if not card_buttons.has(key):
		return
	if picked.has(key):
		picked.erase(key)
	else:
		var reason := Rules.addition_error(picked, key)
		if not reason.is_empty():
			status.text = reason
			status.show()
			return
		picked.append(key)
	_refresh()
	updated.emit()

func _refresh() -> void:
	var review := Rules.inspect_roster(picked, unlocked)
	title_label.text = "已选 %d / %d" % [picked.size(), Rules.NEED]
	suit_label.text = Rules.suit_summary(review.counts)
	if picked.size() == Rules.NEED:
		repair_hint = ""
	status.text = repair_hint if review.issues.is_empty() else review.error
	status.visible = not status.text.is_empty()
	View.clear(strip)
	strip.add_child(View.slots(picked, review, true))
	for key in card_buttons:
		var btn: Button = card_buttons[key]
		var idx := picked.find(key)
		btn.set_pressed_no_signal(idx >= 0)
		btn.text = ("✓ 已选 %02d" % (idx + 1)) if idx >= 0 else "加入编队"
		btn.add_theme_color_override("font_color", App.GOLD if idx >= 0 else App.TEXT)
		if profile_store != null and idx < 0:
			var reason := Rules.addition_error(picked, key)
			btn.tooltip_text = reason
			if not reason.is_empty():
				btn.text = "已达上限"
				btn.add_theme_color_override("font_color", App.SECONDARY_TEXT)
		else:
			btn.tooltip_text = ""

func _candidate(def: Dictionary) -> Control:
	var ink: Color = App.SUIT_COLOR.get(def.suit, App.DIM)
	var p := App.vgrad_panel(Color("222e3b"), Color("121a24"), App.LINE2, 6, 9, ink.darkened(0.45))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var col := View.column(p)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(head)
	var face := Portrait.new(String(def.get("avatar", "")), def.key, ink)
	head.add_child(face)
	var text := View.column(head)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_child(App.title(def.name, 21))
	text.add_child(App.make_label("%s %s" % [CardDB.SUIT_SYM[def.suit], def.cls], 14, ink.lightened(0.18)))
	if profile_store != null:
		var badge := TrophyBadge.new(profile_store, def.key)
		badge.alignment = BoxContainer.ALIGNMENT_BEGIN
		text.add_child(badge)
	for control in text.get_children():
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(actions)
	var choose := App.button("", 14)
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choose.toggle_mode = true
	choose.pressed.connect(func(): toggle(def.key); _refresh_button(def.key))
	card_buttons[def.key] = choose
	actions.add_child(choose)
	var more := App.button("详情", 14)
	more.pressed.connect(func(): _show_details(def))
	actions.add_child(more)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	App.bind_tap(head, func(): toggle(def.key))
	return p

func _refresh_button(key: String) -> void:
	card_buttons[key].set_pressed_no_signal(picked.has(key))

func _show_details(def: Dictionary) -> void:
	View.clear(detail)
	var close := App.button("关闭详情", 14)
	close.pressed.connect(report.hide)
	detail.add_child(close)
	detail.add_child(App.title(def.name + " · 能力档案", 21, App.GOLD))
	preload("res://Scripts/CodexText.gd").add_body(detail, "characters", def.key)
	detail.get_parent().scroll_vertical = 0
	report.show()
