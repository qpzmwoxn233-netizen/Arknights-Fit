extends SceneTree
## Capture an actual game scene after a rendered frame, with an isolated profile.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Usage: -- SCREENSHOT.png menu|four")
		quit(2)
		return
	var dest := args[0]
	var mode := args[1]
	var settings := root.get_node("Settings")
	var temporary := OS.get_temp_dir().path_join("ui-art-%d" % OS.get_process_id())
	settings.config_path = temporary + ".cfg"
	settings.reload()
	root.get_node("Profiles").store = preload("res://Scripts/ProfileStore.gd").new(temporary + ".json")
	var main := load("res://Scenes/Main.tscn").instantiate() as Control
	root.add_child(main)
	if mode == "four":
		main.show_screen("coop", {"official_run": false})
		var room: Control = main.current_screen
		var port := 32500 + OS.get_process_id() % 20000
		if room.lan.host("127.0.0.1", port, "切尔诺伯格", "房主", 4, 3) != "":
			quit(2)
			return
	else:
		main.show_screen(mode, {"official_run": false})
	await create_timer(1.25, true, false, true).timeout
	RenderingServer.force_draw(false)
	var frame := root.get_texture().get_image()
	var err := frame.save_png(dest)
	if mode == "four":
		main.current_screen.lan.close()
	main.queue_free()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await process_frame
	await process_frame
	quit(0 if err == OK else 1)
