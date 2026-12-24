class_name SfxDirector
extends Node
## Pooled one-shot sound playback for the battle presentation.
## The 16 supplied clips live in res://effects-audio/ with neutral names,
## so they are curated here by character: shots/impacts, whooshes, energy
## hums and bright healing/revive sparkles.

const AUDIO_DIR := "res://effects-audio/"
const VOICE_COUNT := 24
const MUSIC_FILE := "res://back-music/kaazoom-the-piper-full-version-medieval-rpg-g-638392.mp3"
const MUSIC_VOLUME_DB := -23.0

## file: original supplied clip, volume_db: tuned mix, pitch: playback rate,
## delay: wait before playing (match impact), burst/gap: repeated gun bursts.
const EFFECT_SOUNDS := {
	"single_shot": {"file": "e (1).mp3", "volume_db": -3.0, "pitch": 1.0},
	"triple_burst": {"file": "e (1).mp3", "volume_db": -4.0, "pitch": 1.22, "burst": 3, "burst_gap": 0.13},
	"shotgun": {"file": "e (1).mp3", "volume_db": -1.0, "pitch": 0.66, "burst": 2, "burst_gap": 0.035},
	"enemy_fire": {"file": "e (1).mp3", "volume_db": -4.0, "pitch": 0.82, "burst": 3, "burst_gap": 0.14},
	"laser_beam": {"file": "e (3).mp3", "volume_db": -1.0, "pitch": 1.0, "delay": 0.03},
	"plasma_bolt": {"file": "e (3).mp3", "volume_db": -2.0, "pitch": 1.33, "delay": 0.06},
	"rocket": {"file": "e (2).mp3", "volume_db": 0.0, "pitch": 0.86, "delay": 0.46},
	"lightning": {"file": "e (10).mp3", "volume_db": -2.0, "pitch": 1.32},
	"frost_shard": {"file": "e (5).mp3", "volume_db": 0.0, "pitch": 1.16, "delay": 0.05},
	"deflect": {"file": "e (15).mp3", "volume_db": -6.0, "pitch": 1.08, "delay": 0.12},
	"shockwave": {"file": "e (4).mp3", "volume_db": 5.0, "pitch": 1.12, "delay": 0.28},
	"explosion": {"file": "e (2).mp3", "volume_db": 0.0, "pitch": 0.74},
	"slash": {"file": "e (14).mp3", "volume_db": 3.0, "pitch": 1.25, "delay": 0.06},
	"defense_pulse": {"file": "e (15).mp3", "volume_db": -7.0, "pitch": 0.88, "delay": 0.04},
	"hit_taken": {"file": "e (6).mp3", "volume_db": -4.0, "pitch": 1.18},
	"heal": {"file": "e (5).mp3", "volume_db": 0.0, "pitch": 0.9},
	"medkit": {"file": "e (8).mp3", "volume_db": 1.0, "pitch": 1.0},
	"health_orb": {"file": "e (8).mp3", "volume_db": -1.0, "pitch": 1.2, "delay": 0.52},
	"revive": {"file": "e (9).mp3", "volume_db": 2.0, "pitch": 0.84, "delay": 0.05},
	"speed_boost": {"file": "e (16).mp3", "volume_db": 0.0, "pitch": 1.3},
	"power_up": {"file": "e (8).mp3", "volume_db": 0.0, "pitch": 0.82},
	"xp_pickup": {"file": "e (9).mp3", "volume_db": -2.0, "pitch": 1.38, "delay": 0.4},
	"shield_energy": {"file": "e (12).mp3", "volume_db": -4.0, "pitch": 1.22, "delay": 0.08},
	"shield_hex": {"file": "e (11).mp3", "volume_db": 3.0, "pitch": 1.0, "delay": 0.04},
	"shield_ice": {"file": "e (9).mp3", "volume_db": 0.0, "pitch": 1.25, "delay": 0.05},
	"shield_break": {"file": "e (7).mp3", "volume_db": 0.0, "pitch": 1.12},
	"guardian_circle": {"file": "e (13).mp3", "volume_db": -2.0, "pitch": 1.1, "delay": 0.04},
	"enemy_death": {"file": "e (13).mp3", "volume_db": -3.0, "pitch": 0.86, "delay": 0.03},
	"player_death": {"file": "e (12).mp3", "volume_db": -5.0, "pitch": 0.78, "delay": 0.03},
	"poison": {"file": "e (11).mp3", "volume_db": 1.0, "pitch": 0.8, "delay": 0.12},
}

var muted := false
var volume_offset_db := 0.0
var played_history: Array[String] = []
var played_files: Array[String] = []
var last_played := ""
var _players: Array[AudioStreamPlayer] = []
var _music_player: AudioStreamPlayer
var _stream_cache: Dictionary = {}
var _next_voice := 0

func _ready() -> void:
	_ensure_pool()

func _ensure_pool() -> void:
	if not _players.is_empty():
		return
	for i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		player.name = "SfxVoice%02d" % i
		player.bus = "Master"
		add_child(player)
		_players.append(player)

func has_sound(effect_id: String) -> bool:
	return EFFECT_SOUNDS.has(effect_id)

## Schedules one mapped cue (optionally delayed by the VFX impact offset).
func play_effect(effect_id: String, extra_delay: float = 0.0, pitch_mul: float = 1.0) -> void:
	if muted or not EFFECT_SOUNDS.has(effect_id):
		return
	_ensure_pool()
	var cue: Dictionary = EFFECT_SOUNDS[effect_id]
	var base_delay := extra_delay + float(cue.get("delay", 0.0))
	var burst := int(cue.get("burst", 1))
	var gap := float(cue.get("burst_gap", 0.0))
	for i in burst:
		_schedule_cue(effect_id, cue, base_delay + gap * float(i), pitch_mul)

func _schedule_cue(effect_id: String, cue: Dictionary, wait: float, pitch_mul: float) -> void:
	if wait <= 0.0:
		_play_cue(effect_id, cue, pitch_mul)
	elif is_inside_tree():
		get_tree().create_timer(wait).timeout.connect(_play_cue.bind(effect_id, cue, pitch_mul))

func _play_cue(effect_id: String, cue: Dictionary, pitch_mul: float) -> void:
	if not is_inside_tree() or muted:
		return
	_ensure_pool()
	var file := str(cue.get("file", ""))
	if not _stream_cache.has(file):
		var loaded := load(AUDIO_DIR + file)
		if loaded is AudioStream:
			_stream_cache[file] = loaded
	if not _stream_cache.has(file):
		return
	var player := _acquire_voice()
	player.stream = _stream_cache[file]
	player.volume_db = float(cue.get("volume_db", 0.0)) + volume_offset_db
	player.pitch_scale = clampf(float(cue.get("pitch", 1.0)) * pitch_mul, 0.25, 4.0)
	player.play()
	played_history.append(effect_id)
	played_files.append(file)
	last_played = effect_id

func _acquire_voice() -> AudioStreamPlayer:
	for i in _players.size():
		var idx := (_next_voice + i) % _players.size()
		if not _players[idx].playing:
			_next_voice = (idx + 1) % _players.size()
			return _players[idx]
	var chosen := _players[_next_voice % _players.size()]
	_next_voice = (_next_voice + 1) % _players.size()
	return chosen

func stop_all() -> void:
	for player in _players:
		player.stop()

## Low-volume looping bed for the battle. Kept on its own player so SFX pools
## and camera-synced one-shots never interrupt or steal its voice.
func start_music() -> void:
	if _music_player == null:
		_music_player = AudioStreamPlayer.new()
		_music_player.name = "BattleMusic"
		_music_player.bus = "Master"
		add_child(_music_player)
		var music := load(MUSIC_FILE)
		if music is AudioStreamMP3:
			music.loop = true
			_music_player.stream = music
	if _music_player.stream != null and not _music_player.playing:
		_music_player.volume_db = MUSIC_VOLUME_DB + volume_offset_db
		_music_player.play()

func stop_music() -> void:
	if _music_player != null:
		_music_player.stop()
