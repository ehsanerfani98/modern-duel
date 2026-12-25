extends SceneTree
## Phase 12 checks: turn limit / pressure / Sudden Death, UI surrender and the
## final result screen with its "مسابقه جدید" flow.
## Run: godot --headless --path . --script tests/test_phase12_endgame.gd

var _failures := 0
var _logger: Node

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	_logger = root.get_node_or_null("BattleLogManager")
	_test_pressure_schedule_and_lethal_pressure()
	_test_time_limit_unequal_hp()
	_test_tie_sudden_death_and_healing_block()
	_test_sudden_death_stall_never_loops_forever_seed_9039()
	await _test_pressure_ui_states()
	await _test_surrender_rounds_and_result_flow()
	await _test_surrender_in_ai_mode()
	await _test_result_screen_ai_mode_and_new_match()
	print("PHASE12 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

# ---------------- Helpers ----------------

func _pool_ids() -> Array:
	var ids: Array = []
	for card in CardDB.all():
		for copy in card.max_copies:
			ids.append(card.id)
	return ids

func _new_match(seed_value: int) -> MatchManager:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(seed_value, ["بازیکن ۱", "بازیکن ۲"])
	mm.set_first_starter(0)
	_check(mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)]), "fixture decks are accepted")
	_check(mm.begin_round(), "fixture round starts")
	return mm

func _set_hand(player: PlayerState, card_ids: Array) -> void:
	player.hand.clear()
	for raw_id in card_ids:
		player.hand.append(CardDB.get_by_id(str(raw_id)))

# ---------------- Core: pressure and turn limit ----------------

func _test_pressure_schedule_and_lethal_pressure() -> void:
	_logger.clear()
	var mm := _new_match(1201)
	for i in 8:
		_check(not mm.complete_turn(0), "no round end through turn %d" % (i + 1))
	_check(mm.turn_counts[0] == 8 and mm.players[0].hp == 20, "no pressure damage through the eighth completed turn")
	_check(mm.is_pressure_active_for(0) and not mm.is_pressure_active_for(1), "pressure becomes active after the eighth turn for that player only")
	var expected_damage := [1, 2, 3, 4]
	for i in 4:
		var ended := mm.complete_turn(0)
		_check(not ended, "pressure alone does not end the round while hp remains (%d)" % (i + 9))
		_check(mm.players[0].hp == 20 - [1, 3, 6, 10][i], "turn %d pressure damage is cumulative and progressive" % (i + 9))
	_check(mm.turn_counts[0] == 12, "twelfth completed turn is counted")
	_check(mm.round_active and not mm.sudden_death, "one player at 12 turns does not end or tie the round alone")
	var pressure_entries: Array = []
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "pressure":
			pressure_entries.append(int(entry.get("data", {}).get("damage", 0)))
	_check(pressure_entries == expected_damage, "pressure log records exactly 1, 2, 3, 4 damage on turns 9..12")

	# Pressure can itself eliminate a player and end the round.
	_logger.clear()
	var fragile := _new_match(1204)
	fragile.players[0].hp = 1
	var ended_early := false
	for i in 8:
		ended_early = fragile.complete_turn(0)
		_check(not ended_early, "no pressure elimination through turn %d at 1 hp" % (i + 1))
	_check(fragile.players[0].hp == 1, "no pressure damage through turn 8 keeps hp at 1")
	ended_early = fragile.complete_turn(0)
	_check(ended_early and not fragile.round_active, "1 pressure damage on turn 9 eliminates a 1-hp player")
	_check(fragile.players[0].hp == 0 and fragile.last_round_winner_id == "player_1", "pressure elimination awards the round to the opponent")
	_check(fragile.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "pressure elimination uses HP_ZERO reason")

func _test_time_limit_unequal_hp() -> void:
	_logger.clear()
	var mm := _new_match(1202)
	mm.players[0].take_damage(3)
	for i in 11:
		_check(not mm.complete_turn(0), "player 0 below the turn limit (%d)" % (i + 1))
		_check(not mm.complete_turn(1), "player 1 below the turn limit (%d)" % (i + 1))
	_check(mm.turn_counts[0] == 11 and mm.turn_counts[1] == 11, "both players have completed 11 turns")
	_check(mm.players[0].hp == 11 and mm.players[1].hp == 14, "progressive pressure totals 1+2+3=6 by turn 11")
	_check(mm.round_active and not mm.sudden_death, "round continues before both players reach 12")
	_check(not mm.complete_turn(0), "player 0's twelfth turn alone does not end the round")
	_check(mm.players[0].hp == 7 and mm.turn_counts[0] == 12, "turn 12 adds 4 pressure damage to player 0")
	_check(mm.round_active and not mm.sudden_death, "one player at limit with unequal hp does not start Sudden Death")
	var ended := mm.complete_turn(1)
	_check(ended and not mm.round_active, "both players at 12 turns ends the round at the time limit")
	_check(mm.players[1].hp == 10 and mm.players[0].hp == 7, "pressure totals 10 by the end of turn 12 each")
	_check(mm.last_round_winner_id == "player_1", "at the turn limit the player with more HP wins")
	_check(mm.last_round_reason == MatchManager.RoundEndReason.TIME_LIMIT, "round end reason is TIME_LIMIT")
	_check(mm.players[1].rounds_won == 1 and mm.players[0].rounds_won == 0, "time-limit win awards exactly one round")
	_check(not mm.sudden_death and mm.phase == MatchManager.Phase.ROUND_END, "unequal hp never enters Sudden Death")
	_check(mm.can_start_next_round(), "next round can start after a time-limit result")
	var limit_entries := 0
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "round_end":
			limit_entries += 1
			_check(int(entry.get("data", {}).get("reason", -1)) == MatchManager.RoundEndReason.TIME_LIMIT, "public round_end log carries TIME_LIMIT")
			_check(str(entry.get("data", {}).get("winner", "")) == "player_1", "public round_end log names the higher-HP winner")
	_check(limit_entries == 1, "time-limit end writes one round_end entry")

func _test_tie_sudden_death_and_healing_block() -> void:
	_logger.clear()
	var mm := _new_match(1203)
	var tm := TurnManager.new()
	var cr := CombatResolver.new()
	tm.attach(mm)
	cr.attach(mm, tm)
	_check(tm.begin_first_turn(), "turn manager starts the fixture round")
	for i in 24:
		_check(tm.end_turn(), "normal turn flow continues through completed turn %d" % (i + 1))
	_check(mm.sudden_death and mm.round_active, "equal 10 HP at the turn limit enters Sudden Death while the round stays active")
	_check(mm.players[0].hp == 10 and mm.players[1].hp == 10, "both players took 10 pressure damage before Sudden Death")
	_check(not mm.players[0].healing_enabled and not mm.players[1].healing_enabled, "healing is disabled for both players in Sudden Death")
	_check(tm.phase == TurnManager.TurnPhase.MAIN and tm.active_player_index == 0, "Sudden Death continues with a normal Main turn")
	var pressure_count_before := 0
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "pressure":
			pressure_count_before += 1
	_check(tm.end_turn(), "turning over in Sudden Death is allowed")
	_check(tm.phase == TurnManager.TurnPhase.MAIN and tm.active_player_index == 1, "the other player gets their normal next turn in Sudden Death")
	_check(mm.players[0].hp == 10 and mm.players[1].hp == 10, "no additional pressure damage inside Sudden Death")
	var pressure_count_after := 0
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "pressure":
			pressure_count_after += 1
	_check(pressure_count_after == pressure_count_before, "Sudden Death turns do not log extra pressure")
	var sd_entries := 0
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "sudden_death":
			sd_entries += 1
	_check(sd_entries == 1, "Sudden Death start is recorded once in the public log")

	# A real healing card spends its energy but restores no HP in Sudden Death.
	var healer: PlayerState = mm.players[1]
	healer.hp = 5
	healer.energy = 3
	_set_hand(healer, ["first_aid"])
	var heal_play := cr.play_card(1, CardDB.get_by_id("first_aid"))
	_check(bool(heal_play.get("ok", false)), "first_aid is still playable in Sudden Death")
	_check(healer.hp == 5, "first_aid cannot restore HP while healing is disabled")
	_check(healer.energy == 2, "blocked healing still spends the card energy")
	var heal_results: Array = heal_play.get("effect_results", [])
	var zero_heal_recorded := false
	for effect in heal_results:
		if str(effect.get("op", "")) == "heal" and int(effect.get("amount", -1)) == 0:
			zero_heal_recorded = true
	_check(zero_heal_recorded, "resolver reports zero healing in Sudden Death")

	# First elimination wins, regardless of the remaining HP difference.
	mm.players[0].take_damage(20)
	_check(mm.check_round_end(), "first elimination ends the Sudden Death round")
	_check(mm.last_round_winner_id == "player_1" and mm.players[1].rounds_won == 1, "the first player to eliminate the opponent wins the round")
	_check(mm.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "Sudden Death elimination uses the normal HP_ZERO reason")
	_check(not mm.round_active and mm.phase == MatchManager.Phase.ROUND_END, "Sudden Death ends the round on first elimination")
	_check(mm.begin_round(), "next round can begin after a Sudden Death result")
	_check(not mm.sudden_death and mm.players[0].healing_enabled and mm.players[1].healing_enabled, "next round resets Sudden Death and re-enables healing")

func _test_sudden_death_stall_never_loops_forever_seed_9039() -> void:
	# Regression: Seed=9039 with both hands full of cards the AI will not play
	# locked the Sudden Death round forever. Exhaustion must end it.
	var mm := _new_match(9039)
	var tm := TurnManager.new()
	var cr := CombatResolver.new()
	tm.attach(mm)
	cr.attach(mm, tm)
	_check(tm.begin_first_turn(), "Seed=9039 fixture starts its first turn")
	for i in 24:
		_check(tm.end_turn(), "Seed=9039 turn %d completes" % (i + 1))
	_check(mm.sudden_death and mm.round_active, "Seed=9039 fixture reaches Sudden Death")
	_check(tm.active_player_index == 0 and tm.phase == TurnManager.TurnPhase.MAIN, "Seed=9039 Sudden Death starts a normal Main turn")
	var dead_hands := [
		["aimed_shot", "dodge", "weapon_repair", "aimed_shot", "first_aid", "first_aid", "redirect_target", "weapon_repair"],
		["execution", "aimed_shot", "weapon_repair", "reload", "counterattack", "dodge", "weapon_repair", "aimed_shot"],
	]
	for p in 2:
		var player: PlayerState = mm.players[p]
		_set_hand(player, dead_hands[p])
		player.hp = 6
		player.energy = 3
		player.ammo = PlayerState.MAGAZINE_CAPACITY
		player.weapon_state = PlayerState.WeaponState.HEALTHY
		player.statuses.clear()
		player.shield = 0
		player.deck_pile.clear()
		player.discard_pile.clear()
		var deck_count := 2 if p == 0 else 8
		var discard_count := 20 if p == 0 else 14
		for j in deck_count:
			player.deck_pile.append(CardDB.get_by_id("dodge"))
		for j in discard_count:
			player.discard_pile.append(CardDB.get_by_id("dodge"))
	var ais: Array[SimpleAI] = [SimpleAI.new(0), SimpleAI.new(1)]
	for p in 2:
		ais[p].setup(p, mm, tm, cr)
	var guard := 0
	while mm.round_active and guard < 100:
		guard += 1
		var active := tm.active_player_index
		_check(active >= 0 and active < 2, "Seed=9039 turn %d has a valid active player" % guard)
		if active < 0 or active >= 2:
			break
		_check(str(ais[active].choose_action().get("type", "")) == "end_turn", "Seed=9039 active AI only ends its dead turn (step %d)" % guard)
		if not tm.end_turn():
			break
	_check(not mm.round_active, "Seed=9039 Sudden Death stall ends the round")
	_check(guard < 100, "Seed=9039 round ends in a bounded number of turns (turns=%d)" % guard)
	_check(mm.last_round_winner_id != "", "Seed=9039 stall still produces a round winner")
	_check(mm.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "Seed=9039 exhaustion ends Sudden Death by HP_ZERO")
	_check(mm.phase == MatchManager.Phase.ROUND_END, "Seed=9039 stalled round reaches ROUND_END")

# ---------------- UI: pressure warning and sudden-death indicator ----------------

func _test_pressure_ui_states() -> void:
	GameSession.clear()
	GameSession.match_seed = 990012
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	_check(packed != null, "BattleScreen loads for phase 12")
	if packed == null:
		return
	var screen: Control = packed.instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	var pressure_label: Label = screen.get_node("%PressureLabel")
	_check(pressure_label != null, "battle UI has a turn-limit/pressure label")
	_check("محدودیت زمانی" in pressure_label.text, "time-limit status is visible during the battle")
	_check("فشار محیطی از نوبت نهم" in pressure_label.text, "before pressure UI explains it starts on turn 9")
	_check("۰ از ۱۲" in pressure_label.text, "turn counts start at 0 of 12")
	mm.turn_counts[0] = 8
	mm.turn_counts[1] = 8
	screen._refresh()
	await process_frame
	_check("فشار محیطی فعال است" in pressure_label.text, "UI marks pressure active after the eighth turn")
	_check("۸ از ۱۲" in pressure_label.text, "UI shows eight completed turns for each player")
	var hp_before := mm.players[0].hp
	tm.end_turn()
	await process_frame
	_check(mm.turn_counts[0] == 9 and mm.players[0].hp == hp_before - 1, "real turn-nine end applies one pressure damage in the UI flow")
	_check("فشار محیطی فعال است" in pressure_label.text and "پایان این نوبت" in pressure_label.text, "UI shows active pressure and the next damage amount")
	mm.turn_counts[0] = 12
	mm.turn_counts[1] = 12
	mm.players[0].hp = 10
	mm.players[1].hp = 10
	mm._enter_sudden_death()
	screen._refresh()
	await process_frame
	_check("Sudden Death" in pressure_label.text, "UI shows the Sudden Death state")
	_check("بازیابی جان غیرفعال" in pressure_label.text, "UI explains healing is disabled in Sudden Death")
	_check(not mm.players[0].healing_enabled and not mm.players[1].healing_enabled, "UI state reflects disabled healing")
	screen.queue_free()
	await process_frame
	GameSession.clear()

# ---------------- UI: surrender and final result ----------------

func _test_surrender_rounds_and_result_flow() -> void:
	GameSession.clear()
	GameSession.match_seed = 121212
	_logger.clear()
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	_check(packed != null, "BattleScreen loads for surrender flow")
	if packed == null:
		return
	var screen: Control = packed.instantiate()
	screen.theme = UiTheme.build()
	var navigated: Array[String] = []
	screen.navigate_requested.connect(func(screen_id: String) -> void: navigated.append(screen_id))
	root.add_child(screen)
	await process_frame
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	var surrender_button: Button = screen.get_node("%SurrenderButton")
	var next_button: Button = screen.get_node("%NextRoundButton")
	_check(surrender_button != null, "battle UI has a Surrender button")
	_check(surrender_button.text == "تسلیم", "surrender button has the expected label")
	_check(not surrender_button.disabled, "surrender is enabled during the active Main phase")

	# Round 1: active player 0 surrenders, player 1 gets one round win.
	surrender_button.pressed.emit()
	await process_frame
	_check(not mm.round_active and mm.phase == MatchManager.Phase.ROUND_END, "surrender ends round 1 without ending the whole match yet")
	_check(mm.last_round_winner_id == "player_1" and mm.last_round_reason == MatchManager.RoundEndReason.SURRENDER, "round 1 goes to the opponent with SURRENDER reason")
	_check(mm.players[1].rounds_won == 1 and mm.players[0].rounds_won == 0, "surrender awards one round win to the opponent")
	_check(tm.phase == TurnManager.TurnPhase.IDLE and tm.active_player_index == -1, "turn manager is idle after the surrendered round")
	_check(surrender_button.disabled, "surrender is disabled while no round is active")
	_check(next_button.visible, "next-round button appears after an intermediate surrender")
	_check(mm.match_winner_id == "" and navigated.is_empty(), "no final result screen while the match is unfinished")
	_check(not GameSession.has_match_result(), "no final result is stored for an unfinished match")

	# Round 2: active player 1 surrenders back, giving player 0 their first win.
	next_button.pressed.emit()
	await process_frame
	_check(mm.round_number == 2 and mm.round_active and mm.phase == MatchManager.Phase.BATTLE, "next round starts after surrender")
	_check(tm.active_player_index == 1 and tm.phase == TurnManager.TurnPhase.MAIN, "round 2 starts with the other player in Main")
	_check(not surrender_button.disabled, "surrender is enabled again after the round reset")
	surrender_button.pressed.emit()
	await process_frame
	_check(mm.last_round_winner_id == "player_0" and mm.last_round_reason == MatchManager.RoundEndReason.SURRENDER, "active player 1's surrender gives round 2 to player 0")
	_check(mm.players[0].rounds_won == 1 and mm.players[1].rounds_won == 1, "round wins are tied 1-1 after round 2 surrender")
	_check(mm.match_winner_id == "" and mm.phase == MatchManager.Phase.ROUND_END, "one win each does not end the match")
	_check(next_button.visible, "next-round button is available for the decider")

	# Round 3: player 0 surrenders again, player 1 reaches two wins and wins the match.
	next_button.pressed.emit()
	await process_frame
	_check(mm.round_number == 3 and mm.round_active and tm.active_player_index == 0, "deciding round 3 starts with player 0")
	surrender_button.pressed.emit()
	for i in 3:
		await process_frame
	_check(mm.match_winner_id == "player_1" and mm.phase == MatchManager.Phase.MATCH_END, "second round win by surrender declares player 1 the match winner")
	_check(mm.players[1].rounds_won == 2 and mm.players[0].rounds_won == 1, "final round score is two wins to one")
	_check(mm.last_round_reason == MatchManager.RoundEndReason.SURRENDER, "final round reason remains SURRENDER")
	_check(navigated == ["result"], "battle screen navigates to the result screen once the match ends")
	_check(GameSession.has_match_result(), "final result is stored for the result screen")
	var result := GameSession.match_result
	_check(str(result.get("winner_id", "")) == "player_1", "result data stores the winning player id")
	_check(str(result.get("winner_name", "")) == "بازیکن ۲", "result data stores the winning player's display name")
	_check(int(result.get("winner_index", -1)) == 1, "result data stores the winning seat")
	_check(result.get("rounds_won", []) == [1, 2], "result data stores final round wins")
	_check(int(result.get("rounds_played", 0)) == 3, "result data stores the number of rounds played")
	_check(str(result.get("last_round_reason_label", "")) == "تسلیم", "result data stores the final-round reason label")
	_check(str(result.get("mode", "")) == "local", "result data marks local mode")
	_check(result.get("player_names", []) == ["بازیکن ۱", "بازیکن ۲"], "result data stores both player names")
	var surrender_entries := 0
	for entry in _logger.get_entries():
		if str(entry.get("type", "")) == "round_end" and int(entry.get("data", {}).get("reason", -1)) == MatchManager.RoundEndReason.SURRENDER:
			surrender_entries += 1
	_check(surrender_entries == 3, "all three surrendered rounds are recorded in the public log")
	screen.queue_free()
	await process_frame

	# The actual ResultScreen in the same session announces the winner.
	var result_packed: PackedScene = load("res://scenes/ui/ResultScreen.tscn")
	_check(result_packed != null, "ResultScreen.tscn loads")
	if result_packed == null:
		return
	var result_screen: Control = result_packed.instantiate()
	result_screen.theme = UiTheme.build()
	var result_nav: Array[String] = []
	result_screen.navigate_requested.connect(func(screen_id: String) -> void: result_nav.append(screen_id))
	root.add_child(result_screen)
	await process_frame
	var title_label: Label = result_screen.get_node("%TitleLabel")
	var winner_label: Label = result_screen.get_node("%WinnerLabel")
	var score_label: Label = result_screen.get_node("%ScoreLabel")
	var reason_label: Label = result_screen.get_node("%ReasonLabel")
	var mode_label: Label = result_screen.get_node("%ModeLabel")
	var new_match_button: Button = result_screen.get_node("%NewMatchButton")
	var menu_button: Button = result_screen.get_node("%MenuButton")
	_check("برنده مسابقه" in title_label.text, "result screen title announces the match winner")
	_check(winner_label.text == "بازیکن ۲", "result screen shows the final winner name")
	_check("بازیکن ۱" in score_label.text and "بازیکن ۲" in score_label.text, "result screen includes both players")
	_check("۲ برد راند" in score_label.text and "۱ برد راند" in score_label.text, "result screen shows the final round score in Persian digits")
	_check("راند ۳" in reason_label.text and "تسلیم" in reason_label.text, "result screen explains the deciding round and reason")
	_check("دو بازیکن محلی" in mode_label.text, "result screen shows the local mode")
	_check(new_match_button != null and new_match_button.text == "مسابقه جدید", "result screen offers the exact new-match button label")
	_check(menu_button != null and menu_button.text == "بازگشت به منو", "result screen also offers a return-to-menu button")
	new_match_button.pressed.emit()
	await process_frame
	_check(result_nav == ["draft"], "New Match navigates to a fresh draft")
	_check(not GameSession.has_decks() and not GameSession.has_match_result(), "New Match clears old decks and old result")
	_check(not GameSession.is_ai_mode() and GameSession.match_seed == -1, "New Match keeps local mode and drops test seeds")
	result_screen.queue_free()
	await process_frame
	GameSession.clear()

func _test_result_screen_ai_mode_and_new_match() -> void:
	GameSession.clear()
	GameSession.set_ai_mode(true, 1)
	GameSession.set_decks_from_draft([_pool_ids().slice(0, 30), _pool_ids().slice(30, 60)])
	GameSession.set_match_result({
		"winner_id": "player_1", "winner_name": "هوش مصنوعی", "winner_index": 1,
		"player_names": ["بازیکن ۱", "هوش مصنوعی"], "rounds_won": [0, 2],
		"rounds_played": 2, "last_round_reason": MatchManager.RoundEndReason.TIME_LIMIT,
		"last_round_reason_label": MatchManager.ROUND_END_LABELS[MatchManager.RoundEndReason.TIME_LIMIT],
		"mode": "ai",
	})
	var packed: PackedScene = load("res://scenes/ui/ResultScreen.tscn")
	var result_screen: Control = packed.instantiate()
	result_screen.theme = UiTheme.build()
	var nav: Array[String] = []
	result_screen.navigate_requested.connect(func(screen_id: String) -> void: nav.append(screen_id))
	root.add_child(result_screen)
	await process_frame
	_check((result_screen.get_node("%WinnerLabel") as Label).text == "هوش مصنوعی", "AI-mode result screen can announce AI as winner")
	_check("هوش مصنوعی" in (result_screen.get_node("%ModeLabel") as Label).text, "AI-mode result screen shows versus-AI mode")
	_check("پایان محدودیت زمانی" in (result_screen.get_node("%ReasonLabel") as Label).text, "result screen displays a time-limit deciding reason")
	var new_match_button: Button = result_screen.get_node("%NewMatchButton")
	new_match_button.pressed.emit()
	await process_frame
	_check(nav == ["draft"], "AI-mode New Match navigates to a fresh AI draft")
	_check(GameSession.is_ai_mode() and GameSession.ai_player_index == 1, "New Match preserves the chosen versus-AI mode")
	_check(not GameSession.has_decks() and not GameSession.has_match_result(), "AI New Match clears old decks and result")
	# Main menu return also resets the finished match state.
	result_screen.queue_free()
	await process_frame
	GameSession.clear()
	GameSession.set_match_result({"winner_id": "player_0", "winner_name": "بازیکن ۱"})
	var router: SceneRouter = load("res://scenes/Main.tscn").instantiate()
	root.add_child(router)
	await process_frame
	router.goto("result")
	await process_frame
	_check(router._current_screen != null and router._current_screen.get_node_or_null("%WinnerLabel") != null, "SceneRouter can show the result screen")
	_check((router._current_screen.get_node("%WinnerLabel") as Label).text == "بازیکن ۱", "router-opened result screen renders the stored winner")
	var router_menu: Button = router._current_screen.get_node("%MenuButton")
	router_menu.pressed.emit()
	await process_frame
	_check(router._current_screen != null and router._current_screen.get_node_or_null("%StartButton") != null, "result screen's menu button returns to MainMenu")
	_check(not GameSession.has_match_result(), "leaving to menu clears the finished-match hand-off")
	router.queue_free()
	await process_frame
	GameSession.clear()

func _test_surrender_in_ai_mode() -> void:
	GameSession.clear()
	GameSession.set_ai_mode(true, 1)
	GameSession.match_seed = 565656
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	var screen: Control = packed.instantiate()
	screen.ai_action_delay = 0.5
	screen.theme = UiTheme.build()
	var navigated: Array[String] = []
	screen.navigate_requested.connect(func(screen_id: String) -> void: navigated.append(screen_id))
	root.add_child(screen)
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	var surrender_button: Button = screen.get_node("%SurrenderButton")
	_check(not surrender_button.disabled, "surrender is available to the human on their AI-mode turn")
	# Hand the turn to the AI, then the human chooses to concede before its delayed action fires.
	screen._on_end_turn_pressed()
	_check(tm.active_player_index == 1 and tm.phase == TurnManager.TurnPhase.MAIN and mm.round_active, "AI Main phase is active before human concedes")
	_check(not surrender_button.disabled, "the human may still use Surrender during the AI Main phase")
	surrender_button.pressed.emit()
	await process_frame
	_check(mm.last_round_winner_id == "player_1" and mm.last_round_reason == MatchManager.RoundEndReason.SURRENDER, "human surrender against AI awards the round to the AI seat")
	_check(not mm.round_active and tm.phase == TurnManager.TurnPhase.IDLE, "AI-mode surrender ends the round and closes the turn")
	_check(mm.players[1].rounds_won == 1 and mm.players[0].rounds_won == 0, "AI receives exactly one round win from the human's surrender")
	_check(next_round_button_visible(screen), "AI-mode intermediate surrender offers the next round")
	_check(navigated.is_empty() and not GameSession.has_match_result(), "AI-mode first-round surrender does not jump to the final result")
	screen.queue_free()
	await process_frame
	GameSession.clear()

func next_round_button_visible(screen: Control) -> bool:
	return (screen.get_node("%NextRoundButton") as Button).visible
