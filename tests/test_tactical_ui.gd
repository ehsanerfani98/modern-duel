extends SceneTree
## Neon landscape tactical-duel presentation + vfx-2d integration checks.
## Run: godot --headless --path . --script tests/test_tactical_ui.gd

const BACK_MUSIC_PATH := "res://back-music/kaazoom-the-piper-full-version-medieval-rpg-g-638392.mp3"

var _failures := 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	_test_landscape_project_settings()
	_test_vfx_library_and_coverage()
	await _test_tactical_battle_view()
	print("TACTICAL UI CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_landscape_project_settings() -> void:
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1280, "project viewport width is landscape 1280")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 720, "project viewport height is landscape 720")
	_check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 0, "Android orientation is landscape")
	_check(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")), "Android ETC2/ASTC texture import remains enabled")

func _test_vfx_library_and_coverage() -> void:
	_check(EffectRegistry.total_effects() == 30, "all 30 original vfx-2d effects are registered")
	var registry_ids := {}
	for category in EffectRegistry.CATEGORIES:
		for entry in category.effects:
			registry_ids[str(entry.id)] = true
			_check(entry.script != null, "effect %s has an original BaseVfx script" % str(entry.id))
	_check(registry_ids.size() == 30, "effect ids are unique")
	var profile_director := VfxDirector.new()
	for id in profile_director.all_effect_ids():
		var profile: Dictionary = profile_director.shake_profile(id)
		_check(float(profile.get("strength", 0.0)) > 0.0, "%s has a non-zero camera shake strength" % id)
		_check(float(profile.get("duration", 0.0)) > 0.0, "%s has a positive camera shake duration" % id)
		_check(float(profile.get("delay", -1.0)) >= 0.0, "%s has a valid camera impact delay" % id)
	_check(VfxDirector.SHAKE_PROFILES.size() == 30, "all 30 effects have bespoke camera profiles")
	var sfx_probe := SfxDirector.new()
	var used_clips := {}
	for id in profile_director.all_effect_ids():
		_check(sfx_probe.has_sound(id), "%s has a sound mapping" % id)
		var cue: Dictionary = SfxDirector.EFFECT_SOUNDS.get(id, {})
		var file := str(cue.get("file", ""))
		used_clips[file] = true
		_check(FileAccess.file_exists(SfxDirector.AUDIO_DIR + file), "%s points at a supplied mp3 clip" % id)
		_check(load(SfxDirector.AUDIO_DIR + file) is AudioStream, "%s maps to an importable AudioStream" % id)
	_check(used_clips.size() == 16, "the mappings use all 16 supplied audio clips")
	_check(FileAccess.file_exists(BACK_MUSIC_PATH) and load(BACK_MUSIC_PATH) is AudioStream, "background music from back-music is importable")
	sfx_probe.free()
	var layer := Node2D.new()
	root.add_child(layer)
	var director := VfxDirector.new()
	director.setup(layer, Vector2(260, 300), Vector2(1020, 300))
	var sorted_registry_ids: Array[String] = []
	for id in registry_ids.keys():
		sorted_registry_ids.append(str(id))
	sorted_registry_ids.sort()
	_check(director.all_effect_ids() == sorted_registry_ids, "director exposes the full EffectRegistry library")

	# Every original effect can be instantiated by the director at arbitrary anchors.
	for id in director.all_effect_ids():
		var fx: BaseVfx = director.play(id, Vector2(260, 300), Vector2(1020, 300))
		_check(fx != null and director.play_counts.get(id, 0) == 1, "effect %s instantiates through VfxDirector" % id)
	_check(director.played_history.size() == 30, "director played all 30 scripts")

	# Exercise the mapping hooks used by the battle screen: every effect id must
	# be reachable from a real card/event/reaction hook, not just a debug list.
	var mapped_layer := Node2D.new()
	root.add_child(mapped_layer)
	var mapped := VfxDirector.new()
	mapped.setup(mapped_layer, Vector2(260, 300), Vector2(1020, 300))
	var neutral := {"ok": true, "hp_loss": 0, "shield_absorbed": 0}
	var calls := [
		["standard_shot", 0, 1], ["standard_shot", 1, 0], ["aimed_shot", 0, 1], ["burst_fire", 0, 1],
		["surprise_attack", 0, 1], ["execution", 0, 1], ["uncertain_shot", 0, 1],
		["uncertain_shot", 0, 1], ["uncertain_shot", 0, 1], ["bayonet_strike", 0, 1],
		["trench", 0, 1], ["smoke_screen", 0, 1], ["ballistic_shield", 0, 1],
		["emergency_shield", 0, 1], ["mark_target", 0, 1], ["spy", 0, 1], ["sabotage", 0, 1],
		["recon", 0, 1], ["deception", 0, 1], ["steal_card", 0, 1], ["weapon_repair", 0, 1],
		["weapon_oil", 0, 1], ["reload", 0, 1], ["random_reload", 0, 1],
		["first_aid", 0, 1], ["first_aid", 1, 0], ["supplies", 0, 1], ["morale", 0, 1],
		["armored_support", 0, 1],
	]
	for call in calls:
		mapped.on_card_resolved(str(call[0]), int(call[1]), int(call[2]), neutral)
	mapped.on_card_resolved("standard_shot", 0, 1, {"ok": true, "hp_loss": 4, "shield_absorbed": 0})
	mapped.on_card_resolved("standard_shot", 0, 1, {"ok": true, "hp_loss": 0, "shield_absorbed": 2})
	mapped.on_card_resolved("trench", 0, 1, {"ok": true, "hp_loss": 0, "shield_absorbed": 0})
	for reaction_id in ["dodge", "take_cover", "counterattack", "disrupt", "redirect_target"]:
		mapped.on_reaction(reaction_id, 1, 0)
	mapped.on_round_started(2)
	mapped.on_environment_event("environmental_explosion")
	mapped.on_pressure_damage(0)
	mapped.on_defeated(0)
	mapped.on_defeated(1)
	for id in mapped.all_effect_ids():
		_check(int(mapped.play_counts.get(id, 0)) > 0, "effect %s is wired to a runtime game hook" % id)
	layer.queue_free()
	mapped_layer.queue_free()

func _test_tactical_battle_view() -> void:
	GameSession.clear()
	GameSession.match_seed = 987654
	var settings := root.get_node_or_null("GameSettings")
	if settings != null:
		settings.reset_to_defaults()
	var logger := root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.clear()
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	var screen: Control = packed.instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	var rm: ReactionManager = screen.reaction_manager
	_check(screen.size.x >= 960.0 and screen.size.y >= 540.0, "battle screen has a usable landscape-sized canvas")
	_check(screen._world_root is Node2D and screen._vfx_backdrop != null, "vfx-2d backdrop world is mounted behind the interface")
	_check(screen._actors.size() == 2, "two duelist actors are mounted")
	_check(screen._actors[0] is DuelistActor and screen._actors[1] is DuelistActor, "actors extend the vfx-2d ArenaMarker character class")
	_check(screen._actors[0].position.x < screen._actors[1].position.x, "blue duelist stands on the left and red opponent on the right")
	_check(screen._fx_layer != null and screen._vfx.fx_layer == screen._fx_layer, "all 30 effect scripts render in the dedicated VFX layer")
	_check(screen._camera_shaker != null and screen._camera_shaker.target == screen._world_root, "camera shaker is attached to the battle world")
	_check(screen._sfx != null and screen._sfx.get_child_count() >= SfxDirector.VOICE_COUNT, "pooled SFX voices are mounted for overlapping audio")
	var bg_music := root.get_node_or_null("BackgroundMusic")
	_check(bg_music != null and bg_music.player != null, "global background music autoload owns one persistent player")
	_check(bg_music.player.stream is AudioStreamMP3 and bg_music.player.stream.loop, "the supplied back-music is loaded as a looping stream")
	_check(bg_music.player.playing and bg_music.player.bus == "Music", "background music plays through the user-controllable Music bus")
	_check(not screen.get_node("SafeArea").visible, "legacy portrait layout is no longer painted")
	_check(screen._visual_ui != null and screen._visual_ui.size.x == screen.size.x, "new tactical HUD covers the landscape canvas")
	_check(screen._player_hud.view.get("display_name", "") == mm.players[0].display_name, "blue HUD shows player owner view")
	_check(screen._enemy_hud.view.get("display_name", "") == mm.players[1].display_name, "red HUD shows opponent public view")
	_check(not screen._enemy_hud.view.has("ammo"), "opponent header stays public: no hidden ammo leaked into its view")
	_check(screen._weapon_panel.view.has("ammo"), "bottom-left weapon console is owner-only and shows ammo")
	_check(screen._resource_panel.view.has("deck_count") and screen._resource_panel.view.has("discard_count"), "resource console shows deck and discard counters")
	_check(screen._vis_log_label.get_global_rect().size.y > 10.0 and screen._vis_log_label.text.length() > 0, "last-events feed is visible and populated")
	_check(screen._vis_status_label.text.length() > 0, "action toast has the latest event text")
	_check(screen._visual_cards.size() == mm.players[0].hand.size(), "visual hand fan shows every card in the active hand")
	_check(screen._selected_visual_id != "", "a default card is selected in the fan")
	var selected_count := 0
	for card_view in screen._visual_cards:
		_check(card_view is NeonHandCard, "hand fan is built from NeonHandCard widgets")
		if card_view.selected:
			selected_count += 1
		_check(card_view.card_id != "" and card_view.accent != Color.TRANSPARENT, "neon card carries type colour and card data")
	_check(selected_count == 1, "exactly one enlarged card is highlighted")
	_check(screen._actors[0].statuses == mm.players[0].statuses and screen._actors[1].statuses == mm.players[1].statuses, "status effects are mirrored onto the character actors")

	# Real card play through the visible fan: select -> confirm target -> human passes reaction.
	mm.players[0].hand.clear()
	mm.players[0].hand.append(CardDB.get_by_id("standard_shot"))
	mm.players[0].energy = 3
	mm.players[0].ammo = 3
	mm.players[1].hand.clear()
	mm.players[1].reactions_left_this_turn = 1
	screen._selected_visual_id = ""
	screen._refresh()
	await process_frame
	_check(screen._visual_cards.size() == 1 and screen._visual_cards[0].card_id == "standard_shot", "refresh rebuilds the visual hand from real hand state")
	_check(screen._selected_visual_id == "standard_shot", "first visible card becomes selected when nothing was selected")
	var hp_before := mm.players[1].hp
	screen._on_visual_card_activated("standard_shot")
	await process_frame
	_check(screen.get_node("%TargetOverlay").visible, "activating a selected enemy-target card opens the target modal")
	screen._confirm_target_pressed()
	await process_frame
	_check(rm.is_window_open() and screen._visual_cards.is_empty(), "reaction window hides the hand fan while waiting")
	screen._on_pass_reaction_pressed()
	await process_frame
	_check(int(screen._vfx.play_counts.get("single_shot", 0)) >= 1, "resolving standard_shot triggers the original single_shot VFX")
	_check(int(screen._vfx.play_counts.get("hit_taken", 0)) >= 1, "damaging the opponent triggers the original hit_taken VFX")
	_check(screen._sfx.played_history.has("single_shot"), "the fired shot also plays its mapped supplied sound immediately")
	await create_timer(0.13).timeout
	_check(screen._camera_shaker.shake_events >= 1, "playing the shot VFX requests a coordinated camera shake")
	_check(screen._camera_shaker.last_strength > 0.0, "shot camera impulse carries its mapped strength")
	_check(screen._camera_shaker.peak_offset > 0.001, "camera shake visibly moves the world while the HUD stays outside the shake target")
	_check(mm.players[1].hp < hp_before, "test shot still applies real game damage")
	_check("اجرا شد" in screen._vis_status_label.text, "action toast returns from waiting text to the resolved card result")
	_check(screen._actors[0].alive and screen._actors[1].alive and screen._actors[1].hp == float(mm.players[1].hp), "actor health mirrors the real player state")
	_check(screen._visual_cards.is_empty(), "played card leaves the visual fan")

	# AI target's Dodge reaction plays the original deflect effect and avoids damage.
	mm.players[0].hand.clear()
	mm.players[0].hand.append(CardDB.get_by_id("standard_shot"))
	mm.players[0].energy = 3
	mm.players[0].ammo = 3
	mm.players[1].hand.clear()
	mm.players[1].hand.append(CardDB.get_by_id("dodge"))
	mm.players[1].reactions_left_this_turn = 1
	screen._refresh()
	await process_frame
	var hp_before_dodge := mm.players[1].hp
	screen._selected_visual_id = "standard_shot"
	screen._play_card(CardDB.get_by_id("standard_shot"))
	await process_frame
	_check(rm.is_window_open(), "opponent gets a reaction window against the second shot")
	screen._on_reaction_choice_pressed("dodge")
	await process_frame
	_check(int(screen._vfx.play_counts.get("deflect", 0)) == 1, "Dodge triggers the original deflect VFX")
	_check(mm.players[1].hp == hp_before_dodge, "Dodge really cancels the shot while VFX plays")
	_check(not rm.is_window_open(), "reaction window closes after the VFX-backed choice")
	await create_timer(0.15).timeout
	_check(screen._sfx.played_history.has("deflect"), "Dodge VFX also plays its supplied whoosh sound on impact")

	# Travelling impact: rocket camera impulse waits for the impact frame, and
	# the full camera rig settles back to its resting transform afterwards.
	await create_timer(0.35).timeout
	var shake_before_rocket: int = screen._camera_shaker.shake_events
	screen._vfx.play("rocket", screen._vfx.actor_positions[0], screen._vfx.actor_positions[1])
	_check(screen._camera_shaker.shake_events == shake_before_rocket, "rocket launch does not shake early; its impulse is scheduled for impact")
	await create_timer(0.62).timeout
	_check(screen._camera_shaker.shake_events > shake_before_rocket, "rocket impact fires the delayed camera impulse")
	_check(screen._camera_shaker.last_strength >= 0.9, "rocket impact uses a strong camera profile")
	_check(screen._sfx.played_history.has("rocket"), "rocket impact sound is scheduled and played")
	await create_timer(0.85).timeout
	_check(screen._camera_shaker.impulses.is_empty() and screen._camera_shaker.intensity == 0.0, "camera impulses decay back to rest")
	_check(screen._world_root.position.length() < 0.001 and absf(screen._world_root.rotation) < 0.0001, "world returns to its resting camera transform")

	# Layout snapshots for the other screens still instantiate in landscape.
	screen.queue_free()
	await process_frame
	GameSession.clear()
	for path in ["res://scenes/ui/MainMenu.tscn", "res://scenes/ui/DraftScreen.tscn"]:
		var scene: Control = load(path).instantiate()
		scene.theme = UiTheme.build()
		root.add_child(scene)
		await process_frame
		_check(scene.size.x >= 1280 and scene.size.y >= 720, "%s fits the landscape viewport" % path)
		scene.queue_free()
		await process_frame
	GameSession.clear()
