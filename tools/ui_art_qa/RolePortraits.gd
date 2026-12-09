extends SceneTree
## Render recruitment, kill and S controls at the current viewport size.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output := OS.get_cmdline_user_args()[0]
	var settings := root.get_node("Settings")
	settings.config_path = OS.get_temp_dir().path_join("role-portraits-%d.cfg" % OS.get_process_id())
	settings.reload()
	root.content_scale_size = root.size
	var stage := Control.new()
	root.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cut = load("res://Scripts/SAbilityCutIn.gd").new()
	var kill = load("res://Scripts/KillCutIn.gd").new()
	stage.add_child(cut)
	stage.add_child(kill)
	var label := "%dx%d" % [root.size.x, root.size.y]
	var receipt: Array = []
	var failed := false
	for role in GameData.DATA.CHARACTERS:
		if role.key not in ["istina", "fengxu", "yunji"]:
			continue
		var credit := {"seat": 2, "nickname": "罗德岛博士", "takeover": false}
		var cue := {"skin": role.key, "unit": role.name, "name": role.abilities[4].name, "credit": credit}
		cut.set_band(Rect2(Vector2.ZERO, stage.size))
		cut.begin(cue, false, false)
		cut.advance(0.4)
		await RenderingServer.frame_post_draw
		var probe = preload("res://Tests/SAbilityLayoutProbe.gd").inspect(cut, cue.name, role.name,
			Game.credit_text(credit), int(settings.value("font_scale")))
		failed = failed or cut.art == null or not probe.errors.is_empty()
		var filename := output.path_join("%s-%s" % [label, role.key])
		var written := root.get_texture().get_image().save_png(filename + "-s.png")
		failed = failed or written != OK
		cut.clear()
		var avatar = load("res://Scripts/RecruitPortrait.gd").new(role.avatar, role.key, Color.WHITE)
		stage.add_child(avatar)
		avatar.position = Vector2(24, 90)
		kill.cue = {"skin": role.key, "name": role.name, "count": 1, "enemy": "龙门巡逻兵",
			"boss": false, "cause": "attack", "facing": 1, "credit": credit}
		kill.duration = 3.0
		kill.age = 0.4
		kill.queue_redraw()
		await RenderingServer.frame_post_draw
		written = root.get_texture().get_image().save_png(filename + "-kill-avatar.png")
		failed = failed or written != OK or kill.drawn_portrait == null or avatar.texture == null
		receipt.append({"role": role.name, "S": probe, "portrait": kill.drawn_portrait != null,
			"avatar": avatar.texture != null, "kill_rect": str(kill.card_rect(kill.cue))})
		kill.cue = {}
		kill.queue_redraw()
		avatar.queue_free()
		await process_frame
	var file := FileAccess.open(output.path_join(label + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t"))
	print("ROLE_PORTRAITS ", label, " ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
