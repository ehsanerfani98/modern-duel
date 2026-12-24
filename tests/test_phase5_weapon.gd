extends SceneTree
## Phase 5 check: WeaponManager (ammo, reload, jamming).
## Uses controlled RNG seeds so every jam chance threshold is tested exactly.
## Run: godot --headless --path . --script tests/test_phase5_weapon.gd

const HEALTHY := PlayerState.WeaponState.HEALTHY
const DAMAGED := PlayerState.WeaponState.DAMAGED
const TAMPERED := PlayerState.WeaponState.TAMPERED

var _failures := 0
var _logger: Node

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _first_randf(seed_value: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.randf()

## Returns a seed whose first randf() value is inside [low, high).
func _seed_in_range(low: float, high: float) -> int:
	for s in range(1, 5000):
		var value := _first_randf(s)
		if value >= low and value < high:
			return s
	return -1

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _make_player(energy: int = 3, ammo: int = 3, weapon_state: int = HEALTHY) -> PlayerState:
	var p := PlayerState.new("player_0", "بازیکن ۱")
	p.energy = energy
	p.ammo = ammo
	p.weapon_state = weapon_state
	return p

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
		print("PHASE5 CHECK: FAIL(no logger)")
		quit(1)
		return
	_test_jam_chances()
	_test_jam_thresholds()
	_test_jam_effect()
	_test_successful_shot_and_empty_magazine()
	_test_modifiers_and_repair_cards()
	_test_reload_amounts()
	_test_reload_card_effects()
	_test_hidden_and_public_logs()
	_test_weapon_views()
	print("PHASE5 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_jam_chances() -> void:
	_check(is_equal_approx(WeaponManager.base_jam_chance(_make_player(3, 3, HEALTHY)), 0.05), "healthy base jam chance is 5%")
	_check(is_equal_approx(WeaponManager.base_jam_chance(_make_player(3, 3, DAMAGED)), 0.20), "damaged base jam chance is 20%")
	_check(is_equal_approx(WeaponManager.base_jam_chance(_make_player(3, 3, TAMPERED)), 0.35), "tampered base jam chance is 35%")
	_check(int(WeaponSettings.BASE_JAM_CHANCES[TAMPERED] * 100.0) == 35, "jam chances come from WeaponSettings data")
	_check(WeaponManager.weapon_state_from_string("healthy") == HEALTHY, "state string healthy")
	_check(WeaponManager.weapon_state_from_string("DAMAGED") == DAMAGED, "state string DAMAGED")
	_check(WeaponManager.weapon_state_from_string("tampered") == TAMPERED, "state string tampered")
	_check(WeaponManager.weapon_state_from_string("broken") == -1, "unknown state string rejected")
	var p := _make_player()
	_check(WeaponManager.jam_chance(p) == 0.05, "jam chance without modifiers equals base")

func _test_jam_thresholds() -> void:
	# First randf() in [0, 0.05): every state jams.
	var s_low := _seed_in_range(0.0, 0.05)
	# [0.05, 0.20): only damaged and tampered jam.
	var s_mid1 := _seed_in_range(0.05, 0.20)
	# [0.20, 0.35): only tampered jams.
	var s_mid2 := _seed_in_range(0.20, 0.35)
	# [0.35, 1.0): nobody jams.
	var s_high := _seed_in_range(0.35, 1.0)
	_check(s_low > 0 and s_mid1 > 0 and s_mid2 > 0 and s_high > 0, "found controlled seeds for every band")
	if s_low <= 0 or s_mid1 <= 0 or s_mid2 <= 0 or s_high <= 0:
		return

	_logger.clear()
	_check(WeaponManager.attempt_shot(_make_player(3, 3, HEALTHY), _rng(s_low)) == WeaponManager.ShotResult.JAMMED, "healthy jams below 5%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, DAMAGED), _rng(s_low)) == WeaponManager.ShotResult.JAMMED, "damaged jams below 5%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, TAMPERED), _rng(s_low)) == WeaponManager.ShotResult.JAMMED, "tampered jams below 5%")

	_check(WeaponManager.attempt_shot(_make_player(3, 3, HEALTHY), _rng(s_mid1)) == WeaponManager.ShotResult.FIRED, "healthy fires at 5%..20% (not jam)")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, DAMAGED), _rng(s_mid1)) == WeaponManager.ShotResult.JAMMED, "damaged jams at 5%..20%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, TAMPERED), _rng(s_mid1)) == WeaponManager.ShotResult.JAMMED, "tampered jams at 5%..20%")

	_check(WeaponManager.attempt_shot(_make_player(3, 3, HEALTHY), _rng(s_mid2)) == WeaponManager.ShotResult.FIRED, "healthy fires at 20%..35%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, DAMAGED), _rng(s_mid2)) == WeaponManager.ShotResult.FIRED, "damaged fires at 20%..35% (not jam)")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, TAMPERED), _rng(s_mid2)) == WeaponManager.ShotResult.JAMMED, "tampered jams at 20%..35%")

	_check(WeaponManager.attempt_shot(_make_player(3, 3, HEALTHY), _rng(s_high)) == WeaponManager.ShotResult.FIRED, "healthy fires above 35%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, DAMAGED), _rng(s_high)) == WeaponManager.ShotResult.FIRED, "damaged fires above 35%")
	_check(WeaponManager.attempt_shot(_make_player(3, 3, TAMPERED), _rng(s_high)) == WeaponManager.ShotResult.FIRED, "tampered fires above 35%")

func _test_jam_effect() -> void:
	_logger.clear()
	var p := _make_player(3, 3, TAMPERED)
	var result := WeaponManager.attempt_shot(p, _rng(_seed_in_range(0.0, 0.35)))
	_check(result == WeaponManager.ShotResult.JAMMED, "tampered weapon jams with a low roll")
	_check(p.ammo == 3, "jam consumes no ammo")
	_check(p.energy == 2, "jam loses 1 energy")
	_check(p.jam_count == 1, "jam status is recorded on the player")
	var jams := _entries_of_type(WeaponManager.EVENT_JAM)
	_check(jams.size() == 1, "jam is logged")
	if jams.size() == 1:
		_check(jams[0]["hidden"] == false and jams[0]["actor"] == "player_0", "jam log is public and owned by the player")
		_check(int(jams[0]["data"].get("energy_lost", -1)) == 1, "jam log records 1 lost energy")
		_check(not jams[0]["data"].has("ammo") and not jams[0]["data"].has("added"), "jam log has no ammo data")
	_check(_entries_of_type(WeaponManager.EVENT_SHOT).is_empty(), "jam records no shot")
	_check(_entries_of_type(WeaponManager.EVENT_JAM, true).size() == 1, "no hidden jam entry")

	# Energy cannot go below zero on a jam.
	p = _make_player(0, 3, TAMPERED)
	_check(WeaponManager.attempt_shot(p, _rng(_seed_in_range(0.0, 0.35))) == WeaponManager.ShotResult.JAMMED, "second jam happens")
	_check(p.energy == 0, "energy loss clamps at 0")
	_check(p.ammo == 3 and p.jam_count == 1, "ammo and jam count still correct at 0 energy")

	# A second jam accumulates the counter.
	p = _make_player(3, 3, TAMPERED)
	var jam_seed := _seed_in_range(0.0, 0.35)
	WeaponManager.attempt_shot(p, _rng(jam_seed))
	WeaponManager.attempt_shot(p, _rng(jam_seed))
	_check(p.jam_count == 2 and p.energy == 1 and p.ammo == 3, "two jams: energy 1, ammo 3, jam_count 2")

	# Zero chance means no jam roll at all, even with a jam seed.
	_logger.clear()
	var safe := _make_player(3, 3, HEALTHY)
	WeaponManager.add_jam_modifier(safe, -0.10, 3)
	_check(WeaponManager.jam_chance(safe) == 0.0, "oil on a healthy weapon lowers jam chance to 0")
	_check(WeaponManager.attempt_shot(safe, _rng(_seed_in_range(0.0, 0.05))) == WeaponManager.ShotResult.FIRED, "0% jam chance never jams")
	_check(safe.ammo == 2 and safe.energy == 3, "0% jam shot spends ammo only")

	# Clamping: big negative and big positive modifiers.
	var clamped_low := _make_player(3, 3, HEALTHY)
	WeaponManager.add_jam_modifier(clamped_low, -0.5, 1)
	_check(WeaponManager.jam_chance(clamped_low) == 0.0, "jam chance clamps at 0")
	var clamped_high := _make_player(3, 3, TAMPERED)
	WeaponManager.add_jam_modifier(clamped_high, 0.9, 1)
	_check(WeaponManager.jam_chance(clamped_high) == 1.0, "jam chance clamps at 1")
	_check(WeaponManager.attempt_shot(clamped_high, _rng(_seed_in_range(0.99, 1.0))) == WeaponManager.ShotResult.JAMMED, "100% jam chance always jams")

func _test_successful_shot_and_empty_magazine() -> void:
	_logger.clear()
	var high_seed := _seed_in_range(0.35, 1.0)
	var p := _make_player(3, 3, HEALTHY)
	_check(WeaponManager.attempt_shot(p, _rng(high_seed)) == WeaponManager.ShotResult.FIRED, "first shot fires")
	_check(p.ammo == 2 and p.energy == 3 and p.jam_count == 0, "successful shot spends 1 ammo and no energy")
	var shots := _entries_of_type(WeaponManager.EVENT_SHOT)
	_check(shots.size() == 1, "successful shot is logged")
	if shots.size() == 1:
		_check(shots[0]["hidden"] == false, "shot log is public")
		_check(not shots[0]["data"].has("ammo"), "shot log does not reveal ammo")
		_check(not str(shots[0]["text"]).contains("2"), "shot log text has no ammo number")
	_check(_entries_of_type(WeaponManager.EVENT_JAM).is_empty(), "no jam logged on success")

	_check(WeaponManager.attempt_shot(p, _rng(high_seed)) == WeaponManager.ShotResult.FIRED, "second shot fires")
	_check(WeaponManager.attempt_shot(p, _rng(high_seed)) == WeaponManager.ShotResult.FIRED, "third shot fires")
	_check(p.ammo == 0, "magazine is empty after 3 shots")
	_check(not WeaponManager.can_fire(p), "empty magazine cannot fire")

	var energy_before := p.energy
	var logs_before: int = _logger.get_entries(true).size()
	# Even a tampered jam seed does nothing when the magazine is empty.
	p.weapon_state = TAMPERED
	_check(WeaponManager.attempt_shot(p, _rng(_seed_in_range(0.0, 0.35))) == WeaponManager.ShotResult.NO_AMMO, "empty magazine returns NO_AMMO")
	_check(p.ammo == 0 and p.energy == energy_before and p.jam_count == 0, "NO_AMMO changes nothing")
	_check(_logger.get_entries(true).size() == logs_before, "NO_AMMO writes no log")
	_check(WeaponManager.attempt_shot(null, _rng(high_seed)) == WeaponManager.ShotResult.INVALID, "null player is rejected")
	_check(WeaponManager.attempt_shot(_make_player(), null) == WeaponManager.ShotResult.INVALID, "null rng is rejected")

func _test_modifiers_and_repair_cards() -> void:
	_logger.clear()
	var high_seed := _seed_in_range(0.35, 1.0)
	var rng := _rng(high_seed)

	# weapon_repair: tampered -> healthy, jam chance goes back to 5%.
	var p := _make_player(3, 0, TAMPERED)
	_check(WeaponManager.jam_chance(p) == 0.35, "tampered starts at 35%")
	var repair := CardDB.get_by_id("weapon_repair")
	var result := WeaponManager.apply_equipment_card(p, repair, rng)
	_check(result["applied"] and result["state_changed"], "weapon_repair applies and changes the state")
	_check(p.weapon_state == HEALTHY and WeaponManager.jam_chance(p) == 0.05, "weapon_repair sets weapon healthy (5%)")
	var state_logs := _entries_of_type(WeaponManager.EVENT_WEAPON_STATE)
	_check(state_logs.size() == 1 and state_logs[0]["data"].get("state") == "healthy", "repair is logged")
	# Repair on an already healthy weapon applies but does not count as a state change.
	result = WeaponManager.apply_equipment_card(p, repair, rng)
	_check(result["applied"] and not result["state_changed"] and p.weapon_state == HEALTHY, "repair on healthy weapon is a no-op state change")

	# weapon_oil: -10% for 3 turns. Damaged 20% -> 10%; tampered 35% -> 25%.
	p = _make_player(3, 3, DAMAGED)
	result = WeaponManager.apply_equipment_card(p, CardDB.get_by_id("weapon_oil"), rng)
	_check(result["applied"] and result["jam_modifier_added"], "weapon_oil applies")
	_check(p.jam_modifiers.size() == 1, "oil adds one timed modifier")
	if p.jam_modifiers.size() == 1:
		_check(is_equal_approx(float(p.jam_modifiers[0]["delta"]), -0.10) and int(p.jam_modifiers[0]["turns"]) == 3, "oil modifier is -10% for 3 turns")
	_check(is_equal_approx(WeaponManager.jam_chance(p), 0.10), "oil lowers damaged jam chance to 10%")
	p.weapon_state = TAMPERED
	_check(is_equal_approx(WeaponManager.jam_chance(p), 0.25), "oil lowers tampered jam chance to 25%")
	# Seed band [0.10, 0.25): a damaged+oil weapon would fire, a tampered+oil weapon jams.
	var band := _seed_in_range(0.10, 0.25)
	var damaged_with_oil := _make_player(3, 3, DAMAGED)
	WeaponManager.add_jam_modifier(damaged_with_oil, -0.10, 3)
	_check(WeaponManager.attempt_shot(damaged_with_oil, _rng(band)) == WeaponManager.ShotResult.FIRED, "oil lets a damaged weapon fire at 10%..25%")
	_check(WeaponManager.attempt_shot(p, _rng(band)) == WeaponManager.ShotResult.JAMMED, "tampered + oil still jams at 10%..25% (25% threshold)")

	# Invalid modifier input.
	_check(not WeaponManager.add_jam_modifier(p, -0.1, 0), "modifier with 0 turns is rejected")
	_check(not WeaponManager.set_weapon_state(p, 99), "unknown weapon state is rejected")
	_check(p.jam_modifiers.size() == 1, "rejected modifier is not stored")

	# Non-equipment cards are left to CombatResolver.
	var before_state := p.weapon_state
	var before_logs: int = _logger.get_entries(true).size()
	result = WeaponManager.apply_equipment_card(p, CardDB.get_by_id("standard_shot"), rng)
	_check(not result["applied"] and p.weapon_state == before_state and p.ammo == 3, "attack card does nothing in apply_equipment_card")
	_check(_logger.get_entries(true).size() == before_logs, "ignored card writes no log")
	_check(not WeaponManager.apply_equipment_card(null, repair, rng)["applied"], "null player is rejected")

	# jam_count resets with the round.
	p.jam_count = 2
	p.reset_for_round()
	_check(p.jam_count == 0 and p.weapon_state == HEALTHY and p.jam_modifiers.is_empty(), "round reset clears jam count, weapon state and modifiers")

func _test_reload_amounts() -> void:
	_logger.clear()
	var seen := {}
	for s in range(1, 301):
		var p := _make_player(3, 0, HEALTHY)
		var added := WeaponManager.reload_weapon(p, _rng(s))
		_check(added >= 1 and added <= 3, "reload 1..3 (seed %d)" % s)
		_check(p.ammo == added, "ammo equals added amount")
		seen[added] = true
	_check(seen.has(1) and seen.has(2) and seen.has(3), "reload produces 1, 2 and 3 bullets")

	# Capacity cap.
	var full := _make_player(3, 3, HEALTHY)
	_check(WeaponManager.free_space(full) == 0, "full magazine has 0 free space")
	_check(WeaponManager.reload_weapon(full, _rng(7)) == 0 and full.ammo == 3, "reload on a full magazine adds nothing")
	var almost := _make_player(3, 2, HEALTHY)
	var added := WeaponManager.reload_weapon(almost, _rng(7))
	_check(added == 1 and almost.ammo == 3, "reload caps at magazine capacity 3")

	# Caps at capacity even when the roll is 3 + bonus.
	var five := _make_player(3, 4, HEALTHY)
	five.magazine_capacity = 5
	_check(WeaponManager.reload_weapon(five, _rng(11), 1, 3, 1.0) == 1 and five.ammo == 5, "bonus reload is capped to custom capacity")

	# Fixed range.
	var fixed := _make_player(3, 0, HEALTHY)
	_check(WeaponManager.reload_weapon(fixed, _rng(3), 2, 2) == 2 and fixed.ammo == 2, "reload honors min=max=2")

	# Bonus bullet: 25% chance for one extra bullet, never above max+1.
	var bonus_seen := {}
	for s in range(1, 301):
		var p := _make_player(3, 0, HEALTHY)
		p.magazine_capacity = 5
		var amount := WeaponManager.reload_weapon(p, _rng(s), 1, 3, 0.25)
		_check(amount >= 1 and amount <= 4, "bonus reload stays in 1..4 (seed %d)" % s)
		bonus_seen[amount] = true
	_check(bonus_seen.has(4), "bonus reload can add a 4th bullet")
	_check(bonus_seen.has(1) and bonus_seen.has(2) and bonus_seen.has(3), "bonus reload still rolls 1..3")

	# Null safety.
	_check(WeaponManager.reload_weapon(null, _rng(1)) == 0, "reload rejects null player")
	_check(WeaponManager.reload_weapon(_make_player(), null) == 0, "reload rejects null rng")

func _test_reload_card_effects() -> void:
	_logger.clear()
	var high_logs_before: int = _logger.get_entries(true).size()
	var p := _make_player(3, 0, HEALTHY)
	var result := WeaponManager.apply_equipment_card(p, CardDB.get_by_id("reload"), _rng(21))
	_check(result["applied"] and int(result["reloaded"]) >= 1 and int(result["reloaded"]) <= 3, "reload card applies 1..3 bullets")
	_check(p.ammo == int(result["reloaded"]), "reload card updates ammo")
	var amount_logs := _entries_of_type(WeaponManager.EVENT_RELOAD_AMOUNT, true)
	_check(amount_logs.size() == 1 and int(amount_logs[0]["data"]["added"]) == int(result["reloaded"]), "reload card logs the hidden amount")
	_check(_entries_of_type(WeaponManager.EVENT_RELOAD).size() == 1, "reload card logs a public reload")
	_check(_logger.get_entries(true).size() == high_logs_before + 2, "reload card writes exactly two log entries")

	# random_reload: free reload with a 25% chance for a bonus bullet.
	var bonus_seen := false
	for s in range(1, 400):
		var q := _make_player(3, 0, HEALTHY)
		q.magazine_capacity = 5
		var res := WeaponManager.apply_equipment_card(q, CardDB.get_by_id("random_reload"), _rng(s))
		var amount := int(res["reloaded"])
		_check(amount >= 1 and amount <= 4, "random_reload stays in 1..4")
		if amount == 4:
			bonus_seen = true
	_check(bonus_seen, "random_reload card applies its 25% bonus bullet")

func _test_hidden_and_public_logs() -> void:
	_logger.clear()
	var p := _make_player(3, 0, HEALTHY)
	WeaponManager.reload_weapon(p, _rng(5))
	WeaponManager.attempt_shot(p, _rng(_seed_in_range(0.35, 1.0)))
	WeaponManager.attempt_shot(p, _rng(_seed_in_range(0.0, 0.35)))
	var public_entries: Array = _logger.get_public_entries()
	var all_entries: Array = _logger.get_entries(true)
	var hidden_count := 0
	for entry in all_entries:
		if entry["hidden"]:
			hidden_count += 1
	_check(hidden_count == 1, "exactly one hidden entry (reload amount)")
	for entry in public_entries:
		_check(not entry["hidden"], "public entries are never hidden")
		if entry["type"] == WeaponManager.EVENT_RELOAD:
			_check(not entry["data"].has("added") and not entry["data"].has("ammo"), "public reload log hides the amount")
		if entry["type"] == WeaponManager.EVENT_JAM or entry["type"] == WeaponManager.EVENT_SHOT:
			_check(not entry["data"].has("ammo"), "public shot/jam log hides ammo")
	var hidden := _entries_of_type(WeaponManager.EVENT_RELOAD_AMOUNT, true)
	_check(hidden.size() == 1 and hidden[0]["hidden"] and hidden[0]["data"].has("added") and hidden[0]["data"].has("ammo"), "hidden entry keeps the reload amount for the owner")

func _test_weapon_views() -> void:
	var p := _make_player(3, 2, DAMAGED)
	p.ammo = 2
	var owner_view := WeaponManager.get_weapon_view(p, true)
	var public_view := WeaponManager.get_weapon_view(p, false)
	_check(owner_view.get("ammo") == 2, "owner weapon view shows ammo")
	_check(not public_view.has("ammo"), "public weapon view never shows ammo")
	_check(public_view.get("capacity") == 3 and is_equal_approx(float(public_view.get("jam_chance")), 0.20), "public weapon view shows capacity and jam chance")
	_check(not p.get_public_view().has("ammo") and p.get_owner_view().get("ammo") == 2, "player views keep ammo owner-only")
	_check(WeaponManager.ammo_count(p) == 2 and WeaponManager.can_fire(p), "ammo_count and can_fire")
	_check(WeaponManager.get_weapon_view(null, true).is_empty(), "null player weapon view is empty")
