extends Node
## 操作和命中效果走 Effects，总线 Voice 只接收清单内的角色原声。

const DIR := "res://Assets/Audio/"
const CHAR_DIR := "res://Assets/Audio/char/"
const LOCAL_ACTIVATION := "res://.local_audio/g_ui_charupgrade.mp3"
const BattleStyle := preload("res://Scripts/BattleFxStyle.gd")
const Art := preload("res://Scripts/SPortraitAssets.gd")
const RELEASE_ACTIVATION := "res://Assets/Presentation/g_ui_charupgrade.mp3"
const PRIVATE_ACTIVATION := Art.PRIVATE + "g_ui_charupgrade.mp3"
const RELEASE_AUDIO_APPROVALS: Dictionary = {}
const VOICE_MANIFEST := preload("res://Assets/Audio/OperatorVoices.json")
const TRANSACTIONAL_VOICE := ["deploy", "tactic", "command"]
const VOICE_QUEUE_LIMIT := 6

## 类别 -> [文件名, 基准音量(dB), 音高抖动]
const LIB := {
	"attack": ["attack", -4.0, 0.06],
	"hit": ["hit", -6.0, 0.10],
	"draw": ["draw", -8.0, 0.04],
	"click": ["click", -12.0, 0.0],
	"turn": ["turn", -8.0, 0.0],
	"win": ["win", -6.0, 0.0],
	"lose": ["lose", -6.0, 0.0],
	"shield": ["shield", -8.0, 0.08],
	"guard_break": ["guard_break", -5.0, 0.03],
	"skill": ["skill", -8.0, 0.0],
}

const CHAR_VOL := -3.0
const VOICES := 8

var enabled := true
var _streams: Dictionary = {}
var _last_clip := {}
var _presentation_clips: Dictionary = {}
## 逐个角色加载清单内的条目，未登记的情境保持静音。
var _char_multi: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _click_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _voice_queue: Array[Dictionary] = []
var _protected_voice := false
var _last_voice_key := ""
var _last_voice_kind := ""
var _audio_rng := RandomNumberGenerator.new()

static func operator_voice_paths(key: String, kind: String, dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for entry: Dictionary in VOICE_MANIFEST.data.get(key, {}).get("clips", {}).get(kind, []):
		paths.append(dir + String(entry.file))
	return paths

static func release_blockers() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in VOICE_MANIFEST.data:
		for kind: String in VOICE_MANIFEST.data[key].clips:
			for path in operator_voice_paths(key, kind, CHAR_DIR):
				if String(RELEASE_AUDIO_APPROVALS.get(path, "")).strip_edges().is_empty() or not ResourceLoader.exists(path, "AudioStream"):
					errors.append("%s/%s · 缺少获准分发、可导入的普通话原声 · %s" % [key, kind, path])
	if String(RELEASE_AUDIO_APPROVALS.get("s_activation", "")).strip_edges().is_empty() or not ResourceLoader.exists(RELEASE_ACTIVATION, "AudioStream"):
		errors.append("s_activation · 缺少获准分发、可导入的升级短音 · " + RELEASE_ACTIVATION)
	return errors

func _ready() -> void:
	_audio_rng.randomize()
	Settings.changed.connect(_on_voice_settings_changed)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in LIB.keys():
		var f: String = LIB[key][0]
		var p := DIR + f + ".mp3"
		if ResourceLoader.exists(p):
			_streams[key] = load(p)
	for key in VOICE_MANIFEST.data:
		_load_operator_voices(key)
	for i in VOICES:
		var ap := AudioStreamPlayer.new()
		ap.bus = Settings.EFFECTS_BUS
		add_child(ap)
		_players.append(ap)
	_click_player = AudioStreamPlayer.new()
	_click_player.bus = Settings.EFFECTS_BUS
	_click_player.max_polyphony = 4
	add_child(_click_player)
	if _streams.has("click"):
		_click_player.stream = _streams["click"]
		_click_player.volume_db = float(LIB["click"][1])
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = Settings.VOICE_BUS
	add_child(_voice_player)
	_voice_player.finished.connect(_advance_voice)

## 每次按下鼠标真实按钮发一次提示音（包括右击、空白处和暂停界面）；滚轮不算点击。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not event.canceled:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			play("click")

func _local_assets_enabled() -> bool:
	return OS.has_feature("editor") or OS.has_feature(Art.PRIVATE_FEATURE)

func _load_operator_voices(key: String) -> void:
	var groups := {}
	for kind: String in VOICE_MANIFEST.data[key].clips:
		var clips := []
		for entry: Dictionary in VOICE_MANIFEST.data[key].clips[kind]:
			var path := Art.PRIVATE + String(entry.file) if _local_assets_enabled() else CHAR_DIR + String(entry.file)
			if not _local_assets_enabled() and not RELEASE_AUDIO_APPROVALS.has(path):
				continue
			if ResourceLoader.exists(path, "AudioStream"):
				var clip := ResourceLoader.load(path, "AudioStream") as AudioStream
				if clip != null:
					clips.append(clip)
		if not clips.is_empty():
			groups[kind] = clips
	if not groups.is_empty():
		_char_multi[key] = groups

func play(key: String) -> void:
	if not enabled or not _streams.has(key):
		return
	if key == "click":
		if is_instance_valid(_click_player) and _click_player.stream != null:
			_click_player.play()
		return
	if _players.is_empty():
		return
	var conf: Array = LIB[key]
	var ap := _next_player()
	ap.stream = _streams[key]
	ap.volume_db = float(conf[1])
	var jitter: float = float(conf[2])
	ap.pitch_scale = 1.0 if jitter <= 0.0 else _audio_rng.randf_range(1.0 - jitter, 1.0 + jitter)
	ap.play()

func play_char_kind(key: String, kind: String) -> void:
	if enabled:
		_play_group(key, kind)

func voice_clip_count(key: String, kind: String) -> int:
	return _char_multi.get(key, {}).get(kind, []).size()

## 一个语音通道，快速点击或接连攻击时不叠出多个人声。
func _play_group(key: String, kind: String) -> bool:
	var clips: Array = _char_multi.get(key, {}).get(kind, [])
	if clips.is_empty() or not is_instance_valid(_voice_player):
		return false
	if _voice_bus_muted():
		return true
	var protected := kind in TRANSACTIONAL_VOICE
	var queued := _voice_player.playing and (protected or _protected_voice)
	if queued and (kind == "select" or _voice_queue.size() >= VOICE_QUEUE_LIMIT):
		return true
	var slot := key + "/" + kind
	var index := _audio_rng.randi_range(0, clips.size() - 1)
	if clips.size() > 1 and index == int(_last_clip.get(slot, -1)):
		index = (index + 1) % clips.size()
	_last_clip[slot] = index
	var clip: AudioStream = clips[index]
	if queued:
		_voice_queue.append({"key": key, "kind": kind, "clip": clip, "protected": protected})
	else:
		_start_voice(key, kind, clip, protected)
	return true

func _start_voice(key: String, kind: String, clip: AudioStream, protected: bool) -> void:
	_last_voice_key = key
	_last_voice_kind = kind
	_protected_voice = protected
	_play_stream(clip)

func _on_voice_settings_changed(key: String) -> void:
	if key in ["voice", "master", "mute"] and _voice_bus_muted():
		clear_operator_voice_queue()

func _voice_bus_muted() -> bool:
	var index := AudioServer.get_bus_index(Settings.VOICE_BUS)
	return AudioServer.is_bus_mute(0) or (index >= 0 and AudioServer.is_bus_mute(index))

func _advance_voice() -> void:
	_protected_voice = false
	if not enabled or _voice_bus_muted() or _voice_queue.is_empty():
		_voice_queue.clear()
		return
	var next: Dictionary = _voice_queue.pop_front()
	_start_voice(next.key, next.kind, next.clip, next.protected)

func clear_operator_voice_queue() -> void:
	_voice_queue.clear()
	if is_instance_valid(_voice_player):
		_voice_player.stop()
	_protected_voice = false

func _play_stream(stream: AudioStream) -> void:
	_voice_player.stream = stream
	_voice_player.volume_db = CHAR_VOL
	_voice_player.pitch_scale = 1.0
	_voice_player.play()

func _next_player() -> AudioStreamPlayer:
	var ap := _players[_next]
	_next = (_next + 1) % _players.size()
	return ap

func has_sound(key: String) -> bool:
	return _streams.has(key)

func has_char(key: String) -> bool:
	return _char_multi.has(key)


func presentation_clip(key: String, slot: String) -> AudioStream:
	if slot == "s_activation":
		var path := PRIVATE_ACTIVATION if _local_assets_enabled() else RELEASE_ACTIVATION
		if (path == PRIVATE_ACTIVATION or RELEASE_AUDIO_APPROVALS.has("s_activation")) and ResourceLoader.exists(path, "AudioStream"):
			if not _presentation_clips.has(path):
				_presentation_clips[path] = ResourceLoader.load(path, "AudioStream")
			return _presentation_clips[path]
		if OS.has_feature("editor") and FileAccess.file_exists(LOCAL_ACTIVATION):
			if not _presentation_clips.has(LOCAL_ACTIVATION):
				_presentation_clips[LOCAL_ACTIVATION] = AudioStreamMP3.load_from_file(LOCAL_ACTIVATION)
			return _presentation_clips[LOCAL_ACTIVATION]
		return null
	var path := BattleStyle.audio_path(key, slot)
	if path == "":
		return null
	if not _presentation_clips.has(path):
		_presentation_clips[path] = load(path) if ResourceLoader.exists(path) else null
	return _presentation_clips[path]

func make_presentation_player(owner: Node) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = Settings.EFFECTS_BUS
	owner.add_child(player)
	return player

func play_presentation(player: AudioStreamPlayer, key: String, slot: String, level_db: float) -> bool:
	if not enabled:
		return false
	var stream := presentation_clip(key, slot)
	if stream == null:
		return false
	player.stream = stream
	player.volume_db = level_db
	player.pitch_scale = 1.0
	player.play()
	return true
