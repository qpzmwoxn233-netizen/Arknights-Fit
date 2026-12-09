extends SceneTree
## Repro: --headless --path godot --script res://Tests/PresentationBench.gd

func _initialize() -> void:
	call_deferred("_run")

func _quantiles(samples: Array[int]) -> Array:
	samples.sort()
	return [samples[samples.size() / 2], samples[mini(samples.size() - 1, floori(samples.size() * 0.95))]]

func _run() -> void:
	var main := (load("res://Scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.show_screen("battle", {"level": 2, "demo": true, "map_seed": 41})
	var b: Control = main.current_screen
	b.game.hand.assign([{"rank": 1, "suit": "S"}, {"rank": 2, "suit": "H"}, {"rank": 3, "suit": "D"}, {"rank": 4, "suit": "C"}])
	b.performance.set_process(false)
	var room_us: Array[int] = []
	var recreated := 0
	for i in 35:
		await process_frame
		var previous: Dictionary = b._fx_rooms.duplicate()
		var t := Time.get_ticks_usec()
		b._refresh_board()
		if i >= 5:
			room_us.append(Time.get_ticks_usec() - t)
			for cell in previous:
				if previous[cell] != b._fx_rooms[cell]:
					recreated += 1
	var cut = b.performance.s_cut_in
	var people := ["melan", "rope", "fang", "snakek", "kaleido", "makiri"]
	var first: Array[int] = []
	var repeat: Array[int] = []
	for pass_id in 4:
		for key in people:
			await process_frame
			var t := Time.get_ticks_usec()
			cut.begin({"skin": key, "name": "测试", "unit": "干员"}, false, false)
			var us := Time.get_ticks_usec() - t
			if cut.art == null:
				printerr("No local art: ", key)
			if pass_id == 0:
				first.append(us)
			else:
				repeat.append(us)
			cut.advance(cut.TOTAL)
	print("BENCH seed=41 rooms:", _quantiles(room_us), " us; room controls replaced:", recreated, "; S cold:", _quantiles(first), " us; S repeat:", _quantiles(repeat), " us")
	main.queue_free()
	await process_frame
	await process_frame
	quit()
