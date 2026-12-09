extends RefCounted
## Shared tactical dossier pieces; no persisted state in any of these controls.
const Rules := preload("res://Scripts/SquadRules.gd")
const Portrait := preload("res://Scripts/RecruitPortrait.gd")

static func page(parent: Control) -> VBoxContainer:
	parent.add_child(App.page_chrome(0.92, 0.018, 22.0))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 46 if side in ["left", "right"] else 28)
	parent.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)
	return col

static func scroll(parent: Control) -> ScrollContainer:
	var sc := App.scroll()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	return sc

static func column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	parent.add_child(col)
	return col

static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

static func slots(keys: Array, review: Dictionary, draft := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var defs := Rules.by_key()
	for i in Rules.NEED:
		var def: Dictionary = {} if i >= keys.size() or i in review.unusable else defs[keys[i]]
		var is_bad: bool = review.issues.has(i)
		var ink: Color = App.ALERT if is_bad else App.SUIT_COLOR.get(def.get("suit", ""), App.LINE2)
		var box := App.vgrad_panel(Color("263442") if draft else Color("24333b"), Color("141d27"), ink.darkened(0.35), 4, 7)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size.y = 62
		if is_bad:
			box.tooltip_text = "第 %d 槽 · %s" % [i + 1, review.issues[i]]
		row.add_child(box)
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		box.add_child(cell)
		if not def.is_empty():
			var picture := Control.new()
			picture.custom_minimum_size = Vector2(44, 44)
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(picture)
			var art := Portrait.new(String(def.get("avatar", "")), def.key, ink)
			art.scale = Vector2.ONE * (44.0 / Portrait.FRAME.x)
			picture.add_child(art)
		else:
			cell.add_child(App.make_label("!" if is_bad else "＋", 16, ink if is_bad else App.DIM))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(info)
		var name_tag := App.make_label(String(def.get("name", "失效 · %02d" % (i + 1) if is_bad else "空位 · %02d" % (i + 1))), 14, App.TEXT if not def.is_empty() else App.DIM)
		name_tag.clip_text = true
		name_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(name_tag)
		if not def.is_empty():
			var role: String = "未解锁" if i in review.locked else ("超限" if is_bad else def.cls)
			var tag := App.make_label("%s %s" % [CardDB.SUIT_SYM[def.suit], role], 12, ink.lightened(0.22))
			tag.clip_text = true
			info.add_child(tag)
	return row

static func preset_card(title: String, keys: Array, selected := false, unlocked: Variant = null) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	var head := HBoxContainer.new()
	box.add_child(head)
	var label := App.title(("✓ " if selected else "") + title, 22, App.GOLD if selected else App.TEXT)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(label)
	var review := Rules.inspect_roster(keys, unlocked)
	var valid: bool = review.error.is_empty()
	head.add_child(App.make_label("8/8" if valid else "! 编队需修复 · %d/8" % keys.size(), 16, App.GOLD if valid else App.ALERT))
	var summary := App.make_label(Rules.suit_summary(review.counts), 19, App.TEXT)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(summary)
	box.add_child(slots(keys, review))
	if not valid:
		var reason := App.make_label(review.error, 15, App.WARN_INK)
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(reason)
	return box
