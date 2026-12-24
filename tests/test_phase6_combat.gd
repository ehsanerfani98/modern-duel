extends SceneTree
## Phase 6 check: DamageCalculator and CombatResolver.
## Run: godot --headless --path . --script tests/test_phase6_combat.gd

const HEALTHY := PlayerState.WeaponState.HEALTHY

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

func _new_combat(seed_value: int = 1234) -> Dictionary:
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
	tm.begin_first_turn()
	return {"mm": mm, "tm": tm, "cr": cr, "p0": mm.players[0], "p1": mm.players[1]}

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

func _uncertain_seed(want_hit: bool) -> int:
	for s in range(1, 5000):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var hit_roll := rng.randf()
		var jam_roll := rng.randf()
		if want_hit and hit_roll < 0.6 and jam_roll >= 0.05:
			return s
		if not want_hit and hit_roll >= 0.6:
			return s
	return -1

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _play(c: Dictionary, player_index: int, card_id: String, reaction_id: String = "", reaction_options: Dictionary = {}) -> Dictionary:
	var card := CardDB.get_by_id(card_id)
	var result: Dictionary = c["cr"].play_card(player_index, card)
	if result.get("pending", false):
		return c["cr"].resolve_pending(reaction_id, reaction_options)
	return result

func _entries_of_type(event_type: String, include_hidden: bool = false) -> Array:
	var result: Array = []
	for entry in _logger.get_entries(include_hidden):
		if entry["type"] == event_type:
			result.append(entry)
	return result

func _initialize() -> void:
	_logger = root.get_node_or_null("BattleLogManager")
	_check(_logger != null, "BattleLogManager autoload should exist")
	if _logger == null:
		print("PHASE6 CHECK: FAIL(no logger)")
		quit(1)
		return
	_test_damage_chain()
	_test_attack_levels_and_reactions_in_calculator()
	_test_play_validation()
	_test_standard_shot_flow()
	_test_uncertain_shot()
	_test_bayonet_and_wounded()
	_test_mark_shot_combo()
	_test_smoke_surprise_combo()
	_test_spy_deception_combo()
	_test_sabotage_shot_combo()
	_test_defense_and_support_effects()
	_test_equipment_effects()
	_test_steal_and_info_cards()
	_test_ability_cancel()
	_test_execution()
	_test_round_end_by_damage()
	_test_operation_coverage()
	print("PHASE6 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_damage_chain() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var def := PlayerState.new("d", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var expected := _rng(10).randi_range(standard.damage_min, standard.damage_max)
	var calc := DamageCalculator.compute_attack(att, def, standard, _rng(10))
	_check(int(calc["base"]) == expected and int(calc["final"]) == expected, "base roll 4..6 passes through untouched")
	_check(calc["direct"] and calc["applies_damage"] and not calc["cancelled"], "shot is a direct attack that applies damage")
	_check(calc["combos"].is_empty() and int(calc["total_reduction"]) == 0, "no combo or reduction on a clean target")
	_check(DamageCalculator.is_direct_attack(standard), "standard shot is direct")
	_check(not DamageCalculator.is_direct_attack(CardDB.get_by_id("bayonet_strike")), "bayonet (melee) is not direct")
	_check(not DamageCalculator.is_direct_attack(CardDB.get_by_id("surprise_attack")), "surprise attack (melee) is not direct")
	_check(not DamageCalculator.is_direct_attack(CardDB.get_by_id("counterattack")), "reaction attack is not direct")
	_check(not DamageCalculator.is_direct_attack(CardDB.get_by_id("dodge")), "defense card is not an attack")

	# Covered reduces direct attacks by 2 and does nothing against melee.
	def.add_status("covered", 2)
	calc = DamageCalculator.compute_attack(att, def, standard, _rng(10))
	_check(int(calc["covered_reduction"]) == CombatSettings.COVERED_DIRECT_REDUCTION, "covered reduces a direct shot")
	_check(int(calc["final"]) == expected - CombatSettings.COVERED_DIRECT_REDUCTION, "covered 2 lowers final damage")
	var bayonet := CardDB.get_by_id("bayonet_strike")
	var melee_expected := _rng(10).randi_range(bayonet.damage_min, bayonet.damage_max)
	calc = DamageCalculator.compute_attack(att, def, bayonet, _rng(10))
	_check(int(calc["covered_reduction"]) == 0 and int(calc["final"]) == melee_expected, "covered does not reduce melee")

	# Marked + shot combo.
	var marked_target := PlayerState.new("m", "نشانه")
	marked_target.add_status("marked", 2)
	calc = DamageCalculator.compute_attack(att, marked_target, standard, _rng(10))
	_check(calc["combos"] == ["mark_shot"], "shot against a marked target triggers mark_shot combo")
	_check(int(calc["combo_bonus"]) == CombatSettings.COMBO_MARK_SHOT_BONUS, "mark_shot adds +2")
	_check(int(calc["status_bonus"]) == 0, "marked gives no bonus to a normal attack")
	_check(int(calc["final"]) == expected + CombatSettings.COMBO_MARK_SHOT_BONUS, "final includes mark combo")

	# Wounded: +2 for normal attacks only.
	var wounded_target := PlayerState.new("w", "زخمی")
	wounded_target.add_status("wounded", 2)
	calc = DamageCalculator.compute_attack(att, wounded_target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.WOUNDED_NORMAL_BONUS, "wounded adds +2 to a normal attack")
	_check(int(calc["final"]) == expected + CombatSettings.WOUNDED_NORMAL_BONUS, "wounded increases final damage")
	var aimed := CardDB.get_by_id("aimed_shot")
	calc = DamageCalculator.compute_attack(att, wounded_target, aimed, _rng(10))
	_check(int(calc["status_bonus"]) == 0, "wounded gives no bonus to an enhanced attack")

	# Exposed + covered: sabotage combo ignores covered.
	var exposed_target := PlayerState.new("e", "آشکار")
	exposed_target.add_status("exposed", 2)
	exposed_target.add_status("covered", 2)
	calc = DamageCalculator.compute_attack(att, exposed_target, standard, _rng(10))
	_check(calc["combos"] == ["sabotage_shot"], "shot against an exposed target triggers sabotage_shot combo")
	_check(calc["ignore_covered"] and int(calc["covered_reduction"]) == 0, "sabotage combo ignores covered")
	_check(int(calc["combo_bonus"]) == CombatSettings.COMBO_SABOTAGE_SHOT_BONUS, "sabotage combo adds +2")
	_check(int(calc["status_bonus"]) == CombatSettings.EXPOSED_BONUS, "exposed adds +2")
	_check(int(calc["final"]) == expected + CombatSettings.COMBO_SABOTAGE_SHOT_BONUS + CombatSettings.EXPOSED_BONUS, "sabotage combo final damage")

	# Marked + enhanced: combo and status bonuses stack.
	var aimed_expected := _rng(10).randi_range(aimed.damage_min, aimed.damage_max)
	calc = DamageCalculator.compute_attack(att, marked_target, aimed, _rng(10))
	_check(calc["combos"] == ["mark_shot"], "enhanced shot on marked target also gets the shot combo")
	_check(int(calc["status_bonus"]) == CombatSettings.MARKED_ENHANCED_BONUS, "marked adds +2 to an enhanced attack")
	_check(int(calc["final"]) == aimed_expected + CombatSettings.COMBO_MARK_SHOT_BONUS + CombatSettings.MARKED_ENHANCED_BONUS, "enhanced attack stacks combo and marked")
	_check(not calc["cancelled"] and not calc["executed"], "enhanced attack is a normal damage attack")

	# Smoke combo uses combo memory.
	var surprise := CardDB.get_by_id("surprise_attack")
	var surprise_expected := _rng(10).randi_range(surprise.damage_min, surprise.damage_max)
	calc = DamageCalculator.compute_attack(att, def, surprise, _rng(10), {"combo_memory": {}})
	_check(int(calc["combo_bonus"]) == 0 and int(calc["final"]) == surprise_expected, "surprise attack alone has no combo")
	calc = DamageCalculator.compute_attack(att, def, surprise, _rng(10), {"combo_memory": {"smoke": true}})
	_check(calc["combos"] == ["smoke_surprise"], "smoke in combo memory triggers smoke_surprise")
	_check(int(calc["final"]) == surprise_expected + CombatSettings.COMBO_SMOKE_SURPRISE_BONUS, "smoke combo adds +2 power")

	# Equipment modifiers.
	var geared := PlayerState.new("g", "تجهیز")
	geared.equipment = ["scope"]
	def.equipment = ["armor"]
	calc = DamageCalculator.compute_attack(geared, def, standard, _rng(10))
	_check(int(calc["equipment_bonus"]) == 1 and int(calc["equipment_reduction"]) == 1, "equipment adds bonus and reduction")
	_check(int(calc["final"]) == expected - CombatSettings.COVERED_DIRECT_REDUCTION, "scope +1 and armor -1 cancel out on a covered target")

	# Attacker penalty (deception) lowers the next attack.
	var weak := PlayerState.new("x", "ضعیف")
	weak.next_attack_penalty = 2
	calc = DamageCalculator.compute_attack(weak, PlayerState.new("y", "هدف"), standard, _rng(10))
	_check(int(calc["attacker_penalty"]) == 2 and int(calc["raw"]) == expected - 2, "next attack penalty lowers raw damage")
	weak.next_attack_penalty = 100
	calc = DamageCalculator.compute_attack(weak, PlayerState.new("z", "هدف"), standard, _rng(10))
	_check(int(calc["raw"]) == 0 and int(calc["final"]) == 0, "raw and final damage never go below 0")

	# Non-attack card returns an empty result.
	calc = DamageCalculator.compute_attack(att, def, CardDB.get_by_id("trench"), _rng(10))
	_check(int(calc["final"]) == 0 and not calc["applies_damage"], "non-attack card has no attack calc")
	calc = DamageCalculator.compute_attack(null, def, standard, _rng(10))
	_check(int(calc["final"]) == 0, "null attacker is rejected")

func _test_attack_levels_and_reactions_in_calculator() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var def := PlayerState.new("d", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var execution := CardDB.get_by_id("execution")
	var bayonet := CardDB.get_by_id("bayonet_strike")
	var dodge := CardDB.get_by_id("dodge")
	var cover := CardDB.get_by_id("take_cover")
	var redirect := CardDB.get_by_id("redirect_target")
	var expected := _rng(10).randi_range(standard.damage_min, standard.damage_max)

	# Dodge cancels a direct attack but not melee.
	var calc := DamageCalculator.compute_attack(att, def, standard, _rng(10), {"reaction_card": dodge})
	_check(calc["cancelled"] and calc["cancel_reason"] == "dodge", "dodge cancels a direct shot")
	_check(calc["reaction_card_id"] == "dodge" and not calc["applies_damage"], "dodge records the reaction and blocks damage")
	calc = DamageCalculator.compute_attack(att, def, bayonet, _rng(10), {"reaction_card": dodge})
	_check(not calc["cancelled"], "dodge does not cancel a melee attack")

	# Take cover reduces 5 from any attack.
	calc = DamageCalculator.compute_attack(att, def, standard, _rng(10), {"reaction_card": cover})
	_check(int(calc["reaction_reduction"]) == 5, "take cover reduces 5 damage")
	_check(int(calc["final"]) == maxi(0, expected - 5), "take cover lowers final damage")
	calc = DamageCalculator.compute_attack(att, def, aimed, _rng(10), {"reaction_card": cover})
	_check(int(calc["reaction_reduction"]) == 5, "take cover also reduces enhanced attacks")

	# Redirect target weakens enhanced attacks by 4 and stops execution.
	var aimed_expected := _rng(10).randi_range(aimed.damage_min, aimed.damage_max)
	calc = DamageCalculator.compute_attack(att, def, aimed, _rng(10), {"reaction_card": redirect})
	_check(int(calc["reaction_reduction"]) == 4 and int(calc["final"]) == aimed_expected - 4, "redirect weakens an enhanced attack by 4")
	calc = DamageCalculator.compute_attack(att, def, standard, _rng(10), {"reaction_card": redirect})
	_check(int(calc["reaction_reduction"]) == 0, "redirect does nothing against a normal attack")
	var vulnerable := PlayerState.new("v", "آسیب‌پذیر")
	vulnerable.add_status("marked", 2)
	calc = DamageCalculator.compute_attack(att, vulnerable, execution, _rng(10), {"reaction_card": redirect})
	_check(calc["cancelled"] and calc["cancel_reason"] == "redirected" and not calc["executed"], "redirect cancels execution")
	calc = DamageCalculator.compute_attack(att, vulnerable, execution, _rng(10), {"reaction_card": dodge})
	_check(calc["cancelled"] and calc["cancel_reason"] == "dodge" and not calc["executed"], "dodge cancels execution")
	calc = DamageCalculator.compute_attack(att, vulnerable, execution, _rng(10), {"reaction_card": cover})
	_check(calc["executed"] and not calc["cancelled"], "take cover does not cancel execution")

	# Execution level conditions.
	calc = DamageCalculator.compute_attack(att, def, execution, _rng(10))
	_check(not calc["executed"] and calc["cancel_reason"] == "target_not_vulnerable", "execution needs a vulnerable target")
	calc = DamageCalculator.compute_attack(att, vulnerable, execution, _rng(10))
	_check(calc["executed"] and not calc["cancelled"] and int(calc["final"]) == 0 and not calc["applies_damage"], "execution removes the target instead of dealing damage")
	var exposed := PlayerState.new("ex", "آشکار")
	exposed.add_status("exposed", 2)
	calc = DamageCalculator.compute_attack(att, exposed, execution, _rng(10))
	_check(calc["executed"], "exposed target is also vulnerable to execution")

func _test_play_validation() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot", "aimed_shot", "execution", "dodge", "trench", "morale"])
	var shot := CardDB.get_by_id("standard_shot")

	var result := cr.play_card(1, CardDB.get_by_id("morale"))
	_check(not result["ok"] and result["reason"] == "not_active_turn", "inactive player cannot play")
	var ghost := CardData.new()
	ghost.id = "ghost"
	result = cr.play_card(0, ghost)
	_check(not result["ok"] and result["reason"] == "not_in_hand", "card not in hand is rejected")
	result = cr.play_card(0, CardDB.get_by_id("dodge"))
	_check(not result["ok"] and result["reason"] == "reaction_only", "reaction cards cannot be played proactively")
	result = cr.play_card(0, null)
	_check(not result["ok"] and result["reason"] == "invalid", "null card is rejected")

	p0.energy = 0
	result = cr.play_card(0, shot)
	_check(not result["ok"] and result["reason"] == "no_energy", "card without energy is rejected")
	_check(p0.hand.has(shot), "rejected card stays in hand")
	p0.energy = 3

	p0.ammo = 0
	result = cr.play_card(0, shot)
	_check(not result["ok"] and result["reason"] == "no_ammo", "ammo card with empty magazine is rejected")
	_check(p0.energy == 3 and p0.hand.has(shot), "no_ammo rejection costs no energy")
	p0.ammo = 3

	result = cr.play_card(0, CardDB.get_by_id("aimed_shot"))
	_check(not result["ok"] and result["reason"] == "trigger_not_met", "aimed shot needs a marked target")
	_check(p0.energy == 3, "trigger rejection costs no energy")
	result = cr.play_card(0, CardDB.get_by_id("execution"))
	_check(not result["ok"] and result["reason"] == "trigger_not_met", "execution needs a vulnerable target")
	_check(p0.energy == 3 and p0.hand.has(CardDB.get_by_id("execution")), "rejected execution changes nothing")

	# Card without a reaction window resolves at once.
	result = cr.play_card(0, CardDB.get_by_id("trench"))
	_check(result["ok"] and not result.get("pending", false), "trench resolves immediately")
	_check(tm.phase == TurnManager.TurnPhase.MAIN, "phase returns to MAIN after resolution")
	_check(p0.energy == 2 and p0.has_status("covered"), "trench cost 1 energy and applied covered")
	_check(not p0.hand.has(CardDB.get_by_id("trench")) and p0.discard_pile.has(CardDB.get_by_id("trench")), "played card moves to discard")

	# Reaction window: the card is paid and removed, but the effect waits.
	mm.rng.seed = _fire_seed()
	p0.energy = 3
	result = cr.play_card(0, shot)
	_check(result["ok"] and result["pending"] and tm.phase == TurnManager.TurnPhase.REACTION_WINDOW, "shot opens the reaction window")
	_check(p0.energy == 2 and not p0.hand.has(shot), "shot is paid and removed before resolution")
	var hp_before := p1.hp
	var ammo_before := p0.ammo
	result = cr.play_card(0, CardDB.get_by_id("morale"))
	_check(not result["ok"] and result["reason"] == "wrong_phase", "cannot play another card during the reaction window")
	var resolved := cr.resolve_pending()
	_check(p1.hp < hp_before and p0.ammo < ammo_before, "resolution applies damage and spends ammo")
	_check(tm.phase == TurnManager.TurnPhase.MAIN, "phase returns to MAIN after the window closes")
	_check(cr.resolve_pending().is_empty(), "no pending card after resolution")

func _test_standard_shot_flow() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["standard_shot"])
	mm.rng.seed = _fire_seed()
	var result := cr.play_card(0, CardDB.get_by_id("standard_shot"))
	_check(result["pending"], "standard shot opens a reaction window")
	_check(tm_of(c).phase == TurnManager.TurnPhase.REACTION_WINDOW, "turn phase is REACTION_WINDOW")
	var resolved := cr.resolve_pending()
	var damage := int(resolved["damage"])
	_check(damage >= 4 and damage <= 6, "standard shot deals 4..6 damage")
	_check(int(resolved["hp_loss"]) == damage and p1.hp == 20 - damage, "damage is applied to HP")
	_check(p0.ammo == 2, "successful shot spends 1 ammo")
	_check(p0.energy == 2, "standard shot costs 1 energy")
	_check(not resolved["jammed"] and not resolved["cancelled"], "clean shot is not jammed or cancelled")
	_check(tm_of(c).phase == TurnManager.TurnPhase.MAIN and mm.round_active, "round continues in MAIN phase")
	_check(_entries_of_type("card_play").size() == 1, "card_play is logged")
	_check(_entries_of_type("shot").size() == 1, "weapon shot is logged")
	var attacks := _entries_of_type("attack")
	_check(attacks.size() == 1, "attack is logged")
	if attacks.size() == 1:
		_check(int(attacks[0]["data"].get("final", -1)) == damage, "attack log records the final damage")
		_check(not attacks[0]["data"].has("ammo") and not attacks[0]["hidden"], "attack log is public and hides ammo")

func tm_of(c: Dictionary) -> TurnManager:
	return c["tm"]

func _test_uncertain_shot() -> void:
	# Miss: no damage, no ammo spent, energy spent, random result logged.
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["uncertain_shot"])
	var miss_seed := _uncertain_seed(false)
	_check(miss_seed > 0, "found a miss seed")
	mm.rng.seed = miss_seed
	var result := _play(c, 0, "uncertain_shot")
	_check(result["miss"], "uncertain shot misses on a high roll")
	_check(p1.hp == 20 and p0.ammo == 3, "a miss deals no damage and spends no ammo")
	_check(p0.energy == 2 and not mm.round_active == false, "a miss still costs energy and the round goes on")
	var randoms := _entries_of_type("random")
	_check(randoms.size() == 1 and randoms[0]["data"].get("success") == false, "miss is logged as a random result")
	_check(not randoms[0]["hidden"], "random result is public")

	# Hit: normal damage and 1 ammo spent.
	_logger.clear()
	c = _new_combat()
	mm = c["mm"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["uncertain_shot"])
	var hit_seed := _uncertain_seed(true)
	_check(hit_seed > 0, "found a hit seed")
	mm.rng.seed = hit_seed
	result = _play(c, 0, "uncertain_shot")
	_check(not result["miss"] and not result["jammed"], "uncertain shot hits and does not jam")
	_check(int(result["damage"]) >= 4 and int(result["damage"]) <= 6, "a hit deals 4..6 damage")
	_check(p1.hp == 20 - int(result["damage"]) and p0.ammo == 2, "a hit applies damage and spends 1 ammo")
	randoms = _entries_of_type("random")
	_check(randoms.size() == 1 and randoms[0]["data"].get("success") == true, "hit is logged as a random result")

func _test_bayonet_and_wounded() -> void:
	_logger.clear()
	var c := _new_combat()
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["bayonet_strike"])
	var result := _play(c, 0, "bayonet_strike")
	_check(int(result["damage"]) >= 4 and int(result["damage"]) <= 5, "bayonet deals 4..5")
	_check(p0.ammo == 3, "bayonet uses no ammo")
	_check(p1.has_status("wounded") and p1.status_turns("wounded") == 2, "bayonet wounds the target for 2 turns")
	_check(p1.hp == 20 - int(result["damage"]), "bayonet damage applied")
	_check(_entries_of_type("status").size() == 1, "status application is logged")

func _test_mark_shot_combo() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["mark_target"])
	var result := _play(c, 0, "mark_target")
	_check(p1.has_status("marked") and p1.status_turns("marked") == 2, "mark_target marks the enemy for 2 turns")
	_check(c["cr"].has_combo_tag(0, "mark"), "mark combo tag is remembered")
	mm.rng.seed = _fire_seed()
	var shot := _give(p0, "standard_shot")
	result = _play(c, 0, "standard_shot")
	var base := int(result["attack"]["base"])
	_check(result["combos"].has("mark_shot"), "shot after mark triggers mark_shot")
	_check(int(result["attack"]["combo_bonus"]) == CombatSettings.COMBO_MARK_SHOT_BONUS, "mark_shot bonus is +2")
	_check(int(result["damage"]) == base + CombatSettings.COMBO_MARK_SHOT_BONUS, "combo damage is base + 2")
	_check(p1.hp == 20 - int(result["damage"]), "combo damage applied to HP")
	_check(p0.energy == 1, "mark (1) + shot (1) costs 2 energy")
	var combo_logs := _entries_of_type("combo")
	_check(combo_logs.size() == 1 and combo_logs[0]["data"].get("combo") == "mark_shot", "combo is logged publicly")
	_check(not p0.hand.has(shot), "shot card left the hand")

func _test_smoke_surprise_combo() -> void:
	_logger.clear()
	var c := _new_combat()
	var p0: PlayerState = c["p0"]
	_hand(p0, ["smoke_screen"])
	var result := _play(c, 0, "smoke_screen")
	_check(p0.has_status("covered") and p0.status_turns("covered") == 1, "smoke screen gives covered for 1 turn")
	_check(c["cr"].has_combo_tag(0, "smoke"), "smoke tag is remembered for this turn")
	_give(p0, "surprise_attack")
	result = _play(c, 0, "surprise_attack")
	var base := int(result["attack"]["base"])
	_check(result["combos"].has("smoke_surprise"), "surprise attack after smoke triggers smoke_surprise")
	_check(int(result["attack"]["combo_bonus"]) == CombatSettings.COMBO_SMOKE_SURPRISE_BONUS, "smoke combo bonus is +2")
	_check(int(result["damage"]) == base + CombatSettings.COMBO_SMOKE_SURPRISE_BONUS, "smoke combo adds power")
	_check(c["p1"].hp == 20 - int(result["damage"]), "smoke combo damage applied")
	_check(p0.energy == 0, "smoke (1) + surprise attack (2) costs 3 energy")

	# Tags do not carry over to the next turn.
	c["tm"].end_turn()
	_check(not c["cr"].has_combo_tag(0, "smoke"), "combo tags expire with the turn")

func _test_spy_deception_combo() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p1, ["dodge", "standard_shot", "trench"])
	_hand(p0, ["spy"])
	var result := _play(c, 0, "spy")
	_check(result["revealed"].size() == 2, "spy reveals 2 random cards from the enemy hand")
	var public_spy := _entries_of_type("reveal_hand")
	_check(public_spy.size() == 1 and not public_spy[0]["data"].has("cards"), "public spy log hides the card ids")
	var hidden_spy := _entries_of_type("reveal_hand_cards", true)
	_check(hidden_spy.size() == 1 and hidden_spy[0]["hidden"] and hidden_spy[0]["data"].get("cards", []).size() == 2, "revealed cards are stored in a hidden log entry")
	_check(cr.has_combo_tag(0, "spy"), "spy tag is remembered")

	_give(p0, "deception")
	result = _play(c, 0, "deception")
	_check(result["combos"].has("spy_deception"), "deception after spy triggers spy_deception")
	_check(cr.has_misinformation(1), "spy + deception creates misleading information for the target")
	_check(p1.has_status("stunned") and p1.status_turns("stunned") == 1, "deception stuns the enemy for 1 turn")
	_check(p1.next_attack_penalty == 2, "deception weakens the enemy next attack by 2")
	_check(p1.hp == 20, "deception deals no damage")
	var combo_logs := _entries_of_type("combo")
	_check(combo_logs.size() == 1 and combo_logs[0]["data"].get("combo") == "spy_deception", "spy + deception combo is logged")

	# The penalty goes away after the target makes one attack.
	c["tm"].end_turn()
	_hand(p1, ["bayonet_strike"])
	mm.rng.seed = 77
	var expected := _rng(77).randi_range(4, 5)
	result = _play(c, 1, "bayonet_strike")
	_check(int(result["attack"]["attacker_penalty"]) == 2, "weakened attack shows the 2 point penalty")
	_check(int(result["damage"]) == expected - 2, "weakened attack deals 2 less damage")
	_check(p1.next_attack_penalty == 0, "penalty is consumed by the next attack")
	_check(not cr.has_misinformation(1), "misinformation lasts only for the turn")

func _test_sabotage_shot_combo() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	p1.add_status("covered", 2)
	_hand(p0, ["sabotage"])
	var result := _play(c, 0, "sabotage")
	_check(p1.has_status("exposed") and p1.has_status("poisoned"), "sabotage applies exposed and poisoned")
	_check(p0.energy == 1, "sabotage costs 2 energy")
	_give(p0, "standard_shot")
	mm.rng.seed = _fire_seed()
	result = _play(c, 0, "standard_shot")
	var base := int(result["attack"]["base"])
	_check(result["combos"].has("sabotage_shot"), "shot after sabotage triggers sabotage_shot")
	_check(result["attack"]["ignore_covered"] and int(result["attack"]["covered_reduction"]) == 0, "sabotage combo ignores covered")
	_check(int(result["attack"]["combo_bonus"]) == CombatSettings.COMBO_SABOTAGE_SHOT_BONUS, "sabotage combo adds +2")
	_check(int(result["attack"]["status_bonus"]) == CombatSettings.EXPOSED_BONUS, "exposed adds +2")
	_check(int(result["damage"]) == base + CombatSettings.COMBO_SABOTAGE_SHOT_BONUS + CombatSettings.EXPOSED_BONUS, "sabotage shot total damage")
	_check(p1.hp == 20 - int(result["damage"]), "sabotage shot damage applied")

func _test_defense_and_support_effects() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]

	# Shield absorbs damage before HP.
	p1.shield = 10
	_hand(p0, ["standard_shot"])
	mm.rng.seed = _fire_seed()
	var result := _play(c, 0, "standard_shot")
	var damage := int(result["damage"])
	_check(p1.hp == 20, "shield absorbs all damage before HP")
	_check(int(result["shield_absorbed"]) == damage and p1.shield == 10 - damage, "shield absorbed the full hit")

	# Emergency shield gives 3 shield.
	c = _new_combat()
	p0 = c["p0"]
	_hand(p0, ["emergency_shield"])
	result = _play(c, 0, "emergency_shield")
	_check(p0.shield == 3 and p0.energy == 2, "emergency shield gives 3 shield for 1 energy")
	_check(result["effect_results"].size() == 1 and result["effect_results"][0]["op"] == "shield", "shield effect is recorded")

	# Trench gives covered for 2 turns.
	c = _new_combat()
	p0 = c["p0"]
	_hand(p0, ["trench"])
	_play(c, 0, "trench")
	_check(p0.has_status("covered") and p0.status_turns("covered") == 2, "trench gives covered for 2 turns")

	# First aid heals 3, disabled in Sudden Death.
	c = _new_combat()
	p0 = c["p0"]
	p0.hp = 15
	_hand(p0, ["first_aid"])
	result = _play(c, 0, "first_aid")
	_check(p0.hp == 18, "first aid heals 3")
	_check(result["effect_results"][0].get("amount") == 3, "heal effect reports 3 healed")
	p0.hp = 15
	p0.energy = 3
	_hand(p0, ["first_aid"])
	p0.healing_enabled = false
	result = _play(c, 0, "first_aid")
	_check(p0.hp == 15 and result["effect_results"][0].get("amount") == 0, "healing is disabled in Sudden Death")

	# Supplies draws 2 cards.
	c = _new_combat()
	p0 = c["p0"]
	_hand(p0, ["supplies"])
	var deck_before := p0.deck_pile.size()
	result = _play(c, 0, "supplies")
	_check(result["drawn"] == 2 and p0.hand.size() == 2, "supplies draws 2 cards")
	_check(p0.deck_pile.size() == deck_before - 2, "drawn cards leave the deck pile")

	# Morale gives +1 energy for this turn.
	c = _new_combat()
	p0 = c["p0"]
	_hand(p0, ["morale"])
	result = _play(c, 0, "morale")
	_check(p0.energy == 3, "morale costs 1 and gives 1 energy back")
	_check(result["effect_results"][0].get("amount") == 1, "gain_energy effect recorded")

	# Readied reactions are untouched by normal play.
	c = _new_combat()
	p0 = c["p0"]
	_check(p0.can_react() and c["p1"].can_react(), "reaction flags stay available")

func _test_equipment_effects() -> void:
	_logger.clear()
	var c := _new_combat()
	var p0: PlayerState = c["p0"]
	p0.weapon_state = PlayerState.WeaponState.TAMPERED
	_hand(p0, ["weapon_repair"])
	var result := _play(c, 0, "weapon_repair")
	_check(p0.weapon_state == HEALTHY and is_equal_approx(WeaponManager.jam_chance(p0), 0.05), "weapon repair sets weapon healthy")
	_check(p0.energy == 2, "weapon repair costs 1 energy")
	_check(result["effect_results"].size() == 1 and result["effect_results"][0]["op"] == "set_weapon_state", "repair effect recorded")

	c = _new_combat()
	p0 = c["p0"]
	p0.weapon_state = PlayerState.WeaponState.DAMAGED
	_hand(p0, ["weapon_oil"])
	_play(c, 0, "weapon_oil")
	_check(p0.jam_modifiers.size() == 1 and is_equal_approx(WeaponManager.jam_chance(p0), 0.10), "weapon oil lowers jam chance by 10%")

	c = _new_combat()
	p0 = c["p0"]
	p0.ammo = 0
	_hand(p0, ["reload"])
	result = _play(c, 0, "reload")
	var added := int(result["reloaded"])
	_check(added >= 1 and added <= 3 and p0.ammo == added, "reload card adds 1..3 bullets")
	_check(p0.energy == 2, "reload card costs 1 energy")
	var hidden := _entries_of_type("reload_amount", true)
	_check(hidden.size() == 1 and hidden[0]["hidden"] and int(hidden[0]["data"]["added"]) == added, "reload amount is logged as hidden")
	var public_reload := _entries_of_type("reload")
	_check(public_reload.size() == 1 and not public_reload[0]["data"].has("added") and not public_reload[0]["data"].has("ammo"), "public reload log hides the amount")

func _test_steal_and_info_cards() -> void:
	_logger.clear()
	var c := _new_combat()
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p1, ["dodge"])
	_hand(p0, ["steal_card"])
	var result := _play(c, 0, "steal_card")
	_check(result["stolen"] == "dodge", "steal card takes a random card from the enemy hand")
	_check(p1.hand.is_empty() and p0.hand.has(CardDB.get_by_id("dodge")), "stolen card moves to the actor hand")
	_check(p0.energy == 1, "steal card costs 2 energy")
	var public_steal := _entries_of_type("steal")
	_check(public_steal.size() == 1 and public_steal[0]["data"].get("success") == true and not public_steal[0]["data"].has("card"), "public steal log hides the card id")
	var hidden_steal := _entries_of_type("stolen_card", true)
	_check(hidden_steal.size() == 1 and hidden_steal[0]["data"].get("card") == "dodge", "stolen card id is logged as hidden")
	# Back to p0's turn is not needed: steal again with a full hand on a new table.
	c = _new_combat()
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p1, [])
	_hand(p0, ["steal_card"])
	result = _play(c, 0, "steal_card")
	_check(result["stolen"] == "" and p0.hand.is_empty(), "steal fails when the enemy hand is empty")
	var steal_logs := _entries_of_type("steal")
	_check(steal_logs.back()["data"].get("success") == false, "failed steal is logged")

	# Recon estimates ammo roughly; the exact value follows the hidden rule.
	c = _new_combat()
	p0 = c["p0"]
	p1 = c["p1"]
	p1.ammo = 0
	_hand(p0, ["recon"])
	var recon := _play(c, 0, "recon")
	_check(recon["ammo_estimate"] == "empty", "recon estimates an empty magazine")
	var hidden_est := _entries_of_type("estimate_ammo_value", true)
	_check(hidden_est.size() == 1 and hidden_est[0]["hidden"], "ammo estimate is stored in a hidden entry")
	var public_est := _entries_of_type("estimate_ammo")
	_check(public_est.size() == 1 and not public_est[0]["data"].has("ammo") and not public_est[0]["data"].has("estimate"), "public recon log does not reveal ammo")
	_check(_entries_of_type("reveal_traps").size() == 1, "recon checks traps and logs it")
	c = _new_combat()
	p1 = c["p1"]
	p1.ammo = 3
	_hand(c["p0"], ["recon"])
	_check(_play(c, 0, "recon")["ammo_estimate"] == "full", "recon estimates a full magazine")
	c = _new_combat()
	p1 = c["p1"]
	p1.ammo = 2
	_hand(c["p0"], ["recon"])
	_check(_play(c, 0, "recon")["ammo_estimate"] == "low", "recon estimates a partly filled magazine")

func _test_ability_cancel() -> void:
	_logger.clear()
	var c := _new_combat()
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["sabotage"])
	var card := CardDB.get_by_id("sabotage")
	var result: Dictionary = c["cr"].play_card(0, card)
	_check(result["pending"], "sabotage opens the reaction window")
	result = c["cr"].resolve_pending("disrupt")
	_check(result["cancel_ability"] == "status", "disrupt cancels the status ability")
	_check(int(result["damage"]) == 0 and not p1.has_status("exposed") and not p1.has_status("poisoned"), "cancelled ability applies no statuses")
	_check(_entries_of_type("ability_cancelled").size() == 1, "cancelled ability is logged")
	_check(c["p0"].energy == 1, "sabotage still costs energy")

	# Choosing a specific ability op leaves the other effects intact.
	c = _new_combat()
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["sabotage"])
	c["cr"].play_card(0, CardDB.get_by_id("sabotage"))
	result = c["cr"].resolve_pending("disrupt", {"cancelled_op": "status"})
	_check(result["cancel_ability"] == "status" and not p1.has_status("exposed"), "explicit cancelled_op skips that op")

func _test_execution() -> void:
	# Execution without a vulnerable target is rejected at play time.
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["execution"])
	var execution := CardDB.get_by_id("execution")
	var result := cr.play_card(0, execution)
	_check(not result["ok"] and result["reason"] == "trigger_not_met", "execution is rejected without a vulnerable target")
	_check(p1.hp == 20 and p0.energy == 3 and mm.round_active, "rejected execution changes nothing")
	_check(p0.hand.has(execution), "rejected execution stays in hand")

	# No public card removes instantly without conditions.
	var public_instant_kills: Array = []
	for card in CardDB.all():
		if card.has_effect("execute") and not card.is_reaction() and card.id != "execution":
			public_instant_kills.append(card.id)
	_check(public_instant_kills.is_empty(), "only the dedicated execution card can execute")

	# Valid execution: reaction window opens first; the round ends only after it closes.
	p1.add_status("marked", 2)
	mm.rng.seed = _fire_seed()
	result = cr.play_card(0, execution)
	_check(result["ok"] and result["pending"] and tm.phase == TurnManager.TurnPhase.REACTION_WINDOW, "execution opens the reaction window")
	_check(mm.round_active and p1.hp == 20, "execution has not happened during the reaction window")
	_check(p0.ammo == 3, "execution shot is not fired during the reaction window")
	_check(p0.energy == 0, "execution costs 3 energy")
	result = cr.resolve_pending()
	_check(result["executed"] and result["round_ended"], "execution succeeds without a reaction")
	_check(p1.hp == 0 and mm.last_round_winner_id == "player_0" and mm.last_round_reason == MatchManager.RoundEndReason.EXECUTION, "execution ends the round with the EXECUTION reason")
	_check(not mm.round_active and tm.phase == TurnManager.TurnPhase.IDLE, "round ends and the turn manager goes idle")
	_check(p0.ammo == 2, "execution shot spends 1 ammo")
	_check(_entries_of_type("execution").size() == 1, "execution is logged")

	# Dodge cancels execution.
	c = _new_combat()
	mm = c["mm"]
	cr = c["cr"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["execution"])
	p1.add_status("marked", 2)
	mm.rng.seed = _fire_seed()
	cr.play_card(0, CardDB.get_by_id("execution"))
	result = cr.resolve_pending("dodge")
	_check(result["cancelled"] and not result["executed"], "dodge cancels execution")
	_check(mm.round_active and p1.hp == 20, "cancelled execution leaves the target alive")
	_check(p0.ammo == 2, "dodged shot still spent its ammo")

	# Redirect target cancels execution too.
	c = _new_combat()
	mm = c["mm"]
	cr = c["cr"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["execution"])
	p1.add_status("exposed", 2)
	mm.rng.seed = _fire_seed()
	cr.play_card(0, CardDB.get_by_id("execution"))
	result = cr.resolve_pending("redirect_target")
	_check(result["cancelled"] and result["cancel_reason"] == "redirected" and not result["executed"], "redirect target cancels execution")
	_check(mm.round_active and p1.hp == 20, "redirected execution leaves the target alive")

	# take cover is a valid reaction opportunity but cannot stop execution.
	c = _new_combat()
	mm = c["mm"]
	cr = c["cr"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["execution"])
	p1.add_status("marked", 2)
	mm.rng.seed = _fire_seed()
	cr.play_card(0, CardDB.get_by_id("execution"))
	result = cr.resolve_pending("take_cover")
	_check(result["executed"] and mm.last_round_reason == MatchManager.RoundEndReason.EXECUTION, "take cover does not stop execution")

	# A jammed weapon stops execution before the shot.
	c = _new_combat()
	mm = c["mm"]
	cr = c["cr"]
	p0 = c["p0"]
	p1 = c["p1"]
	_hand(p0, ["execution"])
	p1.add_status("marked", 2)
	mm.rng.seed = _jam_seed()
	cr.play_card(0, CardDB.get_by_id("execution"))
	result = cr.resolve_pending()
	_check(result["jammed"] and not result["executed"], "a jam prevents execution")
	_check(p1.hp == 20 and mm.round_active and p0.ammo == 3, "jammed execution keeps target alive and ammo intact")
	_check(p0.energy == 0, "jammed execution loses 1 extra energy (clamped at 0)")

func _test_round_end_by_damage() -> void:
	_logger.clear()
	var c := _new_combat()
	var mm: MatchManager = c["mm"]
	var tm: TurnManager = c["tm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	p1.hp = 3
	_hand(p0, ["standard_shot"])
	mm.rng.seed = _fire_seed()
	var result := _play(c, 0, "standard_shot")
	_check(p1.hp == 0 and result["round_ended"], "lethal damage ends the round")
	_check(not mm.round_active and mm.last_round_winner_id == "player_0" and mm.last_round_reason == MatchManager.RoundEndReason.HP_ZERO, "winner and reason recorded for HP zero")
	_check(tm.phase == TurnManager.TurnPhase.IDLE, "turn manager is idle after the round ends")
	result = c["cr"].play_card(0, CardDB.get_by_id("trench"))
	_check(not result["ok"], "no card can be played after the round ends")

	# Shield prevents defeat.
	c = _new_combat()
	mm = c["mm"]
	p0 = c["p0"]
	p1 = c["p1"]
	p1.hp = 2
	p1.shield = 10
	_hand(p0, ["standard_shot"])
	mm.rng.seed = _fire_seed()
	result = _play(c, 0, "standard_shot")
	_check(p1.hp == 2 and mm.round_active and not result["round_ended"], "shield keeps the target alive")

func _test_operation_coverage() -> void:
	var missing: Array = []
	for card in CardDB.all():
		for effect in card.effects:
			var op := str(effect.get("op", ""))
			if not (op in CombatResolver.HANDLED_OPS):
				missing.append("%s:%s" % [card.id, op])
	_check(missing.is_empty(), "every card effect op is handled by CombatResolver: %s" % str(missing))
	# Every card can be played in a clean test setup (rejected only for game rules, never for parse errors).
	_check(CombatResolver.HANDLED_OPS.size() == CardData.EFFECT_OPS.size(), "resolver covers all effect ops from CardData")
