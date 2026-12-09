extends SceneTree
## Offline rendering control for a frozen EXE. No multiplayer or device access.
const Probe := preload("../../godot/Tests/SAbilityLayoutProbe.gd")
const NICK := "一二三四五六七八九十一二三四五六七八九十"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var settings := root.get_node("Settings")
	settings.config_path = "user://marker-check-%d.cfg" % OS.get_process_id()
	settings.set_value("font_scale", 150)
	var view := SubViewport.new()
	view.size = Vector2i(960, 540)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var args := OS.get_cmdline_user_args()
	var script_path := "res://Scripts/SAbilityCutIn.gd"
	for arg in args:
		if arg.begins_with("--reference-cut="):
			script_path = arg.trim_prefix("--reference-cut=")
	var cut: Control = load(script_path).new()
	view.add_child(cut)
	cut.set_band(view.get_visible_rect())
	cut.begin({"skin":"wayfarer", "name":"蚀梦", "unit":"旅骨",
		"credit":{"seat":2, "nickname":NICK, "ai":true, "takeover":true}}, true, false)
	cut.advance(0.4)
	var credit := "2号席 · " + NICK + "（AI接管）"
	await RenderingServer.frame_post_draw
	var result := Probe.inspect(cut, "蚀梦", "旅骨", credit, 150)
	print(JSON.stringify(result))
	var expected := ["完整（AI接管）须在同一行"] if "--expect-split" in args else []
	var ok: bool = result.errors == expected
	for arg in args:
		if arg.begins_with("--shot="):
			ok = view.get_texture().get_image().save_png(arg.trim_prefix("--shot=")) == OK and ok
	view.queue_free()
	await process_frame
	quit(0 if ok else 1)
