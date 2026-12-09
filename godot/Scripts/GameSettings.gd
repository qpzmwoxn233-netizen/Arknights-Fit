extends Node
## 用户偏好；与 Game 和单局状态完全分离。

signal changed(key: String)

const EFFECTS_BUS := &"Effects"
const VOICE_BUS := &"Voice"
const MUSIC_BUS := &"Music"
const FONT_MIN := 100
const FONT_MAX := 150
const DEFAULTS := {
	"master": 100, "effects": 100, "voice": 100, "music": 32, "mute": false,
	"fullscreen": false, "vsync": true,
	"fast_mode": false, "shake": true, "shake_strength": 45,
	"font_scale": 100,
	"touch_layout": "large",
	"danmaku_enabled": true, "danmaku_opacity": 90, "danmaku_speed": 100, "danmaku_font": 100,
}

var config_path := "user://settings.cfg"
var _values: Dictionary = DEFAULTS.duplicate()

func _ready() -> void:
	_ensure_bus(EFFECTS_BUS)
	_ensure_bus(VOICE_BUS)
	_ensure_bus(MUSIC_BUS)
	reload()

func value(key: String) -> Variant:
	return _values[key]

func _validated(key: String, v: Variant) -> Variant:
	var fallback: Variant = DEFAULTS[key]
	if key == "touch_layout":
		return v if v in ["large", "compact"] else fallback
	if fallback is bool:
		return v if v is bool else fallback
	if v is int or v is float:
		if key == "font_scale":
			return clampi(roundi(v), FONT_MIN, FONT_MAX)
		match key:
			"danmaku_opacity": return clampi(roundi(v), 20, 100)
			"danmaku_speed": return clampi(roundi(v), 50, 200)
			"danmaku_font": return clampi(roundi(v), 75, 150)
		return clampi(roundi(v), 0, 100)
	return fallback

func reload() -> void:
	var file := ConfigFile.new()
	var err := file.load(config_path)
	var values := DEFAULTS.duplicate()
	if err == OK:
		for key: String in values:
			values[key] = _validated(key, file.get_value("settings", key, DEFAULTS[key]))
	elif err != ERR_FILE_NOT_FOUND:
		push_warning("设置读取失败，将使用默认设置：%s" % error_string(err))
	_replace(values, false)

func set_value(key: String, v: Variant) -> void:
	if not DEFAULTS.has(key):
		return
	var next: Variant = _validated(key, v)
	if next == _values[key]:
		return
	_values[key] = next
	_apply(key)
	_save()
	changed.emit(key)

func reset() -> void:
	_replace(DEFAULTS.duplicate(), true)

func _replace(values: Dictionary, persist: bool) -> void:
	var old := _values
	_values = values
	for key: String in values:
		_apply(key)
	if persist:
		_save()
	for key: String in values:
		if old[key] != values[key]:
			changed.emit(key)

func _save() -> void:
	var file := ConfigFile.new()
	for key: String in _values:
		file.set_value("settings", key, _values[key])
	var err := file.save(config_path)
	if err != OK:
		push_warning("设置保存失败：%s" % error_string(err))

func _ensure_bus(name_: StringName) -> void:
	if AudioServer.get_bus_index(name_) == -1:
		var index := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, name_)
		AudioServer.set_bus_send(index, &"Master")

func _volume(name_: StringName, percent: int, mute := false) -> void:
	var i := AudioServer.get_bus_index(name_)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, percent / 100.0)))
	AudioServer.set_bus_mute(i, mute or percent == 0)

func _apply(key: String) -> void:
	match key:
		"master", "mute": _volume(&"Master", _values["master"], _values["mute"])
		"effects": _volume(EFFECTS_BUS, _values["effects"])
		"voice": _volume(VOICE_BUS, _values["voice"])
		"music": _volume(MUSIC_BUS, _values["music"])
		"font_scale": App.refresh_ui_fonts()
		"fullscreen":
			if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
				var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if _values[key] else DisplayServer.WINDOW_MODE_WINDOWED
				if DisplayServer.window_get_mode() != mode:
					DisplayServer.window_set_mode(mode)
		"vsync":
			if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _values[key] else DisplayServer.VSYNC_DISABLED)
