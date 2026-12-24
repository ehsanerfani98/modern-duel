extends SceneTree
## Persistent settings screen, audio bus routing, mute logic and camera setting.
## Run: godot --headless --path . --script tests/test_game_settings.gd

var _failures := 0
var _test_settings_file := ""

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	var settings := root.get_node_or_null("GameSettings")
	if settings != null:
		# This sandbox may not allow writing outside the workspace (user://).
		# Persistence is identical on disk; only the path is redirected for tests.
		_test_settings_file = ProjectSettings.globalize_path("res://.godot/test_game_settings.cfg")
		settings.settings_path = _test_settings_file
	await _test_settings_model_and_persistence()
	await _test_settings_screen_and_navigation()
	await _test_settings_affect_battle_and_music()
	if settings != null:
		settings.reset_to_defaults()
		settings.settings_path = settings.SETTINGS_PATH
	if _test_settings_file != "" and FileAccess.file_exists(_test_settings_file):
		DirAccess.remove_absolute(_test_settings_file)
	print("SETTINGS CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _approx(value: float, wanted: float, tolerance: float = 0.02) -> bool:
	return absf(value - wanted) <= tolerance

func _test_settings_model_and_persistence() -> void:
	var settings := root.get_node_or_null("GameSettings")
	_check(settings != null, "GameSettings autoload exists")
	if settings == null:
		return
	settings.reset_to_defaults()
	_check(settings.master_volume == 90 and settings.music_volume == 45 and settings.sfx_volume == 85, "default volume mix is initialized")
	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	_check(music_bus != -1 and sfx_bus != -1, "dedicated Music and SFX buses are created")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.45), "Music bus starts at the default music volume")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)), 0.85), "SFX bus starts at the default effects volume")

	settings.set_volume("master", 50.0)
	settings.set_volume("music", 25.0)
	settings.set_volume("sfx", 60.0)
	_check(settings.get_volume("master") == 50 and settings.get_volume("music") == 25 and settings.get_volume("sfx") == 60, "volume setters store integer percentages")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.50), "Master slider drives the hardware Master bus")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.25), "music slider drives only the Music bus")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)), 0.60), "effects slider drives only the SFX bus")

	settings.set_muted("music", true)
	_check(AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(sfx_bus), "music mute is independent from effects mute")
	settings.set_muted("sfx", true)
	_check(AudioServer.is_bus_mute(sfx_bus) and AudioServer.is_bus_mute(music_bus), "both effect and music channels can be muted separately")
	settings.set_muted("sfx", false)
	_check(not AudioServer.is_bus_mute(sfx_bus) and AudioServer.is_bus_mute(music_bus), "unmuting effects leaves music muted")
	settings.set_muted("master", true)
	_check(AudioServer.is_bus_mute(0) and AudioServer.is_bus_mute(music_bus) and AudioServer.is_bus_mute(sfx_bus), "master mute silences every bus")
	settings.set_muted("master", false)
	_check(not AudioServer.is_bus_mute(0) and AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(sfx_bus), "unmuting master restores each channel's own mute state")
	settings.set_muted("music", false)
	_check(not AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(sfx_bus), "all channels are audible again")
	settings.set_volume("sfx", 0.0)
	_check(AudioServer.is_bus_mute(sfx_bus), "zero effect volume is silence even when not explicitly muted")
	settings.set_volume("sfx", 64.0)
	_check(not AudioServer.is_bus_mute(sfx_bus), "raising effect volume from zero restores sound")

	settings.set_camera_shake_strength(0.0)
	_check(settings.camera_shake_strength == 0 and settings.camera_shake_multiplier() == 0.0, "camera shake can be disabled from settings")
	settings.set_camera_shake_strength(50.0)
	_check(_approx(settings.camera_shake_multiplier(), 0.5, 0.001), "camera shake strength is a 0..100 percentage")
	settings.set_camera_shake_strength(100.0)
	settings.set_muted("music", true)
	settings.set_fullscreen(true)
	# Values should already be saved immediately by their setters.
	_check(FileAccess.file_exists(settings.settings_path), "settings file is written to the configured user-data path")
	settings.reset_to_defaults(false)  # changes memory only, leaving the custom file
	_check(settings.music_muted == false and settings.music_volume == 45, "in-memory reset without save restores defaults")
	settings.load_settings()
	_check(settings.master_volume == 50 and settings.music_volume == 25 and settings.sfx_volume == 64, "custom volumes reload from disk")
	_check(settings.music_muted and not settings.sfx_muted and settings.fullscreen, "mute states and fullscreen reload from disk")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.25) and AudioServer.is_bus_mute(music_bus), "reloaded settings are applied to audio buses")
	settings.reset_to_defaults()
	_check(settings.camera_shake_strength == 100 and not settings.fullscreen and settings.master_volume == 90, "Reset to Defaults restores the original mix and behavior")
	_check(settings.save_settings() == OK, "settings can be written successfully")

func _test_settings_screen_and_navigation() -> void:
	var settings := root.get_node_or_null("GameSettings")
	if settings == null:
		return
	settings.reset_to_defaults()
	GameSession.clear()
	var menu: Control = load("res://scenes/ui/MainMenu.tscn").instantiate()
	menu.theme = UiTheme.build()
	root.add_child(menu)
	await process_frame
	_check(menu.has_node("%SettingsButton") and menu.get_node("%SettingsButton").visible, "Main Menu exposes a visible Settings button")
	var nav: Array[String] = []
	menu.navigate_requested.connect(func(screen: String) -> void: nav.append(screen))
	menu.get_node("%SettingsButton").pressed.emit()
	_check(nav == ["settings"], "Settings button requests the settings screen")
	menu.queue_free()
	await process_frame
	_check(SceneRouter.SCREENS.has("settings"), "SceneRouter registers the settings screen")

	var screen: Control = load("res://scenes/ui/SettingsScreen.tscn").instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	var master_slider: HSlider = screen.get_node("%MasterSlider")
	var music_slider: HSlider = screen.get_node("%MusicSlider")
	var sfx_slider: HSlider = screen.get_node("%SfxSlider")
	var shake_slider: HSlider = screen.get_node("%ShakeSlider")
	var master_mute: Button = screen.get_node("%MasterMuteButton")
	var music_mute: Button = screen.get_node("%MusicMuteButton")
	var sfx_mute: Button = screen.get_node("%SfxMuteButton")
	_check(int(master_slider.value) == 90 and int(music_slider.value) == 45 and int(sfx_slider.value) == 85, "settings screen loads persisted slider values")
	_check("۹۰" in screen.get_node("%MasterValueLabel").text and "۴۵" in screen.get_node("%MusicValueLabel").text, "sliders show Persian numeric readouts")
	master_slider.value = 40.0
	music_slider.value = 30.0
	sfx_slider.value = 70.0
	shake_slider.value = 55.0
	_check(settings.master_volume == 40 and settings.music_volume == 30 and settings.sfx_volume == 70, "dragging sliders updates live settings immediately")
	_check(settings.camera_shake_strength == 55 and "۵۵" in screen.get_node("%ShakeValueLabel").text, "camera shake slider updates the setting and readout")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))), 0.30), "music slider changes audio output live")
	music_mute.button_pressed = true
	sfx_mute.button_pressed = true
	_check(settings.is_muted("music") and settings.is_muted("sfx"), "channel mute buttons toggle the corresponding channels")
	_check("قطع" in music_mute.text and "قطع" in sfx_mute.text, "mute buttons clearly show their muted state")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "channel mute buttons silence the actual audio buses")
	music_mute.button_pressed = false
	sfx_mute.button_pressed = false
	master_mute.button_pressed = true
	_check(settings.is_muted("master") and "قطع" in master_mute.text and AudioServer.is_bus_mute(0), "Mute All button silences the master output")
	master_mute.button_pressed = false
	_check(not AudioServer.is_bus_mute(0) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "unmuting master restores sound")
	screen.get_node("%PreviewSfxButton").pressed.emit()
	await process_frame
	_check(screen._preview_sfx != null and screen._preview_sfx.played_history.has("power_up"), "preview button plays a real supplied sound effect through the SFX pool")
	screen.get_node("%ResetDefaultsButton").pressed.emit()
	await process_frame
	_check(settings.master_volume == 90 and settings.music_volume == 45 and settings.sfx_volume == 85 and settings.camera_shake_strength == 100, "Reset button restores all defaults")
	_check(int(master_slider.value) == 90 and int(music_slider.value) == 45 and int(sfx_slider.value) == 85 and int(shake_slider.value) == 100, "Reset button also updates every UI control")
	var leave: Array[String] = []
	screen.navigate_requested.connect(func(target: String) -> void: leave.append(target))
	screen.get_node("%BackButton").pressed.emit()
	_check(leave == ["menu"], "Back button returns to the Main Menu")
	screen.queue_free()
	await process_frame

func _test_settings_affect_battle_and_music() -> void:
	var settings := root.get_node_or_null("GameSettings")
	var bg := root.get_node_or_null("BackgroundMusic")
	_check(bg != null and bg.player != null, "BackgroundMusic autoload exists globally")
	if settings == null or bg == null:
		return
	settings.reset_to_defaults()
	GameSession.clear()
	GameSession.match_seed = 777123
	var music_before: AudioStreamPlayer = bg.player
	var music_pos_before: float = bg.player.get_playback_position()
	var menu: Control = load("res://scenes/ui/MainMenu.tscn").instantiate()
	menu.theme = UiTheme.build()
	root.add_child(menu)
	await process_frame
	_check(bg.player == music_before and bg.player.playing, "background music keeps playing on Main Menu")
	_check(bg.player.bus == "Music" and bg.player.stream is AudioStreamMP3 and bg.player.stream.loop, "back-music uses the Music bus as a looping stream")
	menu.queue_free()
	await process_frame
	var screen: Control = load("res://scenes/ui/BattleScreen.tscn").instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	await process_frame
	_check(bg.player == music_before and bg.player.playing, "the same background music player survives entering battle")
	_check(bg.player.get_playback_position() >= music_pos_before, "background music playback advances continuously across screens")
	_check(screen._sfx._players.size() == SfxDirector.VOICE_COUNT and screen._sfx._players[0].bus == "SFX", "all battle sound-effect voices route through the controllable SFX bus")
	settings.set_volume("music", 20.0)
	settings.set_volume("sfx", 35.0)
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))), 0.20), "changing music volume affects the already playing global track")
	_check(_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))), 0.35), "changing effects volume affects the battle voice pool")
	settings.set_muted("master", true)
	_check(bg.player.playing and AudioServer.is_bus_mute(0), "Mute All keeps the music player alive but silences master output")
	settings.set_muted("master", false)

	# Camera setting is read when each VFX requests its impulse.
	var shaker: CameraShaker = screen._camera_shaker
	settings.set_camera_shake_strength(0.0)
	var before: int = shaker.shake_events
	screen._vfx.play("explosion", screen._vfx.actor_positions[1], screen._vfx.actor_positions[1])
	await process_frame
	_check(shaker.shake_events == before and shaker.impulses.is_empty(), "0% camera shake setting suppresses battle camera impulses")
	settings.set_camera_shake_strength(100.0)
	screen._vfx.play("explosion", screen._vfx.actor_positions[1], screen._vfx.actor_positions[1])
	_check(shaker.shake_events == before + 1 and shaker.last_strength >= 0.99, "100% setting restores the tuned full-strength camera impulse")
	await process_frame
	await process_frame
	_check(shaker.peak_offset > 0.001, "enabled camera setting really offsets the battle world")
	_check(screen._sfx.played_history.has("explosion"), "sound effects still play independently of camera-shake setting")
	screen.queue_free()
	await process_frame
	_check(bg.player == music_before and bg.player.playing, "background music continues after leaving battle")
	settings.reset_to_defaults()
