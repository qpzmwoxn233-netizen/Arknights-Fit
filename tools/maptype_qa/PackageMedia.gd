extends RefCounted
## Run externally against an exported private package.
const Art := preload("res://Scripts/SPortraitAssets.gd")
const KillArt := preload("res://Scripts/KillPortraitAssets.gd")
const KillCard := preload("res://Scripts/KillCutIn.gd")
# RGBA signature of the private S import from 立绘_白金_2.png (trim, 768px).
const PLATINUM_S_PIXELS := "2417a1679227ea14ef10b4ccdc0041e22bb125e8f88931875df00f05c953acc5"
const S_INTRO := 0.18
const S_HOLD := 2.00
const S_FADE := 0.30
var main: Control
var passed := 0
var failed := 0
var lines: Array[String] = []

func check(value: bool, label: String) -> void:
	lines.append(("PASS " if value else "FAIL ") + label)
	if value:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		printerr("FAIL ", label)

func wait_(seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout

func shot(dir: String, name_: String) -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var err := main.get_viewport().get_texture().get_image().save_png(dir + "/" + name_ + ".png")
	check(err == OK, "screenshot " + name_)

func audit() -> void:
	print("VERSION ", ProjectSettings.get_setting("application/config/version"), " editor=", OS.has_feature("editor"), " user_dir=", OS.get_user_data_dir())
	for key in Art.ENTRIES:
		var item := Art.load_cut_in(key)
		check(not item.is_empty() and item[0].resource_path == Art.PRIVATE + key + ".png" and item[1].has_area(), "S art " + key)
		imported(Art.PRIVATE + key + ".png")
	for key: String in Art.ELITE_ZERO_AVATARS:
		var path: String = Art.ELITE_ZERO_AVATARS[key][1]
		var avatar := App.avatar_texture(Art.ELITE_ZERO_AVATARS[key][0])
		check(avatar != null and avatar.resource_path == path, "elite zero " + key)
		imported(path)
		if avatar is AtlasTexture:
			imported(avatar.atlas.resource_path)
	for key: String in Sfx.VOICE_MANIFEST.data:
		for kind: String in Sfx.VOICE_MANIFEST.data[key].clips:
			var paths := Sfx.operator_voice_paths(key, kind, Art.PRIVATE)
			check(Sfx.voice_clip_count(key, kind) == paths.size(), "%s/%s count" % [key, kind])
			for path in paths:
				var clip := load(path) as AudioStream
				imported(path)
				check(clip != null and clip.get_length() > 0.0, "voice " + path)
	for key in ["platinum", "wayfarer"]:
		for slot in ["occupy", "move", "task_complete", "kill", "command" if key == "platinum" else "tactic"] + (["tactic"] if key == "platinum" else []):
			var clip := Sfx.presentation_clip(key, slot)
			check(clip != null and clip.get_length() > 0.0, "Foley " + key + " " + slot)
	var icon := App.avatar_texture(Art.ENGINE_ICON)
	check(icon != null and icon.resource_path == Art.PRIVATE_ENGINE_ICON, "official skill icon")
	check(Sfx.presentation_clip("", "s_activation") != null, "ui upgrade stream")
	imported(Art.PRIVATE_ENGINE_ICON)
	imported(Sfx.PRIVATE_ACTIVATION)

func _pixel_hash(tex: Texture2D) -> String:
	var im := tex.get_image()
	if im == null:
		return ""
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	var bytes := im.get_data()
	# Preserve the full alpha channel and opaque RGB, ignoring importer edge bleed.
	for i in range(0, bytes.size(), 4):
		if bytes[i + 3] != 255:
			bytes[i] = 0
			bytes[i + 1] = 0
			bytes[i + 2] = 0
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func _matches_kill(key: String, tex: Texture2D) -> bool:
	var row: Dictionary = KillArt.Manifest.ENTRIES.get(key, {})
	return not row.is_empty() and tex != null and tex.resource_path == row.private_path and _pixel_hash(tex) == row.pixel_sha256

# Compare the actual framebuffer against the E0 image at named anatomy landmarks.
# All screen coordinates are framebuffer pixels, including window content scaling.
func _framing(cut: Control, key: String, screen: Image, dir: String) -> void:
	var tex: Texture2D = cut.drawn_portrait
	if tex == null:
		check(false, "no portrait pixels for framing " + key)
		return
	var row: Dictionary = KillArt.Manifest.ENTRIES[key]
	var crop: Array = row.crop_ltrb
	var head: Array = row.head_ltrb
	var unit_to_view := cut.get_global_transform_with_canvas()
	var view_to_px := Vector2(screen.get_size()) / cut.get_viewport_rect().size
	var logical: Rect2 = unit_to_view * cut.card_rect(cut.cue)
	var box := Rect2(logical.position * view_to_px, logical.size * view_to_px)
	var scale_y := (box.size.y - 2 * view_to_px.y) / tex.get_height()
	var scale_x := scale_y * view_to_px.x / view_to_px.y
	var scale_px := Vector2(scale_x, scale_y)
	var panel_left := box.position.x + box.size.x * 0.5
	var center_x := (panel_left + box.end.x - 10 * view_to_px.x) * 0.5
	var origin := Vector2(center_x - tex.get_width() * scale_x * 0.5, box.position.y + view_to_px.y)
	var crop_pos := Vector2(crop[0], crop[1])
	var head_start := origin + (Vector2(head[0], head[1]) - crop_pos) * scale_px
	var head_end := origin + (Vector2(head[2], head[3]) - crop_pos) * scale_px
	var top_gap := (head_start.y - box.position.y) / box.size.y
	check(head_start.x >= panel_left and head_end.x <= box.end.x - 20 * view_to_px.x and top_gap >= 0 and top_gap <= 0.10, "full head in right panel " + key)
	var ref := tex.get_image()
	ref.convert(Image.FORMAT_RGBA8)
	ref.resize(maxi(1, roundi(tex.get_width() * scale_x)), maxi(1, roundi(tex.get_height() * scale_y)), Image.INTERPOLATE_TRILINEAR)
	for landmark: String in row.focus_px:
		var px: Array = row.focus_px[landmark]
		var offset := (Vector2(px[0], px[1]) - crop_pos) * scale_px
		var at := origin + offset
		var radius := clampi(roundi(box.size.y * 0.035), 3, 10)
		var error := 0.0
		var samples := 0
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var screen_px := Vector2i(at.floor()) + Vector2i(dx, dy)
				# Sample at the same subpixel center as the on-screen textured polygon.
				var sample_pos := (Vector2(screen_px) + Vector2(0.5, 0.5) - origin) * Vector2(ref.get_size()) / (tex.get_size() * scale_px) - Vector2(0.5, 0.5)
				var ref_px := Vector2i(sample_pos.floor())
				if not Rect2i(Vector2i.ZERO, ref.get_size() - Vector2i.ONE).has_point(ref_px) or not Rect2i(Vector2i.ZERO, screen.get_size()).has_point(screen_px):
					continue
				var frac := sample_pos - Vector2(ref_px)
				var upper := ref.get_pixelv(ref_px).lerp(ref.get_pixelv(ref_px + Vector2i.RIGHT), frac.x)
				var lower := ref.get_pixelv(ref_px + Vector2i.DOWN).lerp(ref.get_pixelv(ref_px + Vector2i.ONE), frac.x)
				var expected := upper.lerp(lower, frac.y)
				if expected.a < 0.97:
					continue
				var actual := screen.get_pixelv(screen_px)
				error += (absf(actual.r - expected.r) + absf(actual.g - expected.g) + absf(actual.b - expected.b)) / 3
				samples += 1
		var mae := error / maxi(1, samples)
		check(samples >= 9 and mae <= 0.105, "%s %s E0 vs screen pixels n=%d MAE=%.3f" % [key, landmark, samples, mae])
		if landmark == "waist":
			check(box.end.y - at.y <= box.size.y * 0.06, "%s waist at card bottom (%.1fpx / %.1fpx)" % [key, box.end.y - at.y, box.size.y])
	var rect := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, screen.get_size()))
	check(rect.has_area() and screen.get_region(rect).save_png(dir.path_join("card-" + row.name + "-" + key + ".png")) == OK, "actual kill card frame " + key)
	var frame := "FRAME_BOUNDS %s %s head_top_gap=%.3f" % [key, rect, top_gap]
	print(frame)
	lines.append(frame)

func audit_kills(packaged: bool) -> void:
	var card := KillCard.new()
	var roster := KillArt.SquadRules.by_key()
	for key in roster:
		var row: Dictionary = KillArt.Manifest.ENTRIES.get(key, {})
		check(not row.is_empty(), "kill registry contains " + key)
		if row.is_empty():
			continue
		check(row.original_file == "立绘_%s_1.png" % roster[key].name and row.private_path == Art.PRIVATE + "Kill/" + key + ".png", "default E0 " + key)
		if packaged:
			imported(row.private_path)
		check(_matches_kill(key, card.portrait(key)), "kill import pixels %s %s" % [key, row.pixel_sha256])
	for key in KillArt.Manifest.ENTRIES:
		check(roster.has(key), "registered playable " + key)
	var wrong: Texture2D = load(Art.PRIVATE + "platinum.png") if packaged else Art.load_local_cut_in("platinum")
	card._portraits["platinum"] = wrong
	check(wrong != null and not _matches_kill("platinum", card.portrait("platinum")), "negative fixture rejects platinum E2 bound to kill")
	card.free()

func imported(path: String) -> void:
	var cfg := ConfigFile.new()
	var ext := ".remap" if path.ends_with(".tres") else ".import"
	if cfg.load(path + ext) != OK:
		check(false, "missing import mapping " + path)
		return
	var found := false
	for key in cfg.get_section_keys("remap"):
		if key == "path" or key.begins_with("path."):
			var target: String = cfg.get_value("remap", key)
			var hash := FileAccess.get_sha256(target)
			check(hash.length() == 64, "%s -> %s %s" % [path, target, hash])
			found = true
	if not found:
		check(false, "missing import target " + path)
	var tex := load(path) as Texture2D
	if tex != null and DisplayServer.get_name() != "headless":
		var pixels := tex.get_image()
		check(pixels != null and pixels.get_used_rect().has_area(), "texture pixels " + path)

func report() -> int:
	print("PACKAGE MEDIA: ", passed, " passed, ", failed, " failed")
	return int(failed != 0)

func _rank(r: int, s: String = "S") -> Dictionary:
	return Game.make_card({"r": r, "suit": s})

func _zone(g: Game, c: Dictionary, ranks: Array) -> void:
	c.upgrade.clear()
	for i in ranks.size():
		c.upgrade.append(_rank(ranks[i], Game.SUITS[i % 4]))
	g._refresh_upgrade_zone(c)
	g.emit_changed()

func _voice(key: String, kind: String) -> void:
	await wait_(0.09)
	var p := Sfx._voice_player
	var paths := Sfx.operator_voice_paths(key, kind, Art.PRIVATE)
	check(p.playing and p.stream != null and paths.has(p.stream.resource_path) and p.bus == Settings.VOICE_BUS, "Voice playing %s/%s" % [key, kind])
	await wait_(p.stream.get_length() + 0.16 if p.stream else 0.3)

func _tap(control: Control) -> void:
	if control == null:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = control.size * 0.5
	ev.global_position = control.get_global_rect().get_center()
	ev.pressed = true
	control.gui_input.emit(ev)
	var release := ev.duplicate() as InputEventMouseButton
	release.pressed = false
	control.gui_input.emit(release)

func _select(b, c: Dictionary) -> void:
	_tap(b.unit_nodes.get("c:" + c.key))

func _s(b, key: String, dir: String) -> void:
	var fx = b.performance
	var cut = fx.s_cut_in
	var player: AudioStreamPlayer = fx.activation_player
	var samples := PackedStringArray(["frame,monotonic_us,age,alpha,active"])
	var previous_age := -1.0
	var previous_alpha := 1.0
	var saw_hold := false
	var saw_art := false
	var heard_upgrade := false
	var ended := false
	var curve_ok := true
	var fade_steps := 0
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		var age: float = cut.age
		var alpha: float = cut.self_modulate.a
		var active: bool = cut.is_active() and cut.is_visible_in_tree() and cut.cue.get("skin") == key
		if not active and previous_age < 0.0:
			continue
		samples.append("%d,%d,%.9f,%.9f,%d" % [Engine.get_process_frames(), Time.get_ticks_usec(), age, alpha, int(active)])
		if not active:
			ended = not cut.is_active() and not cut.visible and is_zero_approx(alpha) and is_equal_approx(age, S_INTRO + S_HOLD + S_FADE)
			break
		heard_upgrade = heard_upgrade or (player.playing and player.bus == Settings.EFFECTS_BUS and player.stream != null and player.stream.resource_path == Sfx.PRIVATE_ACTIVATION)
		if age >= S_INTRO:
			var expected := 1.0 - smoothstep(S_INTRO + S_HOLD, S_INTRO + S_HOLD + S_FADE, age)
			curve_ok = curve_ok and age >= previous_age and is_equal_approx(alpha, expected)
			if age <= S_INTRO + S_HOLD:
				saw_hold = saw_hold or is_equal_approx(alpha, 1.0)
				saw_art = saw_art or (cut.art != null and cut.art.resource_path == Art.PRIVATE + key + ".png")
			elif age > previous_age and alpha > 0.0 and alpha < previous_alpha:
				fade_steps += 1
			previous_alpha = alpha
		previous_age = age
	check(saw_art, "S draw " + key)
	check(heard_upgrade, "S upgrade playing " + key)
	check(saw_hold and fade_steps >= 2 and curve_ok and ended, "S continuous fade %s: %d decreasing frames, end age %.6f" % [key, fade_steps, cut.age])
	if not dir.is_empty():
		var trace := FileAccess.open(dir.path_join("fade-" + key + ".csv"), FileAccess.WRITE)
		if trace == null:
			check(false, "write fade trace " + key)
		else:
			trace.store_string("\n".join(samples) + "\n")

func _attack(g: Game, c: Dictionary, hp: int) -> Dictionary:
	var e: Dictionary = g.spawn_enemy("slug", c.pos)
	e.hp = hp
	e.shield = 0
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": c}
	g.do_action("attack")
	g.choose_attack_target(e.uid)
	if g.pending != null and g.pending.get("type") == "attackMulti":
		g.confirm_multi_attack()
	return e

func _role(key: String, dir: String) -> void:
	main.show_screen("battle", {"level": 0, "official_run": false})
	await wait_(0.35)
	var b = main.current_screen
	var g: Game = b.game
	g.enemies.clear()
	g.roster = [key, "melan", "rope"]
	g.phase = "play"
	g.open_recruit(3)
	await wait_(0.55)
	g.choose_recruit(key)
	await _voice(key, "deploy")
	var c: Dictionary = g.char_by_key[key]
	_select(b, c)
	await _voice(key, "select")
	check(b.selected != null and b.selected.get("ref", {}) == c, "unit detail " + key)
	b._close_unit_details()
	Settings.set_value("voice", 0)
	_select(b, c)
	await wait_(0.08)
	check(not Sfx._voice_player.playing and Sfx._voice_queue.is_empty() and AudioServer.is_bus_mute(AudioServer.get_bus_index(Settings.VOICE_BUS)), "voice volume zero does not enqueue " + key)
	b._close_unit_details()
	Settings.set_value("voice", 50)
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Settings.VOICE_BUS)), linear_to_db(0.5)), "Voice volume follows settings")
	Settings.set_value("mute", true)
	_select(b, c)
	await wait_(0.08)
	check(not Sfx._voice_player.playing and AudioServer.is_bus_mute(0), "global mute suppresses voice " + key)
	b._close_unit_details()
	Settings.set_value("mute", false)
	Settings.set_value("voice", 100)
	var live := _attack(g, c, 30)
	check(live.hp < 30 and live.hp > 0, "real nonlethal attack " + key)
	await _voice(key, "damage")
	g.phase = "play"
	g.pending = null
	if key == "platinum":
		_zone(g, c, [1, 5])
		var ab: Dictionary = c.def.abilities[2]
		g.draw_deck = [_rank(4), _rank(2)]
		check(g.use_command(c, ab), "open white command")
		var payment: Dictionary = c.upgrade[1]
		check(not g.choose_platinum_payment(c.upgrade[0].id), "invalid command payment no commit")
		g.cancel()
		check(not g.choose_platinum_payment(payment.id) and Sfx._voice_queue.is_empty() and not Sfx._voice_player.playing, "cancelled command silent")
		check(g.use_command(c, ab) and g.choose_platinum_payment(payment.id), "white command commits")
		await wait_(0.13)
		check(b.performance.action_player.playing and b.performance.action_player.stream == Sfx.presentation_clip(key, "command"), "white command Foley")
		await _voice(key, "command")
		_zone(g, c, [1, 3, 6])
		check(not g.active(c, "a5"), "white rejects 1,3,6")
		_zone(g, c, [3, 3, 3])
		check(not g.active(c, "a5") and not g.shared_upgrade_enabled, "white rejects three matching cards")
		_zone(g, c, [3, 3, 3, 3])
		check(not g.active(c, "a5"), "white requires fifth consecutive rank")
		_zone(g, c, [3, 3, 3, 3, 4])
		check(g.active(c, "a5") and g.shared_upgrade_enabled, "white 3,3,3,3,4 shares")
	else:
		g.phase = "dispatch"
		g.pending = {"type": "action", "char": c}
		g.do_action("tactic")
		g.choose_tactic("a1")
		check(not g.choose_engine_cell(99, 99) and Sfx._voice_queue.is_empty() and not Sfx._voice_player.playing, "failed engine placement silent")
		check(g.choose_engine_cell(c.pos.y, c.pos.x), "engine tactic commits")
		await wait_(0.13)
		check(b.performance.action_player.playing and b.performance.action_player.stream == Sfx.presentation_clip(key, "tactic"), "engine tactic Foley")
		await _voice(key, "tactic")
		var engines := g._floating_engines()
		var drawn := false
		for engine in engines:
			var holder = b.unit_nodes.get("c:" + str(engine.key))
			if holder:
				for pic in holder.find_children("*", "TextureRect", true, false):
					if pic.texture != null and pic.texture.resource_path == Art.PRIVATE_ENGINE_ICON and pic.is_visible_in_tree():
						drawn = true
		check(drawn, "summoned engine displays official icon")
		await shot(dir, "summon")
		_zone(g, c, [6, 6, 6])
	await _s(b, key, dir)
	var target := _attack(g, c, 1)
	check(not g.enemies.has(target), "real kill " + key)
	await wait_(0.19)
	var cut = b.performance.cut_in
	check(cut.cue.get("key") == key and _matches_kill(key, cut.drawn_portrait), "kill draw " + key)
	if dir != "":
		await shot(dir, "package-kill-" + key)
	await wait_(2.5)
	check(cut.cue.get("key") == key, "kill still visible before 3s " + key)
	await wait_(0.6)
	check(cut.cue.is_empty(), "kill finished after 3s " + key)

func _start_s(key: String) -> void:
	main.show_screen("battle", {"level": 0, "official_run": false})
	var b = main.current_screen
	var g: Game = b.game
	g.begin_setup([key, "fang"])
	await wait_(0.60)
	var ranks := {
		"platinum": [3, 3, 3, 3, 4],
		"wayfarer": [6, 6, 6], # Total 18.
		"melan": [1, 2],
		"rope": [1, 2, 3, 4, 5, 6, 1, 2, 3], # Five black cards with _zone's rotating suits.
	}
	_zone(g, g.char_by_key[key], ranks[key])

func _s_screenshot(key: String, dir: String) -> void:
	# Replay the real activation for the still. GPU readback and PNG encoding
	# never run during the four measured activations, even on slow devices.
	await _start_s(key)
	var cut = main.current_screen.performance.s_cut_in
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		if cut.is_visible_in_tree() and cut.cue.get("skin") == key and cut.art != null and cut.art.resource_path == Art.PRIVATE + key + ".png" and cut.age >= S_INTRO and is_equal_approx(cut.self_modulate.a, 1.0):
			var image := main.get_viewport().get_texture().get_image()
			check(image != null and image.save_png(dir.path_join("package-S-" + key + ".png")) == OK, "screenshot package-S-" + key)
			return
	check(false, "missing visible S screenshot " + key)


func kill_gallery(dir: String) -> void:
	Settings.set_value("fast_mode", false)
	Settings.set_value("font_scale", 100)
	Settings.set_value("master", 100)
	Settings.set_value("effects", 100)
	Settings.set_value("mute", false)
	for key: String in KillArt.SquadRules.by_key():
		var fixture := {"level": 0, "official_run": false}
		if KillArt.SquadRules.by_key()[key].get("coopOnly", false):
			var session_game := Game.new()
			session_game.setup_coop(0, 41, "easy", 2, [])
			fixture.game = session_game
			fixture.your_slot = 1
		main.show_screen("battle", fixture)
		var b = main.current_screen
		var g: Game = b.game
		var c: Dictionary = g.team_char(key)
		g.begin_setup([c.key])
		if g.modal != null and g.modal.get("type") == "upgrade":
			g.auto_assign_upgrades()
		# A six supplies basic attack power even with Chen's double-hit core.
		_zone(g, c, [6])
		await wait_(0.6)
		var fx = b.performance
		var cut = fx.cut_in
		var enemy := _attack(g, c, 1)
		if g.enemies.has(enemy):
			check(false, "missing real kill " + key)
			continue
		var heard := false
		var saved := false
		var last_age := -1.0
		var deadline := Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < deadline:
			await RenderingServer.frame_post_draw
			if cut.cue.get("key") != c.key:
				if last_age >= 0.0:
					break
				continue
			if not cut.is_visible_in_tree():
				continue
			last_age = cut.age
			heard = heard or (fx.kill_player.playing and fx.kill_player.stream == Sfx.presentation_clip(key, "kill") and fx.kill_player.bus == Settings.EFFECTS_BUS)
			if last_age < 0.2 or saved:
				continue
			check(cut.caption() == c.def.name and cut.text_layout.rows.back().text == Game.credit_text(cut.cue.credit), "kill caption and nickname " + key)
			check(_matches_kill(key, cut.drawn_portrait), "event drew verified E0 " + key)
			var frame := "KILL_FRAME %s %s %s %s" % [g.presentation_run_id, key, cut.drawn_portrait.resource_path if cut.drawn_portrait != null else "<missing>", Game.credit_text(cut.cue.credit)]
			print(frame)
			lines.append(frame)
			var img := main.get_viewport().get_texture().get_image()
			_framing(cut, key, img, dir)
			saved = img.save_png(dir.path_join("kill-" + c.def.name + "-" + key + ".png")) == OK
			check(saved, "kill frame " + key)
		check(saved and heard and cut.cue.is_empty() and is_equal_approx(cut.duration, 3.0) and cut.age >= 3.0 and last_age >= 2.7, "3s visible kill and Effects short sound " + key)
		if key == "platinum":
			check(not g.active(c, "a5"), "same battle before first platinum S")
			_zone(g, c, [3, 3, 3, 3, 4])
			var s = fx.s_cut_in
			var captured := false
			deadline = Time.get_ticks_msec() + 10000
			while Time.get_ticks_msec() < deadline:
				await RenderingServer.frame_post_draw
				if s.is_visible_in_tree() and s.cue.get("skin") == key and s.art != null and s.age >= S_INTRO and is_equal_approx(s.self_modulate.a, 1.0):
					var expected: bool = s.art.resource_path == Art.PRIVATE + key + ".png" and _pixel_hash(s.art) == PLATINUM_S_PIXELS
					if OS.has_feature("editor"):
						expected = _pixel_hash(s.art) == _pixel_hash(Art.load_local_cut_in(key))
					check(expected and g.active(c, "a5"), "same battle drew platinum E2 on first activation")
					var frame := "S_FRAME %s %s %s" % [g.presentation_run_id, key, Art.local_cut_in_path(key) if OS.has_feature("editor") else s.art.resource_path]
					print(frame)
					lines.append(frame)
					var img := main.get_viewport().get_texture().get_image()
					captured = img.save_png(dir.path_join("first-S-白金-platinum.png")) == OK
					break
			check(captured, "same battle first platinum S frame")

func run(host: Control, dir: String, flow: bool, kills_only := false) -> int:
	main = host
	var editor := OS.has_feature("editor")
	audit_kills(not editor)
	if kills_only and editor:
		await kill_gallery(dir)
		return report()
	var protocol: int = preload("res://Scripts/CoopSession.gd").VERSION
	check(OS.has_feature(Art.PRIVATE_FEATURE) and not OS.has_feature("editor"), "private runtime")
	var version := str(ProjectSettings.get_setting("application/config/version"))
	check(not version.is_empty() and protocol == 10, "version %s and protocol 10" % version)
	for path in ["res://.local_portraits/s_platinum.png", "res://.local_audio/g_ui_charupgrade.mp3", "res://Tests/EngineTest.gd"]:
		check(not FileAccess.file_exists(path), "excluded " + path)
	audit()
	if flow:
		await shot(dir, "menu")
		Settings.set_value("fast_mode", false)
		Settings.set_value("font_scale", 100)
		Settings.set_value("music", 12)
		Settings.set_value("voice", 100)
		Settings.set_value("master", 100)
		Settings.set_value("mute", false)
		Settings.set_value("effects", 100)
		await _role("platinum", dir)
		await _role("wayfarer", dir)
		for key in ["rope", "melan"]:
			await _start_s(key)
			await _s(main.current_screen, key, dir)
		if not dir.is_empty():
			for key in ["platinum", "wayfarer", "rope", "melan"]:
				await _s_screenshot(key, dir)
	if kills_only or flow:
		await kill_gallery(dir)
	return report()
