extends Node
## Global looping background music (autoload: BackgroundMusic).
## One player survives scene changes, so the supplied back-music continues
## smoothly from the menu through draft, battle and result screens.

const MUSIC_FILE := "res://back-music/kaazoom-the-piper-full-version-medieval-rpg-g-638392.mp3"
## Base playback level before the user's Music bus volume is applied.
const MUSIC_BASE_VOLUME_DB := -16.0

var player: AudioStreamPlayer
var stream: AudioStreamMP3

func _ready() -> void:
	stream = load(MUSIC_FILE) as AudioStreamMP3
	if stream != null:
		stream.loop = true
	player = AudioStreamPlayer.new()
	player.name = "BackgroundMusicPlayer"
	player.bus = "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"
	player.volume_db = MUSIC_BASE_VOLUME_DB
	player.stream = stream
	add_child(player)
	if player.stream != null:
		player.play()

func ensure_playing() -> void:
	if player != null and player.stream != null and not player.playing:
		player.play()

func stop() -> void:
	if player != null:
		player.stop()
