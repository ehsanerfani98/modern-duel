extends SceneTree
## Phase 8 check: StatusEffectManager (six statuses and visible equipment).
## Run: godot --headless --path . --script tests/test_phase8_status.gd

const NORMAL := CardData.AttackLevel.NORMAL
const ENHANCED := CardData.AttackLevel.ENHANCED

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

func _base_match(seed_value: int = 1234) -> MatchManager:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(seed_value)
	mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
	mm.set_first_starter(0)
	mm.begin_round()
	return mm

func _setup(seed_value: int = 1234) -> Dictionary:
	var mm := _base_match(seed_value)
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

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _base(card_id: String, seed_value: int = 10) -> int:
	var card := CardDB.get_by_id(card_id)
	return _rng(seed_value).randi_range(card.damage_min, card.damage_max)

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
		print("PHASE8 CHECK: FAIL(no logger)")
		quit(1)
		return
	_test_definitions()
	_test_apply_refresh_remove_and_view()
	_test_marked_effects()
	_test_wounded_effects()
	_test_stunned_effects()
	_test_covered_effects()
	_test_exposed_effects()
	_test_poison_and_expiry_with_turn_manager()
	_test_equipment()
	_test_resolver_integration()
	_test_all_statuses_reachable()
	print("PHASE8 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_definitions() -> void:
	var ids := StatusEffectManager.all_status_ids()
	var sorted_ids: Array = []
	for status_id in ids:
		sorted_ids.append(status_id)
	sorted_ids.sort()
	var expected: Array = []
	for status_id in CardData.STATUS_IDS:
		expected.append(status_id)
	expected.sort()
	_check(sorted_ids == expected and sorted_ids.size() == 6, "exactly the six statuses are defined")
	_check(sorted_ids == ["covered", "exposed", "marked", "poisoned", "stunned", "wounded"], "the six status ids are Marked, Wounded, Stunned, Covered, Poisoned, Exposed")
	for status_id in ["marked", "wounded", "stunned", "covered", "poisoned", "exposed"]:
		var def := StatusEffectManager.definition(status_id)
		_check(StatusEffectManager.is_valid_status(status_id), "%s is valid" % status_id)
		_check(str(def.get("label", "")) != "", "%s has a display label" % status_id)
		_check(int(def.get("default_duration", 0)) > 0, "%s has a positive duration" % status_id)
		_check(str(def.get("activates_on", "")) != "", "%s has an activation condition" % status_id)
		_check(str(def.get("removes_when", "")) != "", "%s has a removal condition" % status_id)
	_check(StatusEffectManager.effect_timing("poisoned") == StatusSettings.EFFECT_TURN_START, "poisoned acts at the owner turn start")
	_check(StatusEffectManager.effect_timing("covered") == StatusSettings.EFFECT_PASSIVE, "covered is passive")
	_check(int(StatusEffectManager.definition("poisoned").get("turn_start_damage", 0)) == 1, "poison deals 1 damage per turn from data")
	_check(not StatusEffectManager.is_valid_status("frozen"), "unknown status is invalid")
	_check(StatusEffectManager.definition("frozen").is_empty(), "unknown status has no definition")
	_check(StatusEffectManager.default_duration("marked") == 2, "marked default duration is 2")

func _test_apply_refresh_remove_and_view() -> void:
	_logger.clear()
	var p := PlayerState.new("player_0", "تست")
	var result := StatusEffectManager.apply_status(p, "marked", 2)
	_check(result["ok"] and int(result["turns"]) == 2 and not result["refreshed"], "apply_status adds marked for 2 turns")
	_check(p.has_status("marked") and p.status_turns("marked") == 2, "status stored on the player")
	result = StatusEffectManager.apply_status(p, "marked", 1)
	_check(result["ok"] and int(result["turns"]) == 2 and result["refreshed"], "weaker re-apply keeps the longer duration")
	result = StatusEffectManager.apply_status(p, "marked", 3)
	_check(int(result["turns"]) == 3 and p.status_turns("marked") == 3, "stronger re-apply extends the duration")
	var before_logs: int = _logger.get_entries(true).size()
	result = StatusEffectManager.apply_status(p, "frozen", 2)
	_check(not result["ok"] and not p.has_status("frozen"), "unknown status is rejected")
	result = StatusEffectManager.apply_status(p, "wounded", 0)
	_check(not result["ok"] and not p.has_status("wounded"), "zero duration is rejected")
	result = StatusEffectManager.apply_status(null, "marked", 2)
	_check(not result["ok"], "null target is rejected")
	_check(_logger.get_entries(true).size() == before_logs, "rejected status writes no log")

	var logs := _entries_of_type("status")
	_check(logs.size() == 3, "each applied status is logged")
	if logs.size() == 3:
		_check(logs[0]["hidden"] == false and logs[0]["data"].get("status") == "marked" and int(logs[0]["data"].get("turns", 0)) == 2, "status log holds the status and turns")
		_check(logs[1]["data"].get("refreshed") == true, "refresh is recorded in the log")

	StatusEffectManager.apply_status(p, "wounded", 2, "بازیکن ۱", "player_0", "bayonet_strike")
	var view: Array = StatusEffectManager.get_status_view(p)
	_check(view.size() == 2, "status view lists active statuses")
	_check(view[0]["id"] == "marked" and view[0]["label"] == StatusEffectManager.display_name("marked") and int(view[0]["turns"]) == 3, "status view shows marked with label and turns")
	_check(view[1]["id"] == "wounded" and view[1]["timing"] == StatusSettings.EFFECT_PASSIVE, "status view shows wounded timing")
	var pub := p.get_public_view()
	_check(pub["statuses"].has("marked") and pub["statuses"].has("wounded"), "public view includes statuses")
	_check(p.get_owner_view()["statuses"].has("marked"), "owner view includes statuses")

	_check(StatusEffectManager.remove_status(p, "marked") and not p.has_status("marked"), "remove_status removes the status")
	_check(not StatusEffectManager.remove_status(p, "marked"), "removing a missing status returns false")
	_check(_entries_of_type("status_removed").size() == 1, "removed status is logged")
	_check(StatusEffectManager.get_status_view(null).is_empty(), "null status view is empty")

func _test_marked_effects() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var target := PlayerState.new("t", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var execution := CardDB.get_by_id("execution")
	StatusEffectManager.apply_status(target, "marked", 2)
	_check(target.is_vulnerable() and StatusEffectManager.is_vulnerable(target), "marked makes the target vulnerable")

	var calc := DamageCalculator.compute_attack(att, target, aimed, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.MARKED_ENHANCED_BONUS, "marked adds +2 to an enhanced attack")
	_check(calc["combos"] == ["mark_shot"], "marked target enables the mark_shot combo")
	_check(int(calc["final"]) == _base("aimed_shot") + CombatSettings.MARKED_ENHANCED_BONUS + CombatSettings.COMBO_MARK_SHOT_BONUS, "enhanced attack on marked target gets status and combo bonus")

	calc = DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == 0, "marked gives no status bonus to a normal attack")
	_check(int(calc["final"]) == _base("standard_shot") + CombatSettings.COMBO_MARK_SHOT_BONUS, "normal shot on marked target only gets the combo bonus")

	calc = DamageCalculator.compute_attack(att, target, execution, _rng(10))
	_check(calc["executed"] and not calc["cancelled"], "marked target can be executed")

	_check(StatusEffectManager.attack_status_bonus(target, ENHANCED) == CombatSettings.MARKED_ENHANCED_BONUS, "status bonus helper for enhanced")
	_check(StatusEffectManager.attack_status_bonus(target, NORMAL) == 0, "status bonus helper for normal")
	StatusEffectManager.tick_turn_end(target)
	_check(target.has_status("marked") and target.status_turns("marked") == 1, "marked ticks down to 1")
	StatusEffectManager.tick_turn_end(target)
	_check(not target.has_status("marked") and not StatusEffectManager.is_vulnerable(target), "marked expires after its duration")
	calc = DamageCalculator.compute_attack(att, target, aimed, _rng(10))
	_check(int(calc["status_bonus"]) == 0 and calc["combos"].is_empty(), "expired marked gives no bonus")
	calc = DamageCalculator.compute_attack(att, target, execution, _rng(10))
	_check(not calc["executed"] and calc["cancel_reason"] == "target_not_vulnerable", "execution fails after marked expires")

func _test_wounded_effects() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var target := PlayerState.new("t", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var bayonet := CardDB.get_by_id("bayonet_strike")
	StatusEffectManager.apply_status(target, "wounded", 2)
	var calc := DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.WOUNDED_NORMAL_BONUS, "wounded adds +2 to a normal attack")
	_check(int(calc["final"]) == _base("standard_shot") + CombatSettings.WOUNDED_NORMAL_BONUS, "wounded normal attack final damage")
	calc = DamageCalculator.compute_attack(att, target, bayonet, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.WOUNDED_NORMAL_BONUS and int(calc["final"]) == _base("bayonet_strike") + CombatSettings.WOUNDED_NORMAL_BONUS, "wounded adds +2 to melee normal attacks")
	calc = DamageCalculator.compute_attack(att, target, aimed, _rng(10))
	_check(int(calc["status_bonus"]) == 0 and int(calc["final"]) == _base("aimed_shot"), "wounded gives no bonus to an enhanced attack")
	StatusEffectManager.tick_turn_end(target)
	StatusEffectManager.tick_turn_end(target)
	_check(not target.has_status("wounded"), "wounded expires after 2 turns")
	calc = DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == 0, "expired wounded gives no bonus")

func _test_stunned_effects() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var rm: ReactionManager = c["rm"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	StatusEffectManager.apply_status(p1, "stunned", 1)
	_check(StatusEffectManager.blocks_reactions(p1), "stunned blocks reactions")
	_check(not p1.can_react(), "stunned player has no reaction")
	p1.reset_reactions()
	_check(not p1.can_react(), "reaction reset does not clear stunned")
	_hand(p0, ["standard_shot"])
	_hand(p1, ["dodge"])
	mm.rng.seed = 7
	c["cr"].play_card(0, CardDB.get_by_id("standard_shot"))
	_check(rm.is_window_open(), "window still opens against a stunned defender")
	_check(rm.available_reactions().is_empty(), "stunned defender has no available reaction")
	var result: Dictionary = rm.react("dodge")
	_check(not result["ok"] and result["reason"] == "stunned", "stunned reaction is rejected")
	rm.pass_reaction()

	var expired := StatusEffectManager.tick_turn_end(p1)
	_check(expired == ["stunned"], "tick_turn_end reports the expired stunned")
	_check(not p1.has_status("stunned") and not StatusEffectManager.blocks_reactions(p1), "stunned expires after its duration")
	_check(p1.can_react(), "reaction is available again after stunned expires")
	_check(_entries_of_type("status_expired").size() == 1, "expiry is logged")

func _test_covered_effects() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var target := PlayerState.new("t", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var bayonet := CardDB.get_by_id("bayonet_strike")
	_check(StatusEffectManager.covered_reduction(true, target) == 0, "no covered means no reduction")
	StatusEffectManager.apply_status(target, "covered", 2)
	_check(StatusEffectManager.covered_reduction(true, target) == CombatSettings.COVERED_DIRECT_REDUCTION, "covered reduces direct attacks by 2")
	_check(StatusEffectManager.covered_reduction(false, target) == 0, "covered does not reduce melee")
	_check(StatusEffectManager.covered_reduction(true, target, true) == 0, "ignore_covered skips the reduction")

	var calc := DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["covered_reduction"]) == 2 and int(calc["final"]) == _base("standard_shot") - 2, "covered lowers a direct shot by 2")
	calc = DamageCalculator.compute_attack(att, target, bayonet, _rng(10))
	_check(int(calc["covered_reduction"]) == 0 and int(calc["final"]) == _base("bayonet_strike"), "covered leaves melee untouched")
	StatusEffectManager.apply_status(target, "marked", 2)
	calc = DamageCalculator.compute_attack(att, target, aimed, _rng(10))
	_check(int(calc["covered_reduction"]) == 2, "covered also reduces an enhanced direct shot")
	target.add_status("exposed", 2)
	calc = DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["covered_reduction"]) == 0 and calc["ignore_covered"], "sabotage combo ignores covered")
	StatusEffectManager.remove_status(target, "covered")
	calc = DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["covered_reduction"]) == 0, "removed covered stops the reduction")

func _test_exposed_effects() -> void:
	var att := PlayerState.new("a", "مهاجم")
	var target := PlayerState.new("t", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	var aimed := CardDB.get_by_id("aimed_shot")
	var bayonet := CardDB.get_by_id("bayonet_strike")
	var execution := CardDB.get_by_id("execution")
	StatusEffectManager.apply_status(target, "exposed", 2)
	_check(target.is_vulnerable() and StatusEffectManager.is_vulnerable(target), "exposed makes the target vulnerable")
	var calc := DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.EXPOSED_BONUS, "exposed adds +2 to attacks")
	_check(calc["combos"] == ["sabotage_shot"], "exposed target enables the sabotage_shot combo")
	_check(int(calc["final"]) == _base("standard_shot") + CombatSettings.EXPOSED_BONUS + CombatSettings.COMBO_SABOTAGE_SHOT_BONUS, "exposed shot final damage")
	calc = DamageCalculator.compute_attack(att, target, bayonet, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.EXPOSED_BONUS and int(calc["final"]) == _base("bayonet_strike") + CombatSettings.EXPOSED_BONUS, "exposed adds +2 to melee attacks")
	calc = DamageCalculator.compute_attack(att, target, aimed, _rng(10))
	_check(int(calc["status_bonus"]) == CombatSettings.EXPOSED_BONUS, "exposed adds +2 to enhanced attacks")
	_check(calc["combos"] == ["sabotage_shot"] and int(calc["final"]) == _base("aimed_shot") + CombatSettings.EXPOSED_BONUS + CombatSettings.COMBO_SABOTAGE_SHOT_BONUS, "exposed enhanced shot also gets the sabotage combo")
	calc = DamageCalculator.compute_attack(att, target, execution, _rng(10))
	_check(calc["executed"], "exposed target can be executed")
	StatusEffectManager.remove_status(target, "exposed")
	calc = DamageCalculator.compute_attack(att, target, standard, _rng(10))
	_check(int(calc["status_bonus"]) == 0 and int(calc["final"]) == _base("standard_shot"), "removed exposed gives no bonus")

func _test_poison_and_expiry_with_turn_manager() -> void:
	_logger.clear()
	var mm := _base_match()
	var tm := TurnManager.new()
	tm.attach(mm)
	var p0 := mm.players[0]
	var p1 := mm.players[1]
	StatusEffectManager.apply_status(p0, "poisoned", 2)
	_check(tm.begin_first_turn() and tm.phase == TurnManager.TurnPhase.MAIN, "turn 1 starts")
	_check(p0.hp == 19, "poison deals 1 damage at turn start")
	_check(p0.status_turns("poisoned") == 2, "poison duration is not reduced at turn start")
	_check(_entries_of_type("status").size() == 2, "poison tick is logged")
	var poison_logs := _entries_of_type("status")
	if poison_logs.size() >= 2:
		var last: Dictionary = poison_logs.back()
		_check(last["data"].get("status") == "poisoned" and int(last["data"].get("damage", 0)) == 1, "poison log holds status and damage")
		_check(last["hidden"] == false, "poison log is public")

	_check(tm.end_turn(), "player 0 ends turn 1")
	_check(p0.status_turns("poisoned") == 1, "poison ticks down at the owner's turn end")
	_check(p1.status_turns("poisoned") == 0, "opponent has no poison")
	_check(tm.end_turn(), "player 1 ends turn 2")
	_check(tm.active_player_index == 0 and tm.turn_index == 3, "player 0 turn 3 starts")
	_check(p0.hp == 18, "poison hits again at the next turn start")
	_check(p0.status_turns("poisoned") == 1, "poison still has 1 turn at start")
	_check(tm.end_turn(), "player 0 ends turn 3")
	_check(not p0.has_status("poisoned"), "poison expires after its second turn end")
	var expired := _entries_of_type("status_expired")
	_check(expired.size() == 1 and expired[0]["data"].get("status") == "poisoned", "poison expiry is logged")
	_check(tm.end_turn(), "player 1 ends turn 4")
	_check(tm.active_player_index == 0 and tm.turn_index == 5, "player 0 turn 5 starts")
	_check(p0.hp == 18, "no poison damage after expiry")
	_check(_entries_of_type("status").size() == 3, "no third poison tick after expiry")

	# Opponent statuses do not tick on the other player's turn end.
	mm.players[1].add_status("marked", 1)
	mm.players[0].add_status("covered", 2)
	_check(tm.end_turn(), "player 0 ends turn 5")
	_check(p1.status_turns("marked") == 1, "opponent status does not tick at player 0's turn end")
	_check(p0.status_turns("covered") == 1, "owner status ticks at own turn end")
	_check(tm.end_turn(), "player 1 ends turn 6")
	_check(not p1.has_status("marked"), "opponent status expires at its own turn end")
	_check(p0.status_turns("covered") == 1, "covered still active during opponent turn")

	# Null safety for tick helpers.
	_check(StatusEffectManager.tick_turn_start(null).get("damage", -1) == 0, "tick_turn_start handles null")
	_check(StatusEffectManager.tick_turn_end(null).is_empty(), "tick_turn_end handles null")

func _test_equipment() -> void:
	_logger.clear()
	var p := PlayerState.new("player_0", "تست")
	_check(not StatusEffectManager.has_equipment(p, "scope"), "no equipment at start")
	_check(StatusEffectManager.install_equipment(p, "scope", 0), "scope installs")
	_check(StatusEffectManager.has_equipment(p, "scope"), "scope is installed")
	_check(not StatusEffectManager.install_equipment(p, "scope", 0), "duplicate equipment is rejected")
	_check(not StatusEffectManager.install_equipment(p, "laser", 0), "unknown equipment is rejected")
	_check(not StatusEffectManager.install_equipment(null, "scope"), "null player is rejected")
	_check(not StatusEffectManager.is_valid_equipment("laser"), "unknown equipment id is invalid")
	_check(p.equipment == ["scope"], "equipment stored on the player")
	_check(p.get_public_view()["equipment"] == ["scope"], "equipment is in the public view")
	_check(p.get_owner_view()["equipment"] == ["scope"], "equipment is in the owner view")
	_check(StatusEffectManager.equipment_labels(p) == [StatusEffectManager.equipment_display_name("scope")], "equipment labels use display names")
	_check(_entries_of_type("equipment").size() == 1, "installing equipment is logged publicly")

	_check(StatusEffectManager.install_equipment(p, "armor", 0), "armor installs")
	_check(p.equipment == ["scope", "armor"], "both items are installed")
	_check(StatusEffectManager.equipment_damage_bonus(p) == 1 and StatusEffectManager.equipment_damage_reduction(p) == 1, "equipment modifiers come from data")
	_check(StatusEffectManager.equipment_labels(p).size() == 2, "two equipment labels")

	# DamageCalculator uses the equipment data.
	var att := PlayerState.new("a", "مهاجم")
	var def := PlayerState.new("d", "هدف")
	var standard := CardDB.get_by_id("standard_shot")
	StatusEffectManager.install_equipment(att, "scope")
	StatusEffectManager.install_equipment(def, "armor")
	var calc := DamageCalculator.compute_attack(att, def, standard, _rng(10))
	_check(int(calc["equipment_bonus"]) == 1 and int(calc["final"]) == _base("standard_shot"), "scope +1 and armor -1 cancel out")
	calc = DamageCalculator.compute_attack(att, PlayerState.new("clean", "تمیز"), standard, _rng(10))
	_check(int(calc["equipment_bonus"]) == 1 and int(calc["final"]) == _base("standard_shot") + 1, "scope adds +1 damage")
	calc = DamageCalculator.compute_attack(PlayerState.new("plain", "ساده"), def, standard, _rng(10))
	_check(int(calc["equipment_reduction"]) == 1 and int(calc["final"]) == _base("standard_shot") - 1, "armor subtracts 1 damage")

	_check(StatusEffectManager.remove_equipment(p, "scope", "test"), "scope removes")
	_check(not StatusEffectManager.has_equipment(p, "scope") and p.equipment == ["armor"], "removed scope leaves armor")
	_check(not StatusEffectManager.remove_equipment(p, "scope"), "removing missing equipment returns false")
	_check(_entries_of_type("equipment_removed").size() == 1, "removing equipment is logged")
	_check(StatusEffectManager.equipment_damage_bonus(p) == 0 and StatusEffectManager.equipment_damage_reduction(p) == 1, "modifiers update after removal")
	_check(StatusEffectManager.equipment_damage_bonus(null) == 0 and StatusEffectManager.equipment_damage_reduction(null) == 0, "null equipment modifiers are zero")
	_check(StatusEffectManager.equipment_labels(null).is_empty(), "null equipment labels are empty")
	p.reset_for_round()
	_check(p.equipment.is_empty(), "round reset clears equipment")

func _test_resolver_integration() -> void:
	_logger.clear()
	var c := _setup()
	var mm: MatchManager = c["mm"]
	var cr: CombatResolver = c["cr"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p0, ["mark_target", "bayonet_strike"])
	var result: Dictionary = cr.play_card(0, CardDB.get_by_id("mark_target"))
	if result.get("pending", false):
		result = cr.resolve_pending()
	_check(p1.has_status("marked") and p1.status_turns("marked") == 2, "resolver applies marked through StatusEffectManager")
	_check(int(result["statuses_applied"][0]["turns"]) == 2, "resolver reports the applied duration")
	_check(_entries_of_type("status").size() == 1, "resolver status write is logged once")
	mm.rng.seed = 10
	c["rm"].pass_reaction()
	result = cr.play_card(0, CardDB.get_by_id("bayonet_strike"))
	if result.get("pending", false):
		result = c["rm"].pass_reaction()["result"]
	_check(p1.has_status("wounded") and p1.status_turns("wounded") == 2, "bayonet applies wounded through StatusEffectManager")
	_check(_entries_of_type("status").size() == 2, "second status write logged once")
	var view: Array = StatusEffectManager.get_status_view(p1)
	_check(view.size() == 2, "target has two active statuses")
	var pub_statuses: Dictionary = p1.get_public_view()["statuses"]
	_check(pub_statuses.has("marked") and pub_statuses.has("wounded"), "statuses are public information")
	_check(not p1.get_public_view().has("ammo"), "public view still hides ammo")
	_check(p0.energy == 1, "mark (1) + bayonet (1) cost 2 energy")

func _test_all_statuses_reachable() -> void:
	var from_cards := {}
	for card in CardDB.all():
		for effect in card.effects:
			if str(effect.get("op", "")) == "status":
				from_cards[str(effect.get("status", ""))] = true
	var missing: Array = []
	for status_id in CardData.STATUS_IDS:
		if not from_cards.has(status_id):
			missing.append(status_id)
	_check(missing.is_empty(), "every status can be applied by a card: %s" % str(missing))
	_check(CombatResolver.HANDLED_OPS.has("status"), "resolver handles the status op")
