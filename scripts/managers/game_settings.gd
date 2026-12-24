extends Node
## Persistent game settings (autoload: GameSettings).
## Controls Master/Music/SFX buses, optional fullscreen and camera shake strength.
## Values are saved immediately to user://settings.cfg.

signal settings_changed
signal camera_shake_changed(strength: float)

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"
const SECTION_VIDEO := "video"

const DEFAULTS := {
	"master_volume": 90,
	"music_volume": 45,
	"sfx_volume": 85,
	"master_muted": false,
	"music_muted": false,
	"sfx_muted": false,
	"camera_shake_strength": 100,
	"fullscreen": false,
}

const BUS_NAMES := {
	"master": "Master",
	"music": "Music",
	"sfx": "SFX",
}

var master_volume: int = 90
var music_volume: int = 45
var sfx_volume: int = 85
var master_muted := false
var music_muted := false
var sfx_muted := false
## 0..100 percent of the tuned camera shake profile.
var camera_shake_strength: int = 100
var fullscreen := false
## Defaults to user://settings.cfg; tests may point this at a workspace path.
var settings_path := SETTINGS_PATH

func _ready() -> void:
	_ensure_buses()
	load_settings()

func _ensure_buses() -> void:
	for bus_key in ["music", "sfx"]:
		var bus_name: String = BUS_NAMES[bus_key]
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")

func to_dict() -> Dictionary:
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"master_muted": master_muted,
		"music_muted": music_muted,
		"sfx_muted": sfx_muted,
		"camera_shake_strength": camera_shake_strength,
		"fullscreen": fullscreen,
	}

func _apply_from_dict(values: Dictionary) -> void:
	master_volume = clampi(int(values.get("master_volume", DEFAULTS.master_volume)), 0, 100)
	music_volume = clampi(int(values.get("music_volume", DEFAULTS.music_volume)), 0, 100)
	sfx_volume = clampi(int(values.get("sfx_volume", DEFAULTS.sfx_volume)), 0, 100)
	master_muted = bool(values.get("master_muted", DEFAULTS.master_muted))
	music_muted = bool(values.get("music_muted", DEFAULTS.music_muted))
	sfx_muted = bool(values.get("sfx_muted", DEFAULTS.sfx_muted))
	camera_shake_strength = clampi(int(values.get("camera_shake_strength", DEFAULTS.camera_shake_strength)), 0, 100)
	fullscreen = bool(values.get("fullscreen", DEFAULTS.fullscreen))

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		_apply_from_dict(DEFAULTS)
		apply_all()
		return
	var loaded := DEFAULTS.duplicate()
	loaded["master_volume"] = cfg.get_value(SECTION_AUDIO, "master_volume", DEFAULTS.master_volume)
	loaded["music_volume"] = cfg.get_value(SECTION_AUDIO, "music_volume", DEFAULTS.music_volume)
	loaded["sfx_volume"] = cfg.get_value(SECTION_AUDIO, "sfx_volume", DEFAULTS.sfx_volume)
	loaded["master_muted"] = cfg.get_value(SECTION_AUDIO, "master_muted", DEFAULTS.master_muted)
	loaded["music_muted"] = cfg.get_value(SECTION_AUDIO, "music_muted", DEFAULTS.music_muted)
	loaded["sfx_muted"] = cfg.get_value(SECTION_AUDIO, "sfx_muted", DEFAULTS.sfx_muted)
	loaded["camera_shake_strength"] = cfg.get_value(SECTION_VIDEO, "camera_shake_strength", DEFAULTS.camera_shake_strength)
	loaded["fullscreen"] = cfg.get_value(SECTION_VIDEO, "fullscreen", DEFAULTS.fullscreen)
	_apply_from_dict(loaded)
	apply_all()

func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	cfg.set_value(SECTION_AUDIO, "music_volume", music_volume)
	cfg.set_value(SECTION_AUDIO, "sfx_volume", sfx_volume)
	cfg.set_value(SECTION_AUDIO, "master_muted", master_muted)
	cfg.set_value(SECTION_AUDIO, "music_muted", music_muted)
	cfg.set_value(SECTION_AUDIO, "sfx_muted", sfx_muted)
	cfg.set_value(SECTION_VIDEO, "camera_shake_strength", camera_shake_strength)
	cfg.set_value(SECTION_VIDEO, "fullscreen", fullscreen)
	return cfg.save(settings_path)

func apply_all() -> void:
	_ensure_buses()
	_apply_bus("master", master_volume / 100.0, master_muted)
	_apply_bus("music", music_volume / 100.0, music_muted or master_muted)
	_apply_bus("sfx", sfx_volume / 100.0, sfx_muted or master_muted)
	_apply_fullscreen()
	camera_shake_changed.emit(camera_shake_multiplier())
	settings_changed.emit()

func _apply_bus(kind: String, linear: float, muted: bool) -> void:
	var bus_name: String = BUS_NAMES.get(kind, "Master")
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, muted or linear <= 0.0001)

func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		return
	var window := get_window()
	if window == null:
		return
	var wanted := Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
	if window.mode != wanted:
		window.mode = wanted

func get_volume(kind: String) -> int:
	match kind:
		"master":
			return master_volume
		"music":
			return music_volume
		"sfx":
			return sfx_volume
	return 0

func set_volume(kind: String, value: float) -> void:
	var clamped := clampi(int(round(value)), 0, 100)
	match kind:
		"master":
			if master_volume == clamped:
				return
			master_volume = clamped
			_apply_from_audio_change()
		"music":
			if music_volume == clamped:
				return
			music_volume = clamped
			_apply_from_audio_change()
		"sfx":
			if sfx_volume == clamped:
				return
			sfx_volume = clamped
			_apply_from_audio_change()

func _apply_from_audio_change() -> void:
	_apply_bus("master", master_volume / 100.0, master_muted)
	_apply_bus("music", music_volume / 100.0, music_muted or master_muted)
	_apply_bus("sfx", sfx_volume / 100.0, sfx_muted or master_muted)
	save_settings()
	settings_changed.emit()

func is_muted(kind: String) -> bool:
	match kind:
		"master":
			return master_muted
		"music":
			return music_muted
		"sfx":
			return sfx_muted
	return false

func set_muted(kind: String, muted: bool) -> void:
	match kind:
		"master":
			if master_muted == muted:
				return
			master_muted = muted
		"music":
			if music_muted == muted:
				return
			music_muted = muted
		"sfx":
			if sfx_muted == muted:
				return
			sfx_muted = muted
		_:
			return
	_apply_from_audio_change()

func set_camera_shake_strength(value: float) -> void:
	var clamped := clampi(int(round(value)), 0, 100)
	if camera_shake_strength == clamped:
		return
	camera_shake_strength = clamped
	save_settings()
	camera_shake_changed.emit(camera_shake_multiplier())
	settings_changed.emit()

func camera_shake_multiplier() -> float:
	return clampf(float(camera_shake_strength) / 100.0, 0.0, 1.0)

func set_fullscreen(enabled: bool) -> void:
	if fullscreen == enabled:
		return
	fullscreen = enabled
	_apply_fullscreen()
	save_settings()
	settings_changed.emit()

func reset_to_defaults(save: bool = true) -> void:
	_apply_from_dict(DEFAULTS)
	if save:
		save_settings()
	apply_all()
