extends Node
## Copied only into private snapshots. A one-use marker in this app's external
## files directory starts the fixed media check on the next normal launch.

func _ready() -> void:
	if OS.has_feature("android") and OS.has_feature("private_portrait_test"):
		_check_request.call_deferred()

func _check_request() -> void:
	var base := OS.get_environment("EXTERNAL_STORAGE")
	if base.is_empty():
		base = "/sdcard"
	var folder := base.path_join("Android/data/org.rhodesfit.frontiers.maptypeprivate/files/maptype-proof")
	var cognition := folder.path_join("cognition.request")
	if FileAccess.file_exists(cognition):
		var batch := FileAccess.get_file_as_string(cognition).strip_edges()
		if DirAccess.remove_absolute(cognition) != OK or batch.length() != 32 or not batch.is_valid_hex_number(false):
			push_error("Invalid cognition package check request")
			return
		await get_tree().process_frame
		var main := get_tree().current_scene as Control
		var fixture := preload("res://PrivateQA/CognitionPackage.gd").new()
		var code := await fixture.run(main, folder.path_join(batch))
		get_tree().quit(code)
		return
	var campaign := folder.path_join("longspring.request")
	if FileAccess.file_exists(campaign) and DirAccess.remove_absolute(campaign) == OK:
		var fixture = load("res://PrivateQA/LongspringCampaign.gd").new()
		fixture.evidence = folder.path_join("longspring")
		DirAccess.make_dir_recursive_absolute(fixture.evidence)
		add_child(fixture)
		return
	var kills_only := FileAccess.file_exists(folder.path_join("kill.request"))
	var request := folder.path_join("kill.request" if kills_only else "media.request")
	if not FileAccess.file_exists(request):
		return
	var batch := FileAccess.get_file_as_string(request).strip_edges()
	if DirAccess.remove_absolute(request) != OK:
		push_error("Cannot consume private media check request")
		return
	if not batch.is_empty():
		if batch.length() != 32 or not batch.is_valid_hex_number(false):
			push_error("Invalid private media check batch")
			return
		folder = folder.path_join(batch)
		if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
			push_error("Private media check needs a fresh evidence directory")
			return
	await get_tree().process_frame
	var main := get_tree().current_scene as Control
	if main == null:
		push_error("Missing running main scene for private media check")
		return
	Settings.config_path = "user://media-check-settings.cfg"
	Settings.reload()
	Profiles.store = Profiles.Store.new("user://media-check-profiles.json")
	var record := AudioEffectRecord.new()
	record.format = AudioStreamWAV.FORMAT_16_BITS
	var index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, record, index)
	record.set_recording_active(true)
	var fixture = preload("res://PrivateQA/PackageMedia.gd").new()
	var result: int = await fixture.run(main, folder, not kills_only, kills_only)
	record.set_recording_active(false)
	var mix := record.get_recording()
	var saved := mix != null and mix.get_length() > 1.0 and mix.save_to_wav(folder.path_join("master.wav")) == OK
	AudioServer.remove_bus_effect(0, index)
	var receipt := FileAccess.open(folder.path_join("result.json"), FileAccess.WRITE)
	if receipt != null:
		receipt.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"),
			"protocol": preload("res://Scripts/CoopSession.gd").VERSION, "platform": OS.get_name(),
			"audio_driver": AudioServer.get_driver_name(), "master_saved": saved,
			"passed": fixture.passed, "failed": fixture.failed, "checks": fixture.lines}, "\t"))
		receipt.close()
	get_tree().quit(1 if not saved else result)
