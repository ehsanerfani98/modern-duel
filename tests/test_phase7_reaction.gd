extends SceneTree
## Phase 7 check: ReactionManager (window, five reaction cards, limits).
## Run: godot --headless --path . --script tests/test_phase7_reaction.gd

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

func _setup(seed_value: int = 1234) -> Dictionary:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(seed_value)
	mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
	mm.set_first_starter(0)
	mm.begin_round()
	var tm := TurnManager.new()
	tm.attach(mm)
	var cr := CombatResolver.new()
	cr.attach(mm, tm)
	var rm := ReactionManager.new()
	rm.attach(mm, tm, cr)
	tm.begin_first_turn()
	return {"mm": mm, "tm": tm, "cr": cr, "rm": rm, "p0": mm.players[0], "p1": mm.players[1]}

func _hand(player: PlayerState, ids: Array) -> void:
	player.hand.clear()
	for card_id in ids:
		player.hand.append(CardDB.get_by_id(str(card_id)))

func _give(player: PlayerState, card_id: String) -> CardData:
	var card := CardDB.get_by_id(card_id)
	player.hand.append(card)
	return card

func _first_randf(seed_value: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.randf()

func _fire_seed() -> int:
	for s in range(1, 5000):
		if _first_randf(s) >= 0.05:
			return s
	return -1

func _jam_seed() -> int:
	for s in range(1, 5000):
		if _first_randf(s) < 0.05:
			return s
	return -1

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _count_card(cards: Array, card: CardData) -> int:
	var count := 0
	for item in cards:
		if item == card:
			count += 1
	return count

func _shot_damage(card: CardData, seed_value: int) -> int:
	var rng := _rng(seed_value)
	rng.randf()
	return rng.randi_range(card.damage_min, card.damage_max)

func _ids(cards: Array) -> Array:
	var ids: Array = []
	for card in cards:
		ids.append(card.id)
	ids.sort()
	return ids

func _entries_of_type(event_type: String, include_hidden: bool = false) -> Array:
	var result: Array = []
	for entry in _logger.get_entries(include_hidden):
		if entry["type"] == event_type:
			result.append(entry)
	return result

func _open_window(c: Dictionary, card_id: String) -> Dictionary:
	var result: Dictionary = c["cr"].play_card(0, CardDB.get_by_id(card_id))
	_check(result.get("pending", false), "card %s opens the reaction window" % card_id)
	return result

func _initialize() -> void:
	_logger = root.get_node_or_null("BattleLogManager")
	_check(_logger != null, "BattleLogManager autoload should exist")
	if _logger == null:
		print("PHASE7 CHECK: FAIL(no logger)")
		quit(1)
		return
	_test_window_info_and_options()
	_test_dodge_and_one_reaction_per_turn()
	_test_stunned_blocks_reaction()
	_test_trigger_validation_and_cover_and_redirect()
	_test_counterattack()
	_test_disrupt()
	_test_pass_and_timeout()
	_test_hand_and_card_rules()
	_test_no_reaction_to_reaction()
	print("PHASE7 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_window_info_and_options() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var cr: CombatResolver = c["cr"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["dodge", "take_cover", "counterattack", "disrupt", "redirect_target"])
	mm.rng.seed = _fire_seed()
	var opened: Array = []
	var closed: Array = []
	rm.window_opened.connect(func(info: Dictionary) -> void: opened.append(info))
	rm.window_closed.connect(func(info: Dictionary) -> void: closed.append(info))

	_open_window(c, "standard_shot")
	_check(rm.is_window_open(), "reaction window is open in ReactionManager")
	_check(tm.phase == TurnManager.TurnPhase.REACTION_WINDOW, "turn manager is in REACTION_WINDOW")
	var info := rm.get_window_info()
	_check(opened.size() == 1 and opened[0]["card_id"] == "standard_shot", "window_opened signal carries the incoming card")
	_check(info["responder"] == 1 and info["active_player"] == 0, "responder is the opponent of the acting player")
	_check(info["card_name"] == "شلیک", "window info carries the card name for the opponent UI")
	_check(info["is_attack"] and info["direct"], "standard shot is a direct attack in the window info")
	_check(info["timeout_ms"] == ReactionSettings.WINDOW_TIMEOUT_MS and rm.time_left_ms() > 0, "window has a choice time limit")
	_check(info["blocked_reason"] == "", "normal window is not blocked")
	_check(_ids(rm.available_reactions()) == ["counterattack", "dodge", "take_cover"], "only valid reactions are offered against a plain shot")
	_check(not info.has("hand") and not info.has("ammo"), "window info leaks no hidden data")
	_check(rm.can_react("dodge")["ok"] and not rm.can_react("disrupt")["ok"], "can_react reflects trigger validity")
	_check(rm.can_react("disrupt")["reason"] == "trigger_not_met", "can_react reason for invalid trigger")
	rm.pass_reaction()
	_check(closed.size() == 1 and closed[0]["closed"] == true and closed[0]["reaction_card_id"] == "", "window_closed signal fires on pass")

func _test_dodge_and_one_reaction_per_turn() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var cr: CombatResolver = c["cr"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot", "standard_shot"])
	_hand(p1, ["dodge", "dodge"])
	p1.energy = 0
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	_check(p0.energy == 2, "attacker paid the shot cost")
	var dodge := CardDB.get_by_id("dodge")
	var result: Dictionary = rm.react("dodge")
	_check(result["ok"] and result["card_id"] == "dodge", "dodge is accepted against a direct attack")
	_check(p1.energy == 0, "reaction is free: defender energy stays 0")
	_check(p0.energy == 2, "reaction costs the attacker nothing")
	_check(p1.reactions_left_this_turn == 0, "using a reaction spends the turn's reaction")
	_check(_count_card(p1.hand, dodge) == 1 and _count_card(p1.discard_pile, dodge) == 1, "reaction card is consumed to the discard pile")
	var attack: Dictionary = result["result"]
	_check(attack["cancelled"] and attack["cancel_reason"] == "dodge", "attack is cancelled by dodge")
	_check(p1.hp == 20 and int(attack["damage"]) == 0, "dodged shot deals no damage")
	_check(p0.ammo == 2, "dodged shot still spent its ammo")
	_check(not rm.is_window_open() and tm.phase == TurnManager.TurnPhase.MAIN, "window closes and the turn returns to MAIN")
	_check(_entries_of_type("reaction").size() == 1, "reaction is logged publicly")
	_check(_entries_of_type("attack_cancelled").size() == 1, "cancelled attack is logged")

	# The same player cannot react a second time in the same turn.
	open_window_again(c)
	_check(rm.is_window_open(), "second shot opens a new window")
	_check(rm.available_reactions().is_empty(), "no valid reactions are offered after the limit is used")
	var second: Dictionary = rm.react("dodge")
	_check(not second["ok"] and second["reason"] == "no_reactions_left", "second reaction in the same turn is rejected")
	_check(p1.hand.size() == 1, "rejected reaction card stays in hand")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and int(passed["result"]["damage"]) >= 4, "passed window lets the attack resolve normally")
	_check(p1.hp == 20 - int(passed["result"]["damage"]), "second shot damages the defender")
	_check(_entries_of_type("reaction_passed").size() == 1, "passing the reaction is logged")

	# Reactions reset when the opponent's next turn comes around.
	tm.end_turn()
	_check(tm.active_player_index == 1, "player 1 turn starts")
	tm.end_turn()
	_check(tm.active_player_index == 0 and tm.turn_index == 3, "player 0 turn 3 starts")
	_check(p1.reactions_left_this_turn == 1 and p1.can_react(), "reaction limit resets on the next opponent turn")
	_hand(p0, ["standard_shot"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var again: Dictionary = rm.react("dodge")
	_check(again["ok"] and again["result"]["cancelled"], "defender can react again on the next opponent turn")
	_check(p1.reactions_left_this_turn == 0 and p1.discard_pile.size() == 2, "second reaction consumes the second dodge")

func open_window_again(c: Dictionary) -> void:
	var result: Dictionary = c["cr"].play_card(0, CardDB.get_by_id("standard_shot"))
	_check(result.get("pending", false), "next shot opens the reaction window")

func _test_stunned_blocks_reaction() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["dodge"])
	p1.add_status("stunned", 1)
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	_check(not p1.can_react(), "stunned player cannot react")
	_check(rm.available_reactions().is_empty(), "stunned player has no available reactions")
	var result: Dictionary = rm.react("dodge")
	_check(not result["ok"] and result["reason"] == "stunned", "stunned reaction is rejected")
	_check(p1.reactions_left_this_turn == 1 and p1.hand.has(CardDB.get_by_id("dodge")), "stunned rejection spends nothing")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and p1.hp < 20, "attack resolves after a stunned player passes")

func _test_trigger_validation_and_cover_and_redirect() -> void:
	# Melee attack (bayonet): dodge invalid, cover/counterattack valid, disrupt valid (wounded status).
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["bayonet_strike"])
	_hand(p1, ["dodge", "take_cover", "counterattack", "disrupt", "redirect_target"])
	mm.rng.seed = 11
	_open_window(c, "bayonet_strike")
	var info := rm.get_window_info()
	_check(not info["direct"] and info["is_attack"], "bayonet is an attack but not direct")
	_check(_ids(rm.available_reactions()) == ["counterattack", "disrupt", "take_cover"], "melee window offers cover, counterattack and disrupt only")
	_check(rm.react("dodge")["reason"] == "trigger_not_met", "dodge cannot cancel a melee attack")
	_check(rm.react("redirect_target")["reason"] == "trigger_not_met", "redirect needs an enhanced or execution attack")
	_check(p1.hand.size() == 5, "invalid reactions spend nothing")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and not passed["result"]["cancelled"], "melee attack resolves after pass")
	_check(p1.has_status("wounded"), "bayonet still wounds on a passed window")

	# Take cover against a normal shot: -5 damage.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["take_cover"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var result: Dictionary = rm.react("take_cover")
	_check(result["ok"], "take cover is accepted against a shot")
	var attack: Dictionary = result["result"]
	var base := int(attack["attack"]["base"])
	_check(int(attack["attack"]["reaction_reduction"]) == 5, "take cover reduces 5 damage")
	_check(int(attack["damage"]) == maxi(0, base - 5), "take cover lowers the applied damage")
	_check(p1.hp == 20 - int(attack["damage"]), "reduced damage applied to HP")
	_check(p1.energy == 0, "take cover is free of energy")

	# Aimed shot (enhanced, direct): dodge and redirect are valid.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	p1.add_status("marked", 2)
	_hand(p0, ["aimed_shot"])
	_hand(p1, ["dodge", "take_cover", "counterattack", "disrupt", "redirect_target"])
	var aimed_seed := _fire_seed()
	mm.rng.seed = aimed_seed
	_open_window(c, "aimed_shot")
	_check(_ids(rm.available_reactions()) == ["counterattack", "dodge", "redirect_target", "take_cover"], "enhanced attack offers dodge, cover, counterattack and redirect")
	var expected_aimed := _shot_damage(CardDB.get_by_id("aimed_shot"), aimed_seed)
	result = rm.react("redirect_target")
	_check(result["ok"], "redirect is accepted against an enhanced attack")
	attack = result["result"]
	_check(int(attack["attack"]["reaction_reduction"]) == 4, "redirect weakens an enhanced attack by 4")
	_check(int(attack["damage"]) == maxi(0, expected_aimed + 4 - 4), "redirect lowers the enhanced attack damage")
	_check(p1.hp == 20 - int(attack["damage"]), "redirected enhanced damage applied")

	# Redirect against a normal shot is rejected.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	_hand(c["p0"], ["standard_shot"])
	_hand(c["p1"], ["redirect_target"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	_check(rm.react("redirect_target")["reason"] == "trigger_not_met", "redirect is rejected against a normal attack")
	rm.pass_reaction()

func _test_counterattack() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var result: Dictionary = rm.react("counterattack")
	_check(result["ok"], "counterattack is accepted against an attack")
	var attack: Dictionary = result["result"]
	var dealt := int(attack["damage"])
	_check(dealt >= 4 and dealt <= 6, "counterattacked shot still deals its damage")
	_check(p1.hp == 20 - dealt, "defender takes the shot damage")
	var counter: Dictionary = result["counterattack"]
	_check(int(counter["damage"]) == 3, "counterattack deals 3 damage to the attacker")
	_check(p0.hp == 17 and int(counter["hp_loss"]) == 3, "attacker loses 3 HP from counterattack")
	_check(p1.energy == 0 and p0.energy == 2, "counterattack is free of energy")
	_check(p1.reactions_left_this_turn == 0, "counterattack spends the reaction")
	_check(p1.discard_pile.has(CardDB.get_by_id("counterattack")), "counterattack card is consumed")
	_check(mm.round_active and not counter["round_ended"], "round goes on after a counterattack")
	_check(_entries_of_type("counterattack").size() == 1, "counterattack is logged publicly")

	# Shield absorbs counterattack damage before HP.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	p0.shield = 2
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	result = rm.react("counterattack")
	counter = result["counterattack"]
	_check(p0.hp == 19 and p0.shield == 0 and int(counter["shield_absorbed"]) == 2, "shield absorbs 2 and 1 HP is lost from counterattack")

	# Counterattack can win the round by knocking out the attacker.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	p0.hp = 3
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	result = rm.react("counterattack")
	_check(p0.hp == 0 and result["counterattack"]["round_ended"], "counterattack can defeat the attacker")
	_check(not mm.round_active and mm.last_round_winner_id == "player_1" and mm.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "counterattack knockout gives the round to the defender")

	# Counterattack does not trigger on a jammed shot.
	_logger.clear()
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	mm.rng.seed = _jam_seed()
	_open_window(c, "standard_shot")
	result = rm.react("counterattack")
	_check(result["ok"] and result["result"]["jammed"], "reaction resolves against the jammed shot")
	_check(p0.hp == 20 and p1.hp == 20, "jammed shot triggers no counterattack damage")
	_check(result["counterattack"].is_empty(), "no counterattack result on a jam")
	_check(_entries_of_type("counterattack").is_empty(), "no counterattack log on a jam")
	_check(p1.reactions_left_this_turn == 0, "chosen reaction is still spent")

func _test_disrupt() -> void:
	_logger.clear()
	# Against sabotage: only disrupt is valid.
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["sabotage"])
	_hand(p1, ["dodge", "take_cover", "counterattack", "disrupt", "redirect_target"])
	mm.rng.seed = 5
	_open_window(c, "sabotage")
	_check(_ids(rm.available_reactions()) == ["disrupt"], "sabotage ability can only be answered with disrupt")
	_check(rm.react("dodge")["reason"] == "trigger_not_met", "dodge cannot answer an ability")
	_check(rm.react("take_cover")["reason"] == "trigger_not_met", "take cover cannot answer an ability")
	_check(rm.react("disrupt", {"cancelled_op": "heal"})["reason"] == "invalid_cancel_op", "disrupt rejects an op the card does not have")
	var result: Dictionary = rm.react("disrupt", {"cancelled_op": "status"})
	_check(result["ok"], "disrupt is accepted against sabotage")
	_check(result["result"]["cancel_ability"] == "status", "disrupt cancels the status ability")
	_check(not p1.has_status("exposed") and not p1.has_status("poisoned"), "cancelled sabotage applies no statuses")
	_check(p0.energy == 1, "sabotage still cost its energy")
	_check(p1.energy == 0, "disrupt is free")
	_check(p1.reactions_left_this_turn == 0 and p1.discard_pile.has(CardDB.get_by_id("disrupt")), "disrupt spends the reaction and the card")
	_check(_entries_of_type("ability_cancelled").size() == 1, "cancelled ability is logged")

	# Against spy: disrupt cancels the hand reveal.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p1, ["disrupt", "dodge"])
	_hand(p0, ["spy"])
	mm.rng.seed = 5
	_open_window(c, "spy")
	_check(_ids(rm.available_reactions()) == ["disrupt"], "spy ability is answered by disrupt")
	result = rm.react("disrupt")
	_check(result["ok"] and result["result"]["cancel_ability"] == "reveal_hand", "disrupt cancels the reveal_hand ability")
	_check(result["result"]["revealed"].is_empty() and _entries_of_type("reveal_hand_cards", true).is_empty(), "cancelled spy reveals nothing")
	_check(not p1.hand.has(CardDB.get_by_id("disrupt")), "disrupt is consumed")

	# Without disrupt in hand, sabotage resolves with its statuses.
	c = _setup()
	mm = c["mm"]
	rm = c["rm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["sabotage"])
	_hand(p1, ["standard_shot"])
	_open_window(c, "sabotage")
	_check(rm.available_reactions().is_empty(), "no reaction available without a matching card")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and p1.has_status("exposed") and p1.has_status("poisoned"), "sabotage resolves normally on pass")

func _test_pass_and_timeout() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot", "standard_shot"])
	_hand(p1, ["dodge"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and passed["card_id"] == "", "passing resolves the attack without a reaction")
	_check(int(passed["result"]["damage"]) >= 4 and not passed["result"]["cancelled"], "passed attack applies full damage")
	_check(p1.reactions_left_this_turn == 1, "passing does not spend the reaction")
	_check(tm.phase == TurnManager.TurnPhase.MAIN and not rm.is_window_open(), "passing closes the window")

	# The defender can still react later in the same turn.
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var result: Dictionary = rm.react("dodge")
	_check(result["ok"] and result["result"]["cancelled"], "reaction is still possible after an earlier pass")
	_check(p1.reactions_left_this_turn == 0, "reaction spent after the later reaction")

	# Timeout: auto-pass when the choice time has run out.
	var c2 := _setup()
	mm = c2["mm"]
	rm = c2["rm"]
	p0 = c2["p0"]
	p1 = c2["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	mm.rng.seed = _fire_seed()
	_open_window(c2, "standard_shot")
	var info := rm.get_window_info()
	var deadline := int(info["deadline_ms"])
	_check(rm.time_left_ms(deadline - 5000) > 0 and rm.time_left_ms(deadline - 5000) <= 5000, "time left counts down")
	_check(not rm.check_timeout(deadline - 1), "window is not timed out before the deadline")
	_check(rm.is_window_open() and p1.hp == 20, "attack waits while the window is open")
	# Fresh window for the actual timeout checks.
	_logger.clear()
	var c3 := _setup()
	mm = c3["mm"]
	rm = c3["rm"]
	p0 = c3["p0"]
	p1 = c3["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["counterattack"])
	mm.rng.seed = _fire_seed()
	_open_window(c3, "standard_shot")
	info = rm.get_window_info()
	deadline = int(info["deadline_ms"])
	_check(rm.check_timeout(deadline + 1), "check_timeout auto-passes after the deadline")
	_check(not rm.is_window_open() and p1.hp < 20, "timed out window resolves the attack")
	_check(p1.reactions_left_this_turn == 1, "timeout does not spend the reaction")
	_check(not rm.check_timeout(deadline + 2000), "check_timeout does nothing without an open window")
	_check(_entries_of_type("reaction_passed").size() == 1, "timeout pass is logged")
	_check(rm.react("counterattack")["reason"] == "no_window", "reaction after timeout is rejected")
	# Reacting after the deadline auto-passes and reports timeout.
	var c4 := _setup()
	mm = c4["mm"]
	rm = c4["rm"]
	p0 = c4["p0"]
	p1 = c4["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["dodge"])
	mm.rng.seed = _fire_seed()
	_open_window(c4, "standard_shot")
	info = rm.get_window_info()
	var late: Dictionary = rm.react("dodge", {}, int(info["deadline_ms"]) + 10)
	_check(not late["ok"] and late["reason"] == "timeout", "late reaction is rejected as timeout")
	_check(not rm.is_window_open() and p1.hp < 20, "late reaction auto-passes and the attack hits")
	_check(p1.hand.has(CardDB.get_by_id("dodge")), "late reaction does not consume the card")

func _test_hand_and_card_rules() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_check(rm.can_react("dodge")["reason"] == "no_window", "no reaction is possible without an open window")
	_check(rm.pass_reaction()["reason"] == "no_window", "pass without a window is rejected")
	_check(rm.react("dodge")["reason"] == "no_window", "react without a window is rejected")
	_hand(p0, ["standard_shot"])
	_hand(p1, ["trench"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var missing: Dictionary = rm.react("dodge")
	_check(not missing["ok"] and missing["reason"] == "not_in_hand", "reaction card not in hand is rejected")
	var not_reaction: Dictionary = rm.react("trench")
	_check(not not_reaction["ok"] and not_reaction["reason"] == "not_reaction", "non-reaction card is rejected")
	var trench := CardDB.get_by_id("trench")
	_check(not rm.can_react(trench)["ok"] and rm.can_react(trench)["reason"] == "not_reaction", "can_react rejects non-reaction cards")
	var null_card: Dictionary = rm.react(null)
	_check(not null_card["ok"] and null_card["reason"] == "not_reaction", "null card is rejected")
	_check(p1.energy == 0 and p1.reactions_left_this_turn == 1, "rejected reactions change nothing")
	var counter := _give(p1, "counterattack")
	var ok: Dictionary = rm.react(counter)
	_check(ok["ok"] and ok["card_id"] == "counterattack", "react accepts a CardData object as well as an id")
	_check(not p1.hand.has(counter), "CardData reaction is removed from hand")

	# All five reaction cards exist in the card database with reaction triggers.
	var reaction_ids := []
	for card in CardDB.all():
		if card.is_reaction():
			reaction_ids.append(card.id)
	reaction_ids.sort()
	_check(reaction_ids == ["counterattack", "disrupt", "dodge", "redirect_target", "take_cover"], "exactly the five reaction cards exist")
	for card in CardDB.all():
		if card.is_reaction():
			_check(card.cost == 0, "reaction card %s is free of energy" % card.id)

func _test_no_reaction_to_reaction() -> void:
	# A reaction resolves the window; no second window opens for a reaction.
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot", "counterattack"])
	_hand(p1, ["dodge"])
	mm.rng.seed = _fire_seed()
	_open_window(c, "standard_shot")
	var result: Dictionary = rm.react("dodge")
	_check(result["ok"] and not rm.is_window_open() and tm.phase == TurnManager.TurnPhase.MAIN, "reaction closes the window and returns to MAIN")
	_check(rm.react("counterattack")["reason"] == "no_window", "no reaction can follow a reaction")
	_check(_entries_of_type("reaction").size() == 1, "exactly one reaction happened")

	# Reaction cards cannot be played proactively by the resolver.
	_hand(p0, ["counterattack"])
	var proactive: Dictionary = c["cr"].play_card(0, CardDB.get_by_id("counterattack"))
	_check(not proactive["ok"] and proactive["reason"] == "reaction_only", "resolver never plays reaction cards proactively")

	# A window flagged as a reaction context blocks all reactions (loop guard).
	var c2 := _setup()
	mm = c2["mm"]
	tm = c2["tm"]
	rm = c2["rm"]
	p0 = c2["p0"]
	p1 = c2["p1"]
	_hand(p0, ["standard_shot"])
	_hand(p1, ["dodge", "counterattack"])
	mm.rng.seed = _fire_seed()
	_check(tm.open_reaction_window({"actor": 0, "card_id": "standard_shot", "options": {}, "is_reaction": true}), "manual reaction-context window opens")
	_check(rm.is_window_open() and rm.get_window_info()["blocked_reason"] == "reaction_to_reaction", "reaction context is marked blocked")
	_check(rm.available_reactions().is_empty(), "no reactions are offered against a reaction")
	_check(rm.react("dodge")["reason"] == "reaction_to_reaction", "reaction to reaction is rejected")
	_check(rm.react("counterattack")["reason"] == "reaction_to_reaction", "counterattack cannot answer a reaction")
	var passed: Dictionary = rm.pass_reaction()
	_check(passed["ok"] and p1.hp < 20, "blocked window can still pass and resolve")
	_check(not rm.is_window_open(), "blocked window closes on pass")

	# Reaction cards stay rejected even while a window is open.
	var c3 := _setup()
	mm = c3["mm"]
	rm = c3["rm"]
	p0 = c3["p0"]
	p1 = c3["p1"]
	_hand(p0, ["standard_shot", "counterattack"])
	_hand(p1, ["dodge"])
	mm.rng.seed = _fire_seed()
	_open_window(c3, "standard_shot")
	var in_window: Dictionary = c3["cr"].play_card(0, CardDB.get_by_id("counterattack"))
	_check(not in_window["ok"] and not in_window["pending"], "attacker cannot play a reaction card during the window")
	rm.pass_reaction()
