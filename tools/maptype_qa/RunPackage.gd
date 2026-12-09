extends SceneTree
## The command line supplies only the external fixture. All game resources come from the pack.

func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	var args := OS.get_cmdline_user_args()
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var fixture = load(args[0]).new()
	var code: int
	if "kill-gallery" in args:
		code = await fixture.run(main, args[1], false, true)
	else:
		code = await fixture.run(main, args[1], "flow" in args)
	root.get_node("Sfx").clear_operator_voice_queue()
	for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	main.queue_free()
	# --fixed-fps can simulate several seconds in a single audio mix interval.
	var deadline := Time.get_ticks_msec() + 400
	while Time.get_ticks_msec() < deadline:
		await process_frame
	quit(code)
