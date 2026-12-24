extends SceneTree
## Phase 4 check: TurnManager and the turn HUD.
## Run: godot --headless --path . --script tests/test_phase4_turn.gd

var _failures := 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _pool_ids() -> Array:
	var ids: Array = []
	for card in CardDB.all():
		for i in card.max_copies:
			ids.append(card.id)
	return ids

func _new_match() -> MatchManager:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(1234)
	mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
	mm.set_first_starter(0)
	mm.begin_round()
	return mm

func _initialize() -> void:
	_test_turn_start_and_main()
	_test_hand_limit_at_turn_start()
	_test_energy_payment_and_phases()
	_test_end_turn_and_status_ticks()
	_test_poison_effects()
	_test_pressure_and_sudden_death_turns()
	await _test_ui_smoke()
	print("PHASE4 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_turn_start_and_main() -> void:
	var mm := _new_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	var started: Array = []
	var phases: Array = []
	var windows: Array = []
	var resolutions: Array = []
	tm.turn_started.connect(func(player: int, turn: int) -> void: started.append([player, turn]))
	tm.phase_changed.connect(func(phase: TurnManager.TurnPhase) -> void: phases.append(phase))
	tm.reaction_window_opened.connect(func(active: int, responder: int, context: Dictionary) -> void: windows.append([active, responder, context]))
	tm.resolution_started.connect(func(context: Dictionary) -> void: resolutions.append(context))

	_check(not tm.end_turn(), "cannot end a turn before one starts")
	_check(tm.begin_first_turn(), "first turn starts")
	_check(tm.active_player_index == 0 and tm.turn_index == 1, "player 0 turn 1")
	_check(tm.phase == TurnManager.TurnPhase.MAIN, "turn start leads to MAIN")
	_check(tm.phase_history == [TurnManager.TurnPhase.TURN_START, TurnManager.TurnPhase.MAIN], "phase history TURN_START -> MAIN")
	_check(started == [[0, 1]], "turn_started emitted once")
	_check(phases == [TurnManager.TurnPhase.TURN_START, TurnManager.TurnPhase.MAIN], "phase_changed emitted in order")
	_check(mm.players[0].energy == 3, "energy refilled to 3 at turn start")
	_check(mm.players[0].hand.size() == 6 and mm.players[0].deck_pile.size() == 24, "one card drawn at turn start")
	_check(mm.players[1].hand.size() == 5 and mm.players[1].energy == 0, "opponent is not touched")
	_check(mm.turn_counts[0] == 0 and mm.turn_counts[1] == 0, "match turn count waits for turn end")
	_check(not tm.begin_first_turn(), "cannot start another turn while one is active")
	_check(not tm.begin_turn(1), "begin_turn rejected while active")
	_check(tm.active_player() == mm.players[0], "active_player helper")
	_check(tm.opponent_index() == 1, "opponent_index helper")

	# Reaction window and resolution around a played card.
	var context := {"card": "standard_shot", "source": 0}
	_check(tm.open_reaction_window(context), "reaction window opens from MAIN")
	_check(tm.phase == TurnManager.TurnPhase.REACTION_WINDOW, "phase is REACTION_WINDOW")
	_check(windows == [[0, 1, context]], "reaction_window_opened has active, responder and context")
	_check(not tm.open_reaction_window(), "reaction window cannot open twice")
	_check(not tm.begin_resolution({"card": "bayonet_strike"}), "cannot go straight to resolution while reacting")
	_check(tm.close_reaction_window(), "closing reaction window moves to RESOLUTION")
	_check(tm.phase == TurnManager.TurnPhase.RESOLUTION, "phase is RESOLUTION")
	_check(resolutions == [context], "resolution_started carries the context")
	_check(not tm.close_reaction_window(), "reaction window can only close once")
	_check(not tm.begin_resolution({"card": "bayonet_strike"}), "cannot begin resolution while resolving")
	_check(tm.finish_resolution(), "resolution finishes")
	_check(tm.phase == TurnManager.TurnPhase.MAIN, "finish_resolution returns to MAIN")
	_check(not tm.finish_resolution(), "finish_resolution needs RESOLUTION phase")
	_check(tm.begin_resolution({"card": "bayonet_strike"}), "card without reaction goes straight to RESOLUTION")
	_check(tm.phase == TurnManager.TurnPhase.RESOLUTION, "straight RESOLUTION phase")
	_check(resolutions.size() == 2 and resolutions[1] == {"card": "bayonet_strike"}, "second resolution context")
	_check(tm.finish_resolution() and tm.phase == TurnManager.TurnPhase.MAIN, "back to MAIN again")

func _test_hand_limit_at_turn_start() -> void:
	var mm := _new_match()
	var p0 := mm.players[0]
	DeckManager.draw_cards(p0, 3, mm.rng)
	_check(p0.hand.size() == 8 and p0.deck_pile.size() == 22, "hand filled to 8 before the turn")
	var tm := TurnManager.new()
	tm.attach(mm)
	_check(tm.begin_first_turn() and tm.phase == TurnManager.TurnPhase.MAIN, "turn still starts with full hand")
	_check(p0.hand.size() == 8 and p0.deck_pile.size() == 22, "no draw when the hand is full")
	_check(p0.energy == 3, "energy is still refilled")

func _test_energy_payment_and_phases() -> void:
	var mm := _new_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	tm.begin_first_turn()
	var p0 := mm.players[0]
	var p1 := mm.players[1]
	var shot := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var dodge := CardDB.get_by_id("dodge")
	_check(not tm.try_pay_for_card(1, shot), "inactive player cannot pay")
	_check(not tm.try_pay_for_card(-1, shot), "invalid player cannot pay")
	_check(not tm.try_pay_for_card(0, null), "null card cannot be paid")
	_check(tm.try_pay_for_card(0, aimed) and p0.energy == 1, "paying 2 leaves 1 energy")
	_check(not tm.try_pay_for_card(0, aimed) and p0.energy == 1, "card without enough energy is rejected")
	_check(tm.try_pay_for_card(0, dodge) and p0.energy == 1, "0-cost reaction card is free")
	_check(tm.try_pay_for_card(0, shot) and p0.energy == 0, "paying 1 leaves 0 energy")
	_check(not tm.try_pay_for_card(0, shot) and p0.energy == 0, "no energy left for another card")
	_check(p1.energy == 0, "opponent energy untouched")
	_check(p0.hand.size() == 6, "paying energy does not change the hand")

	# No payment outside MAIN.
	tm.end_turn()
	tm.end_turn()
	_check(tm.active_player_index == 0 and tm.turn_index == 3 and p0.energy == 3, "energy refilled on the next turn of player 0")
	tm.open_reaction_window({})
	_check(tm.phase == TurnManager.TurnPhase.REACTION_WINDOW and not tm.try_pay_for_card(0, shot), "cannot pay during REACTION_WINDOW")
	_check(tm.end_turn() or tm.phase == TurnManager.TurnPhase.IDLE, "end_turn from reaction window is allowed")
	# End turn from reaction window: player 1 turn 4 starts.
	_check(tm.active_player_index == 1 and tm.phase == TurnManager.TurnPhase.MAIN, "next player turn after ending from reaction window")
	tm.begin_resolution({"card": "standard_shot"})
	_check(not tm.try_pay_for_card(1, shot), "cannot pay during RESOLUTION")
	tm.finish_resolution()

func _test_end_turn_and_status_ticks() -> void:
	var mm := _new_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	var ended: Array = []
	var started: Array = []
	tm.turn_ended.connect(func(player: int) -> void: ended.append(player))
	tm.turn_started.connect(func(player: int, turn: int) -> void: started.append([player, turn]))
	tm.begin_first_turn()
	var p0 := mm.players[0]
	var p1 := mm.players[1]
	p0.add_status("covered", 2)
	p0.add_status("poisoned", 0) # ignored, duration must be positive
	_check(not p0.has_status("poisoned"), "zero duration status is ignored")
	p0.jam_modifiers.append({"delta": -0.10, "turns": 1})
	p1.add_status("marked", 1)
	p1.reactions_left_this_turn = 0
	p0.reactions_left_this_turn = 0

	_check(tm.end_turn(), "end turn passes to player 1")
	_check(ended == [0], "turn_ended emitted for player 0")
	_check(started == [[0, 1], [1, 2]], "turn_started emitted for both turns")
	_check(tm.active_player_index == 1 and tm.turn_index == 2 and tm.phase == TurnManager.TurnPhase.MAIN, "player 1 turn 2 in MAIN")
	_check(mm.turn_counts[0] == 1 and mm.turn_counts[1] == 0, "match counted player 0's turn")
	_check(p1.energy == 3 and p1.hand.size() == 6, "player 1 got turn start effects")
	_check(p1.reactions_left_this_turn == 1 and p0.reactions_left_this_turn == 1, "reactions reset at turn start")
	_check(p0.status_turns("covered") == 1, "covered ticks down at owner's turn end")
	_check(p0.jam_modifiers.is_empty(), "timed jam modifier expires at turn end")
	_check(p1.status_turns("marked") == 1, "opponent status does not tick on player 0's turn")

	_check(tm.end_turn(), "player 1 ends turn")
	_check(tm.active_player_index == 0 and tm.turn_index == 3, "player 0 turn 3")
	_check(p0.energy == 3, "energy refilled to 3, not carried over")
	_check(p1.status_turns("marked") == 0 and not p1.has_status("marked"), "marked expired at player 1's turn end")
	_check(p0.status_turns("covered") == 1, "covered still active during opponent's turn")

	tm.end_turn()
	_check(not p0.has_status("covered"), "covered expired after its second turn")

func _test_poison_effects() -> void:
	var mm := _new_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	mm.players[0].add_status("poisoned", 2)
	tm.begin_first_turn()
	_check(mm.players[0].hp == 19, "poison deals 1 damage at turn start")
	_check(mm.players[0].energy == 3 and tm.phase == TurnManager.TurnPhase.MAIN, "poison does not stop the turn")
	tm.end_turn()
	_check(mm.players[0].status_turns("poisoned") == 1, "poison ticks after turn end")
	tm.end_turn()
	_check(mm.players[0].hp == 18, "poison hits again on the next turn")
	tm.end_turn()
	_check(not mm.players[0].has_status("poisoned"), "poison expired after 2 turns")
	tm.end_turn()
	_check(mm.players[0].hp == 18, "no poison damage after expiry")

	# Lethal poison ends the round at Turn Start.
	var mm2 := _new_match()
	var tm2 := TurnManager.new()
	tm2.attach(mm2)
	var round_ended_events: Array = []
	mm2.round_ended.connect(func(round_number: int, winner_id: String, reason: MatchManager.RoundEndReason) -> void:
		round_ended_events.append([round_number, winner_id, reason]))
	mm2.players[0].hp = 1
	mm2.players[0].add_status("poisoned", 1)
	_check(tm2.begin_first_turn(), "turn starts before poison kills")
	_check(mm2.players[0].hp == 0, "lethal poison reduces hp to 0")
	_check(not mm2.round_active and tm2.phase == TurnManager.TurnPhase.IDLE, "round ends and turn manager goes idle")
	_check(round_ended_events.size() == 1 and round_ended_events[0][1] == "player_1" and round_ended_events[0][2] == MatchManager.RoundEndReason.HP_ZERO, "opponent wins the round")
	_check(not tm2.end_turn(), "no turn actions after the round ended")

func _test_pressure_and_sudden_death_turns() -> void:
	var mm := _new_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	tm.begin_first_turn()
	for i in 16:
		_check(tm.end_turn(), "turn flow continues at end_turn %d" % i)
	_check(tm.active_player_index == 0 and tm.turn_index == 17, "after 16 turns player 0 starts turn 17")
	_check(mm.turn_counts[0] == 8 and mm.turn_counts[1] == 8, "8 turns counted per player")
	_check(mm.players[0].hp == 20 and mm.players[1].hp == 20, "no pressure damage through turn 8")
	_check(tm.end_turn(), "player 0's 9th turn ends")
	_check(mm.players[0].hp == 19, "pressure hits on the 9th turn")
	_check(mm.players[1].hp == 20, "opponent still undamaged")
	# Run to the turn limit: 24 full turns in total.
	for i in 7:
		_check(tm.end_turn(), "turn flow continues to the limit %d" % i)
	# 1 + 7 = 8 end turns after the 16: player 0 has 12, player 1 has 12 -> tie -> sudden death.
	_check(mm.sudden_death and mm.round_active, "equal hp at the turn limit enters Sudden Death")
	_check(tm.phase == TurnManager.TurnPhase.MAIN and tm.active_player_index == 0, "turn keeps going in Sudden Death")
	_check(mm.players[0].hp == 10 and mm.players[1].hp == 10, "both took 10 pressure damage in total")
	_check(tm.end_turn(), "turn flow continues in Sudden Death")
	_check(mm.players[0].hp == 10 and mm.players[1].hp == 10, "no pressure damage in Sudden Death")
	_check(tm.active_player_index == 1 and tm.turn_index == 26, "next player goes in Sudden Death")

func _test_ui_smoke() -> void:
	GameSession.clear()
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	_check(packed != null, "BattleScreen.tscn should load")
	if packed == null:
		return
	var screen: Control = packed.instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	_check(mm != null and mm.round_active, "battle screen starts a round")
	_check(tm != null and tm.phase == TurnManager.TurnPhase.MAIN, "first turn is in MAIN phase")
	var active_hud: PlayerHud = screen.get_node("%ActiveHud")
	var opponent_hud: PlayerHud = screen.get_node("%OpponentHud")
	var phase_label: Label = screen.get_node("%PhaseLabel")
	var end_button: Button = screen.get_node("%EndTurnButton")
	var turn_label: Label = screen.get_node("%TurnLabel")
	var round_label: Label = screen.get_node("%RoundLabel")
	_check("فاز اصلی" in phase_label.text, "phase label shows MAIN")
	_check("نوبت ۱" in turn_label.text, "turn label shows turn 1")
	_check("راند ۱" in round_label.text, "round label shows round 1")
	var active_ammo: Label = active_hud.get_node("%AmmoLabel")
	var opponent_ammo: Label = opponent_hud.get_node("%AmmoLabel")
	_check(active_ammo.visible and not opponent_ammo.visible, "ammo is visible only for the owner")
	var active_name: Label = active_hud.get_node("%NameLabel")
	var opponent_name: Label = opponent_hud.get_node("%NameLabel")
	_check("بازیکن ۱" in active_name.text and "بازیکن ۲" in opponent_name.text, "HUDs show active player and opponent")
	var energy_label: Label = active_hud.get_node("%EnergyLabel")
	_check("۳ از ۳" in energy_label.text, "energy HUD shows 3 of 3")
	var hand_label: Label = active_hud.get_node("%HandLabel")
	_check("۶" in hand_label.text, "hand HUD shows 6 cards")
	var hp_label: Label = active_hud.get_node("%HpLabel")
	# A random environment event may damage both players at round start (phase 9).
	_check(("%s از ۲۰" % UiTheme.fa_number(mm.players[0].hp)) in hp_label.text, "hp HUD shows the real hp")
	_check(not end_button.disabled, "end turn button is enabled in MAIN")

	end_button.pressed.emit()
	await process_frame
	_check(tm.active_player_index == 1 and tm.turn_index == 2, "end turn button passes the turn")
	_check("نوبت ۲" in turn_label.text, "turn label shows turn 2")
	_check("بازیکن ۲" in active_name.text and "بازیکن ۱" in opponent_name.text, "HUDs swap players")
	_check(active_ammo.visible and not opponent_ammo.visible, "ammo stays hidden for the opponent after swap")
	_check("۳ از ۳" in energy_label.text, "player 2 starts with 3 energy")
	_check(not end_button.disabled, "end turn button is enabled again in MAIN")
	screen.queue_free()
	await process_frame

	# Draft hand-off through GameSession.
	var pool := _pool_ids()
	GameSession.set_decks_from_draft([pool.slice(0, 30), pool.slice(30, 60)])
	_check(GameSession.has_decks(), "game session stores draft decks")
	var screen2: Control = packed.instantiate()
	screen2.theme = UiTheme.build()
	root.add_child(screen2)
	await process_frame
	var mm2: MatchManager = screen2.match_manager
	_check(mm2 != null and mm2.master_decks.size() == 2, "battle screen loads decks from the session")
	if mm2 != null and mm2.master_decks.size() == 2:
		_check(mm2.master_decks[0].size() == 30 and mm2.master_decks[1].size() == 30, "session decks are used")
		var loaded_ids: Array = mm2.master_decks[0].map(func(card: CardData) -> String: return card.id)
		_check(loaded_ids == pool.slice(0, 30), "deck cards match the draft result")
	screen2.queue_free()
	await process_frame
	GameSession.clear()
