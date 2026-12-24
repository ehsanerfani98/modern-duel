extends SceneTree
## Phase 2 check: PlayerState, DeckManager and MatchManager.
## Run: godot --headless --path . --script tests/test_phase2_core.gd

var _failures := 0
var _logger: Node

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

func _sorted_ids(cards: Array) -> Array:
	var ids: Array = []
	for card in cards:
		ids.append(card.id)
	ids.sort()
	return ids

func _make_match(first_starter: int = 0) -> MatchManager:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(1234)
	_check(mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)]), "set_decks should accept two 30-card decks")
	mm.set_first_starter(first_starter)
	return mm

func _initialize() -> void:
	_logger = root.get_node_or_null("BattleLogManager")
	_check(_logger != null, "BattleLogManager autoload should exist")
	if _logger == null:
		print("PHASE2 CHECK: FAIL(no logger)")
		quit(1)
		return
	_logger.clear()
	_test_player_state()
	_test_deck_manager()
	_test_match_basics()
	_test_round_and_match_win()
	_test_three_rounds_and_reasons()
	_test_time_limit_and_sudden_death()
	_test_logs()
	print("PHASE2 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_player_state() -> void:
	var p := PlayerState.new("player_0", "تست")
	_check(p.hp == 20 and p.max_hp == 20, "initial hp should be 20")
	_check(p.energy == 0, "initial energy should be 0")
	_check(p.ammo == 3 and p.magazine_capacity == 3, "initial magazine should be 3")
	_check(p.weapon_state == PlayerState.WeaponState.HEALTHY, "weapon starts healthy")

	p.refill_energy()
	_check(p.energy == 3, "refill_energy should set 3")
	_check(p.can_afford(2) and not p.can_afford(4) and not p.can_afford(-1), "can_afford edge cases")
	_check(p.spend_energy(2) and p.energy == 1, "spend 2 leaves 1")
	_check(not p.spend_energy(5) and p.energy == 1, "overspend is rejected")
	p.refill_energy()
	_check(p.energy == 3, "energy does not carry over: refill sets 3 again")

	var cards := CardDB.all()
	for i in 8:
		_check(p.add_to_hand(cards[i]), "add_to_hand %d should pass" % i)
	_check(p.is_hand_full() and p.hand.size() == 8, "hand limit is 8")
	_check(not p.add_to_hand(cards[8]) and p.hand.size() == 8, "9th card is rejected")

	p.shield = 3
	_check(p.take_damage(5) == 2 and p.hp == 18 and p.shield == 0, "shield absorbs damage first")
	_check(p.take_damage(100) == 18 and p.hp == 0 and p.is_defeated(), "damage clamps at 0")

	p.reset_for_round()
	_check(p.hp == 20 and p.hand.is_empty() and p.shield == 0, "reset_for_round restores state")
	p.hp = 18
	_check(p.heal(5) == 2 and p.hp == 20, "heal caps at max hp")
	p.healing_enabled = false
	p.hp = 10
	_check(p.heal(5) == 0 and p.hp == 10, "heal is disabled in sudden death")

	p.add_status("marked", 2)
	_check(p.has_status("marked") and p.is_vulnerable() and p.status_turns("marked") == 2, "marked makes target vulnerable")
	p.add_status("stunned", 1)
	_check(not p.can_react(), "stunned blocks reactions")
	p.remove_status("stunned")
	_check(p.can_react(), "reaction available again")
	p.add_status("marked", 1)
	_check(p.status_turns("marked") == 2, "status keeps the longer duration")

	p.weapon_state = PlayerState.WeaponState.TAMPERED
	p.ammo = 0
	var pub := p.get_public_view()
	_check(pub.has("hp") and pub.has("energy") and pub.has("hand_count") and pub.has("weapon_state"), "public view fields")
	_check(not pub.has("ammo") and not pub.has("hand"), "public view must not leak ammo or hand cards")
	var own := p.get_owner_view()
	_check(own.has("ammo") and own.has("hand") and own["ammo"] == 0, "owner view has ammo and hand")
	p.reset_for_round()
	_check(p.weapon_state == PlayerState.WeaponState.HEALTHY and p.ammo == 3, "round reset restores weapon and ammo")

func _test_deck_manager() -> void:
	var ids := _pool_ids().slice(0, 30)
	var master := DeckManager.build_master_deck(ids)
	_check(master.size() == 30, "build_master_deck size 30")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var p := PlayerState.new("player_0")
	DeckManager.start_round(p, master, rng)
	_check(p.hand.size() == 5, "opening hand is 5")
	_check(p.deck_pile.size() == 25, "draw pile has 25")
	_check(p.discard_pile.is_empty(), "discard starts empty")
	var combined := _sorted_ids(p.hand + p.deck_pile)
	_check(combined == _sorted_ids(master), "shuffle keeps all 30 cards")

	var drawn := DeckManager.draw_cards(p, 10, rng)
	_check(drawn.size() == 3 and p.hand.size() == 8, "draw stops at hand limit 8")
	_check(p.deck_pile.size() == 22, "deck pile untouched by rejected draws")
	_check(DeckManager.draw_card(p, rng) == null and p.deck_pile.size() == 22, "draw_card returns null on full hand")

	var discarded: CardData = p.hand[0]
	_check(DeckManager.discard_from_hand(p, discarded), "discard_from_hand works")
	_check(p.hand.size() == 7 and p.discard_pile.size() == 1, "card moved to discard pile")
	var ghost := CardData.new()
	ghost.id = "ghost_card"
	_check(not DeckManager.discard_from_hand(p, ghost), "cannot discard a card not in hand")

	var random_card := DeckManager.discard_random(p, rng)
	_check(random_card != null and p.hand.size() == 6 and p.discard_pile.size() == 2, "discard_random moves one card")

	var p2 := PlayerState.new("player_1")
	p2.discard_pile.assign(master.slice(0, 3))
	_check(p2.hand.is_empty() and p2.deck_pile.is_empty(), "p2 starts empty")
	var reshuffled := DeckManager.draw_card(p2, rng)
	_check(reshuffled != null and p2.hand.size() == 1 and p2.deck_pile.size() == 2 and p2.discard_pile.is_empty(), "empty deck reshuffles discard pile")

	var p3 := PlayerState.new("player_2")
	_check(DeckManager.draw_card(p3, rng) == null, "no card available returns null")

func _test_match_basics() -> void:
	_logger.clear()
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(7)
	_check(mm.players.size() == 2, "two players created")
	_check(mm.players[0].hp == 20 and mm.players[1].hp == 20, "both players start at 20 hp")
	_check(not mm.begin_round(), "cannot start a round before decks are set")
	_check(not mm.set_decks([pool.slice(0, 30)]), "wrong deck count rejected")
	_check(not mm.set_decks([pool.slice(0, 29), pool.slice(30, 60)]), "deck with 29 cards rejected")
	_check(mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)]), "valid decks accepted")
	_check(mm.phase == MatchManager.Phase.EVENT_SELECT, "phase after draft is EVENT_SELECT")
	_check(mm.starting_player_for_round(1) == 0 and mm.starting_player_for_round(2) == 1 and mm.starting_player_for_round(3) == 0, "starter alternates with first starter 0")
	mm.set_first_starter(1)
	_check(mm.starting_player_for_round(1) == 1 and mm.starting_player_for_round(2) == 0, "starter alternates with first starter 1")
	mm.set_first_starter(0)

	var round_started_events: Array = []
	var phase_log: Array = []
	mm.round_started.connect(func(n: int, s: int) -> void: round_started_events.append([n, s]))
	mm.phase_changed.connect(func(ph: MatchManager.Phase) -> void: phase_log.append(ph))
	_check(mm.begin_round(), "round 1 starts")
	_check(round_started_events == [[1, 0]], "round_started signal emitted")
	_check(phase_log.has(MatchManager.Phase.ROUND_START) and phase_log.has(MatchManager.Phase.BATTLE), "phase signals emitted")
	_check(mm.round_number == 1 and mm.starting_player_index == 0, "round 1 starts with player 0")
	_check(mm.round_active and mm.phase == MatchManager.Phase.BATTLE, "battle phase active")
	for i in 2:
		_check(mm.players[i].hand.size() == 5 and mm.players[i].deck_pile.size() == 25 and mm.players[i].hp == 20, "player %d reset for round" % i)

func _test_round_and_match_win() -> void:
	var mm := _make_match(0)
	_check(mm.begin_round(), "round 1 starts")
	var master0_ids := _sorted_ids(mm.master_decks[0])

	# Turn counting and pressure damage.
	_check(not mm.complete_turn(0) and mm.turn_counts[0] == 1, "turn counter increments")
	for t in 7:
		mm.complete_turn(0)
	_check(mm.turn_counts[0] == 8 and mm.players[0].hp == 20, "no pressure damage through turn 8")
	mm.complete_turn(0)
	_check(mm.players[0].hp == 19, "turn 9 takes 1 pressure damage")
	mm.complete_turn(0)
	_check(mm.players[0].hp == 17, "turn 10 takes 2 pressure damage")
	_check(MatchManager.pressure_damage_for(8) == 0 and MatchManager.pressure_damage_for(12) == 4, "pressure formula")

	# Fresh match for the win flow.
	_logger.clear()
	mm = _make_match(0)
	var round_ended_events: Array = []
	var match_ended_events: Array = []
	mm.round_ended.connect(func(r: int, w: String, reason: MatchManager.RoundEndReason) -> void: round_ended_events.append([r, w, reason]))
	mm.match_ended.connect(func(w: String) -> void: match_ended_events.append(w))
	mm.begin_round()
	master0_ids = _sorted_ids(mm.master_decks[0])

	mm.players[1].take_damage(20)
	_check(mm.players[1].is_defeated(), "player 1 defeated")
	_check(mm.check_round_end(), "round ends on hp zero")
	_check(mm.last_round_winner_id == "player_0" and mm.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "player 0 wins by hp zero")
	_check(mm.players[0].rounds_won == 1 and mm.phase == MatchManager.Phase.ROUND_END, "one round win, ROUND_END phase")
	_check(round_ended_events.size() == 1 and round_ended_events[0][0] == 1, "round_ended emitted for round 1")
	_check(not mm.round_active and mm.can_start_next_round(), "can start next round")
	_check(not mm.complete_turn(0), "complete_turn ignored after round end")

	_check(mm.start_next_round(), "round 2 starts")
	_check(mm.round_number == 2 and mm.starting_player_index == 1, "round 2 starter alternates to player 1")
	_check(mm.turn_counts[0] == 0 and mm.turn_counts[1] == 0, "turn counts reset")
	for i in 2:
		_check(mm.players[i].hp == 20 and mm.players[i].hand.size() == 5 and mm.players[i].deck_pile.size() == 25, "player %d reset in round 2" % i)
	_check(_sorted_ids(mm.players[0].hand + mm.players[0].deck_pile) == master0_ids, "deck stays fixed for all rounds")
	_check(mm.master_decks[0].size() == 30 and mm.master_decks[1].size() == 30, "master decks stay fixed")

	mm.players[1].take_damage(20)
	_check(mm.check_round_end(), "round 2 ends")
	_check(mm.players[0].rounds_won == 2 and mm.match_winner_id == "player_0", "two wins declare match winner")
	_check(mm.phase == MatchManager.Phase.MATCH_END and match_ended_events == ["player_0"], "MATCH_END phase and signal")
	_check(not mm.can_start_next_round() and not mm.begin_round() and not mm.start_next_round(), "no rounds after match end")

func _test_three_rounds_and_reasons() -> void:
	var mm := _make_match(0)
	mm.begin_round()
	_check(not mm.on_execution(0), "execution needs a vulnerable target")
	_check(mm.round_active, "round stays active after rejected execution")
	mm.players[1].add_status("marked", 2)
	_check(mm.on_execution(0), "execution works on a vulnerable target")
	_check(mm.last_round_winner_id == "player_0" and mm.last_round_reason == MatchManager.RoundEndReason.EXECUTION, "execution ends round with EXECUTION reason")
	_check(mm.players[1].hp == 0, "execution removes the target")
	_check(mm.phase == MatchManager.Phase.ROUND_END and not mm.check_round_end(), "round inactive after execution")

	_check(mm.begin_round(), "round 2 starts")
	_check(mm.round_number == 2 and mm.starting_player_index == 1, "round 2 starter is player 1")
	_check(mm.surrender(0), "player 0 surrenders")
	_check(mm.last_round_winner_id == "player_1" and mm.last_round_reason == MatchManager.RoundEndReason.SURRENDER, "surrender gives round to opponent")
	_check(mm.players[0].rounds_won == 1 and mm.players[1].rounds_won == 1, "rounds won are 1-1")

	_check(mm.begin_round(), "round 3 starts")
	_check(mm.round_number == 3 and mm.starting_player_index == 0, "round 3 starter is player 0 again")
	mm.players[1].take_damage(20)
	_check(mm.check_round_end(), "round 3 ends")
	_check(mm.match_winner_id == "player_0" and mm.players[0].rounds_won == 2, "match winner after 3 rounds")
	_check(mm.phase == MatchManager.Phase.MATCH_END, "match ends after 3 rounds")
	_check(mm.round_number == 3, "no fourth round")

func _test_time_limit_and_sudden_death() -> void:
	# Tie at the turn limit: enter Sudden Death.
	var mm := _make_match(0)
	mm.begin_round()
	for t in 12:
		mm.complete_turn(0)
	_check(mm.players[0].hp == 10 and mm.players[1].hp == 20, "pressure after player 0's 12th turn")
	_check(mm.round_active and not mm.sudden_death, "not both at limit yet")
	for t in 11:
		mm.complete_turn(1)
	_check(mm.players[1].hp == 14 and mm.round_active and not mm.sudden_death, "player 1 at 11 turns")
	mm.complete_turn(1)
	_check(mm.players[1].hp == 10, "pressure after player 1's 12th turn")
	_check(mm.sudden_death and mm.round_active and mm.phase == MatchManager.Phase.BATTLE, "equal hp enters Sudden Death")
	_check(not mm.players[0].healing_enabled and not mm.players[1].healing_enabled, "healing disabled in Sudden Death")
	var hp_before: int = mm.players[0].hp
	mm.players[0].hp = 5
	_check(mm.players[0].heal(3) == 0 and mm.players[0].hp == 5, "heal blocked in Sudden Death")
	mm.players[0].hp = hp_before
	mm.complete_turn(0)
	_check(mm.players[0].hp == 10 and mm.round_active, "no pressure or time limit inside Sudden Death")
	_check(mm.players[0].can_react(), "normal turn still available")
	mm.players[1].take_damage(20)
	_check(mm.check_round_end(), "first elimination ends Sudden Death")
	_check(mm.last_round_winner_id == "player_0" and mm.players[0].rounds_won == 1, "first to eliminate wins the round")
	_check(mm.begin_round() and not mm.sudden_death and mm.players[0].healing_enabled, "next round resets Sudden Death")

	# Unequal hp at the turn limit: higher hp wins.
	mm = _make_match(0)
	mm.begin_round()
	mm.players[0].take_damage(3)
	for t in 12:
		mm.complete_turn(0)
		mm.complete_turn(1)
	_check(mm.last_round_winner_id == "player_1" and mm.last_round_reason == MatchManager.RoundEndReason.TIME_LIMIT, "higher hp wins at time limit")
	_check(mm.players[0].hp == 7 and mm.players[1].hp == 10, "hp after pressure at limit")
	_check(mm.phase == MatchManager.Phase.ROUND_END and not mm.round_active, "time limit ends round")

func _test_logs() -> void:
	var entries: Array = _logger.get_public_entries()
	var types := {}
	for entry in entries:
		types[entry["type"]] = true
		_check(entry["round"] >= 1, "log entry has round tag")
	_check(types.has("round_start") and types.has("round_end") and types.has("match_end") and types.has("pressure") and types.has("sudden_death"), "battle log records match events")
	var all_entries: Array = _logger.get_entries(true)
	for entry in all_entries:
		if entry["hidden"]:
			_check(false, "phase 2 should not write hidden entries in public testing")
