extends Node
## 单播放器跨界面常驻；设置、选关和暂停不会打断正在播放的曲目。

const MENU_TRACK := "res://Assets/Audio/Bgm/menu.ogg"
const LEVEL_TRACKS := {
	0: "res://Assets/Audio/Bgm/training.ogg",
	1: "res://Assets/Audio/Bgm/chernobog.ogg",
	2: "res://Assets/Audio/Bgm/longmen.ogg",
	3: "res://Assets/Audio/Bgm/bat_seize.ogg",
}

var player: AudioStreamPlayer
var current_path := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.bus = Settings.MUSIC_BUS
	add_child(player)

func play_for_level(level_id: int) -> void:
	var path: String = LEVEL_TRACKS.get(level_id, MENU_TRACK)
	if path == current_path and player.playing:
		return
	var source := load(path) as AudioStreamOggVorbis
	if source == null:
		push_warning("无法载入背景音乐：" + path)
		return
	var looping := source.duplicate() as AudioStreamOggVorbis
	looping.loop = true
	if level_id == 3:
		looping.loop_offset = 8326.0 / 44100.0
	player.stream = looping
	current_path = path
	player.play()
