extends SceneTree
## Native release gate: an editor preview or a text fallback is not a release asset.
const Assets := preload("res://Scripts/SPortraitAssets.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var errors := Assets.release_blockers()
	errors.append_array(preload("res://Scripts/KillPortraitAssets.gd").release_blockers())
	errors.append_array(root.get_node("Sfx").release_blockers())
	for reason in errors:
		printerr("RELEASE BLOCKED: ", reason)
	if errors.is_empty():
		print("S 级立绘、精英零头像、浮游引擎图标及音频发行资产检查通过")
	quit(0 if errors.is_empty() else 1)
