extends RefCounted
## Archive pages and character readers share the ordered Notion blocks.

const Source := preload("res://Scripts/NotionCodexData.gd")
const Badge := preload("res://Scripts/TrophyBadge.gd")
static var _bold_title: FontVariation

static func entry(section: String, key: String) -> Dictionary:
	return Source.DATA.get(section, {}).get(key, {})

static func _run_markup(run: Dictionary) -> String:
	var text := String(run.text).replace("[", "[lb]")
	if run.get("code", false):
		text = "[code]" + text + "[/code]"
	if run.get("italic", false):
		text = "[i]" + text + "[/i]"
	if run.get("bold", false):
		text = "[b]" + text + "[/b]"
	if run.get("underline", false):
		text = "[u]" + text + "[/u]"
	if run.get("strike", false):
		text = "[s]" + text + "[/s]"
	if run.get("link", ""):
		var url := String(run.link).replace("[", "%5B").replace("]", "%5D")
		text = "[url=" + url + "]" + text + "[/url]"
	if run.get("bg_hex", ""):
		text = "[bgcolor=" + String(run.bg_hex) + "]" + text + "[/bgcolor]"
	if run.get("fg_hex", ""):
		text = "[color=" + String(run.fg_hex) + "]" + text + "[/color]"
	return text

static func paragraph(block: Dictionary, heading := false) -> RichTextLabel:
	var parts := PackedStringArray()
	for run: Dictionary in block.runs:
		parts.append(_run_markup(run))
	var label := App.make_rich("".join(parts), App.FONT_MAIN)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.set_meta("codex_block", block.get("block_id", ""))
	label.add_theme_constant_override("line_separation", 0)
	label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	# Underlining, like colour and weight, comes from the source span.
	label.meta_underlined = false
	if heading:
		if not _bold_title:
			_bold_title = FontVariation.new()
			_bold_title.base_font = App.ability_title_font()
			_bold_title.variation_embolden = 0.45
		label.add_theme_font_override("normal_font", App.ability_title_font())
		label.add_theme_font_override("bold_font", _bold_title)
	return label

static func list_title(section: String, def: Dictionary) -> RichTextLabel:
	var block: Dictionary = entry(section, def.key).get("title", {"runs": [{"text": def.name}]})
	return paragraph(block, true)

static func detail(box: VBoxContainer, def: Dictionary, section: String) -> void:
	var item := entry(section, def.key)
	if item.is_empty():
		box.add_child(App.make_label(def.name, 24))
		box.add_child(App.make_label("图鉴资料尚未载入", 14, App.DIM))
		return
	var title := paragraph(item.title, true)
	if section == "relics":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(App.relic_icon(def.name, def.no, 64))
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(title)
		box.add_child(row)
	else:
		box.add_child(title)
		if not def.get("token", false):
			var badge := Badge.new(Profiles.store, def.key)
			badge.alignment = BoxContainer.ALIGNMENT_BEGIN
			box.add_child(badge)
		var suit: String = def.get("suit", "")
		box.add_child(App.make_label("%s · %s %s" % [def.cls, CardDB.SUIT_NAME.get(suit, "无花色"), CardDB.SUIT_SYM.get(suit, "")], 14, App.SUIT_COLOR.get(suit, App.DIM)))
	box.add_child(App.hline(App.LINE))
	add_body(box, section, def.key)

static func add_body(box: VBoxContainer, section: String, key: String) -> void:
	var item := entry(section, key)
	if item.is_empty():
		box.add_child(App.make_label("图鉴资料尚未载入", 14, App.DIM))
		return
	var body := VBoxContainer.new()
	body.name = "CodexBody"
	body.set_meta("codex_key", key)
	body.add_theme_constant_override("separation", 0)
	box.add_child(body)
	for block: Dictionary in item.intro:
		body.add_child(paragraph(block))
	for i in item.groups.size():
		var group: Dictionary = item.groups[i]
		if i > 0:
			# A shaped body line tracks live font scaling and the actual font metrics.
			var blank := paragraph({"runs": [{"text": "\u200b"}]})
			blank.name = "BlankLine%d" % i
			body.add_child(blank)
		if group.title != null:
			body.add_child(paragraph(group.title, true))
		for block: Dictionary in group.blocks:
			body.add_child(paragraph(block))
