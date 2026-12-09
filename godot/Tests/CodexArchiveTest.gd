extends SceneTree
## Run once per window size / font scale, using -- --scale=150 --out=<new folder>.
const Source := preload("res://Scripts/NotionCodexData.gd")
var host: Control
var scale_percent := 100
var out := ""
var errors: Array[String] = []
var pages: Array = []
var samples: Array = []
var tags := RegEx.new()

func _initialize() -> void:
	start.call_deferred()

func verify(ok: bool, message: String) -> bool:
	if not ok:
		errors.append(message)
		printerr("FAIL ", message)
	return ok

func settle() -> void:
	for i in 3:
		await process_frame

func press(node: Control, caption: String) -> void:
	for b: Button in node.find_children("*", "Button", true, false):
		if b.text == caption and b.is_visible_in_tree():
			b.pressed.emit()
			return
	verify(false, "no button " + caption)

func start() -> void:
	var source_hash := FileAccess.get_sha256("res://Scripts/NotionCodexData.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			scale_percent = arg.trim_prefix("--scale=").to_int()
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if "--logical-window" in OS.get_cmdline_user_args():
		root.content_scale_size = root.size
	var settings := root.get_node("Settings")
	settings.config_path = "user://codex-archive-test.cfg"
	settings.set_value("font_scale", scale_percent)
	tags.compile("\\[(/?)([a-z]+)(?:=([^\\]]*))?\\]")
	DirAccess.make_dir_recursive_absolute(out)
	host = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(host)
	await settle()
	press(host.current_screen, "干员图鉴")
	await settle()
	await entrance(host.current_screen, "menu")
	# Use the same pause controls as a player inside a single-player training battle.
	host.show_screen("battle", {"level": 0, "demo": true, "official_run": false})
	await settle()
	press(host.current_screen, "暂停")
	await settle()
	press(host.pause_screen, "图鉴")
	await settle()
	await entrance(host.pause_screen, "pause")
	host.close_pause()
	verify(source_hash == FileAccess.get_sha256("res://Scripts/NotionCodexData.gd"), "runtime data changed during the test")
	var result := {"version": ProjectSettings.get_setting("application/config/version"), "viewport": str(root.size),
		"scale": scale_percent, "logical_size": str(host.size), "source_sha256": source_hash,
		"pages": pages, "samples": samples, "errors": errors}
	var f := FileAccess.open(out.path_join("layout.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "\t"))
	f.close()
	root.get_node("Music").player.stop()
	host.queue_free()
	await settle()
	print("CODEX ARCHIVE ", root.size, " ", scale_percent, "%: ", pages.size(), " pages, ", errors.size(), " errors")
	quit(int(not errors.is_empty()))

func entrance(screen: Control, origin: String) -> void:
	for section in ["characters", "relics"]:
		press(screen, "干员" if section == "characters" else "藏品")
		await settle()
		var grid := screen.find_children("*", "GridContainer", true, false)[0] as GridContainer
		var defs: Array = GameData.DATA.CHARACTERS if section == "characters" else GameData.DATA.RELICS
		verify(grid.get_child_count() == defs.size(), origin + " list coverage " + section)
		for i in defs.size():
			var def: Dictionary = defs[i]
			var item: Dictionary = Source.DATA[section].get(def.key, {})
			var id := "%s/%s" % [origin, def.key]
			if not verify(not item.is_empty(), id + " missing Notion data"):
				continue
			var card := grid.get_child(i) as Control
			var card_title := card.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel
			verify(matches(card_title, item.title), id + " list title runs")
			verify(card.get_global_rect().grow(1).encloses(card_title.get_global_rect()) and card_title.get_content_width() <= ceili(card_title.size.x) + 1, id + " list title clipped")
			var list_scroll := grid.get_parent() as ScrollContainer
			list_scroll.ensure_control_visible(card)
			await process_frame
			var hit := card.get_global_rect().intersection(list_scroll.get_global_rect())
			verify(hit.has_area(), id + " visible list card")
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = down
				click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
				click.position = hit.get_center()
				root.push_input(click, true)
			await settle()
			var box: VBoxContainer = screen.detail_box
			if not verify(box.has_node("CodexBody"), id + " detail"):
				continue
			var title := box.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel
			verify(matches(title, item.title), id + " detail title runs")
			if section == "characters":
				verify(box.has_node("Trophy_" + def.key) == not def.get("token", false), id + " trophy")
			var entry_checks := inspect_body(box, item, def, section, id)
			entry_checks.merge({"entry": def.key, "entrance": origin, "section": section})
			pages.append(entry_checks)
			if def.key == "platinum":
				for n in [0, 4]:
					var group: Dictionary = item.groups[n]
					var effect: Dictionary = group.blocks[1]
					await sample_page(origin + ("-platinum" if n == 0 else "-platinum-S"), box, group.title,
						[[group.title, "blue" if n == 0 else "purple"], [effect, "yellow"]])
			elif def.key == "r18":
				var effect: Dictionary = item.groups[0].blocks.back()
				await sample_page(origin + "-r18", box, item.title, [[item.title, "blue"]])
				await sample_page(origin + "-r18-effect", box, effect, [[effect, "red"], [effect, "default"]])
			elif def.key == "yanyou":
				for block: Dictionary in item.intro:
					if block.runs[0].bg_hex:
						await sample_page(origin + "-yanyou", box, block, [[block, "red_background"], [block, "yellow"]])

func source_label(box: Control, block: Dictionary) -> RichTextLabel:
	for label: RichTextLabel in box.find_children("*", "RichTextLabel", true, false):
		if label.get_meta("codex_block") == block.block_id:
			return label
	return null

func sample_page(file: String, box: Control, anchor: Dictionary, probes: Array) -> void:
	var scroll := box.get_parent() as ScrollContainer
	var first := source_label(box, anchor)
	if not verify(first != null, file + " anchor"):
		return
	scroll.scroll_vertical += floori(first.global_position.y - scroll.global_position.y)
	await settle()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	verify(image.save_png(out.path_join(file + ".png")) == OK, "screenshot " + file)
	for probe in probes:
		var block: Dictionary = probe[0]
		var color_name: String = probe[1]
		var label := source_label(box, block)
		if not verify(label != null, file + " target"):
			continue
		var color := label.get_theme_color("default_color")
		if color_name.ends_with("_background"):
			color = Color(Source.DATA.palette.bg[color_name.trim_suffix("_background")])
		elif color_name != "default":
			color = Color(Source.DATA.palette.fg[color_name])
		var region := label.get_global_rect().intersection(scroll.get_global_rect())
		var ratio := Vector2(image.get_size()) / host.size
		var clip := Rect2i(Rect2(region.position * ratio, region.size * ratio)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var count := 0
		var antialiased := 0
		var target := Vector3(color.r8, color.g8, color.b8)
		for y in range(clip.position.y, clip.end.y):
			# Small windows downsample the canvas. Compare partially covered glyphs
			# against the same scanline's background as well as opaque interiors.
			var edge := image.get_pixel(clip.end.x - 1, y)
			var base := Vector3(edge.r8, edge.g8, edge.b8)
			var ink := target - base
			for x in range(clip.position.x, clip.end.x):
				var pixel := image.get_pixel(x, y)
				if maxi(maxi(absi(pixel.r8 - color.r8), absi(pixel.g8 - color.g8)), absi(pixel.b8 - color.b8)) <= 2:
					count += 1
				elif ratio.y < 1 and ink.length_squared() > 0:
					var measured := Vector3(pixel.r8, pixel.g8, pixel.b8) - base
					var alpha := measured.dot(ink) / ink.length_squared()
					if alpha >= 0.8 and alpha <= 1:
						var residual := (measured - alpha * ink).abs()
						if maxf(residual.x, maxf(residual.y, residual.z)) <= 2:
							antialiased += 1
		verify(count + antialiased >= 5, "%s %s #%s only %d pixels" % [file, color_name, color.to_html(false), count + antialiased])
		samples.append({"file": file + ".png", "block": block.block_id, "color": color_name, "hex": "#" + color.to_html(false),
			"pixels": count, "antialiased": antialiased, "rect": [clip.position.x, clip.position.y, clip.size.x, clip.size.y]})

func matches(label: RichTextLabel, block: Dictionary) -> bool:
	var plain := ""
	var expected: Array = []
	for run: Dictionary in block.runs:
		var style := {}
		for pair in [["bold","b"],["italic","i"],["underline","u"],["strike","s"],["code","code"]]:
			if run.get(pair[0], false):
				style[pair[1]] = ""
		for pair in [["fg_hex","color"],["bg_hex","bgcolor"],["link","url"]]:
			if run.get(pair[0], ""):
				style[pair[1]] = String(run[pair[0]])
		plain += run.text
		for i in String(run.text).length():
			expected.append(style)
	if label.get_parsed_text() != plain or label.get_meta("codex_block") != block.get("block_id", ""):
		printerr("Block ", block.block_id, " expected ", plain, " got ", label.get_parsed_text())
		return false
	# Independently decode the markup actually passed to Godot, at character offsets.
	var active := {}
	var src := label.text
	var offset := 0
	var cursor := 0
	for token in tags.search_all(src):
		for i in range(cursor, token.get_start()):
			if offset >= expected.size() or expected[offset] != active:
				return false
			offset += 1
		var tag := token.get_string(2)
		if tag == "lb":
			if offset >= expected.size() or expected[offset] != active:
				return false
			offset += 1
		elif token.get_string(1) == "/":
			active.erase(tag)
		else:
			active[tag] = token.get_string(3)
		cursor = token.get_end()
	for i in range(cursor, src.length()):
		if offset >= expected.size() or expected[offset] != active:
			return false
		offset += 1
	return offset == expected.size()

func inspect_body(box: Control, item: Dictionary, def: Dictionary, section: String, id: String) -> Dictionary:
	var body := box.get_node("CodexBody") as VBoxContainer
	var blocks: Array = item.intro.duplicate()
	for i in item.groups.size():
		var group: Dictionary = item.groups[i]
		if i > 0:
			blocks.append(null)
		if group.title != null:
			if section == "characters" and i < def.abilities.size():
				var title := ""
				for run in group.title.runs:
					title += String(run.text)
				var prefix := RuleText.S_MARK if i == 4 else RuleText.no(i)
				verify(title.begins_with(prefix + "【") and title.count(prefix + "【") == 1, id + " numbering: " + title)
			blocks.append(group.title)
		blocks.append_array(group.blocks)
	var gaps := []
	var lines := 0
	if not verify(body.get_child_count() == blocks.size(), id + " block count"):
		return {}
	for i in blocks.size():
		var label := body.get_child(i) as RichTextLabel
		if blocks[i] == null:
			var prev := body.get_child(i - 1) as RichTextLabel
			var next := body.get_child(i + 1) as RichTextLabel
			var last := prev.get_line_count() - 1
			var gap := next.position.y + next.get_line_offset(0) - (prev.position.y + prev.get_line_offset(last) + prev.get_line_height(last))
			var body_height := label.get_theme_font("normal_font").get_height(label.get_theme_font_size("normal_font_size"))
			verify(absf(gap - body_height) <= 1.01 and label.get_line_count() == 1, "%s gap %.1f vs %.1f" % [id, gap, body_height])
			gaps.append([gap, body_height])
		else:
			verify(matches(label, blocks[i]), "%s block %s text/style" % [id, blocks[i].get("block_id")])
			verify(label.get_content_height() <= ceili(label.size.y) + 1 and label.get_content_width() <= ceili(label.size.x) + 1, id + " paragraph clipped")
			lines += label.get_line_count()
	var scroll := box.get_parent() as ScrollContainer
	verify(host.get_global_rect().grow(1).encloses(scroll.get_global_rect()), id + " detail viewport")
	return {"blocks": blocks.size() - gaps.size(), "lines": lines, "group_gaps": gaps, "width": body.size.x}
