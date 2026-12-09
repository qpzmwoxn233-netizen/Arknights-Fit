extends SceneTree

const Lesson := preload("res://Scripts/DobermannScenario.gd")

func _initialize() -> void:
	call_deferred("_audit")

func _audit() -> void:
	var paths := [Lesson.BACKGROUND, Lesson.PORTRAIT]
	for tier in range(1, 9):
		paths.append("res://Assets/Trophies/level%d.png" % tier)
	var checks := 0
	for path: String in paths:
		var cfg := ConfigFile.new()
		if cfg.load(path + ".import") != OK:
			printerr("Missing package import ", path)
			quit(1)
			return
		var target: String = cfg.get_value("remap", "path", "")
		var texture := load(path) as Texture2D
		if texture == null or not FileAccess.file_exists(target):
			printerr("Missing texture ", path)
			quit(1)
			return
		var pixels := texture.get_image()
		if pixels == null or not pixels.get_used_rect().has_area():
			printerr("Empty texture ", path)
			quit(1)
			return
		print(path, " ", pixels.get_size(), " ", target, " ", FileAccess.get_sha256(target))
		checks += 1
	print("DOBERMANN RESOURCES: ", checks, " decoded")
	quit()
