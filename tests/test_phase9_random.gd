extends SceneTree
## Phase 9 check: RandomEventManager and RandomResolver (four events, chance cards, fixed seed).
## Run: godot --headless --path . --script tests/test_phase9_random.gd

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

func _setup(seed_value: int = 1234, with_events: bool = true) -> Dictionary:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(seed_value)
	mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
	mm.set_first_starter(0)
	var events := RandomEventManager.new()
	if with_events:
		events.attach(mm)
	var tm := TurnManager.new()
	tm.attach(mm)
	var cr := CombatResolver.new()
	cr.attach(mm, tm, events if with_events else null)
	var rm := ReactionManager.new()
	rm.attach(mm, tm, cr)
	mm.begin_round()
	tm.begin_first_turn()
	return {"mm": mm, "tm": tm, "cr": cr, "rm": rm, "events": events, "p0": mm.players[0], "p1": mm.players[1]}

func _hand(player: PlayerState, ids: Array) -> void:
	player.hand.clear()
	for card_id in ids:
		player.hand.append(CardDB.get_by_id(str(card_id)))

func _first_randf(seed_value: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.randf()

func _seed_in_range(low: float, high: float) -> int:
	for s in range(1, 5000):
		var value := _first_randf(s)
		if value >= low and value < high:
			return s
	return -1

func _uncertain_hit_seed() -> int:
	for s in range(1, 5000):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var hit_roll := rng.randf()
		var jam_roll := rng.randf()
		if hit_roll < 0.6 and jam_roll >= 0.05:
			return s
	return -1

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
		print("PHASE9 CHECK: FAIL(no logger)")
		quit(1)
		return
	_test_seeded_resolver()
	_test_single_rng_source()
	_test_event_data_and_costs()
	_test_event_random_selection()
	_test_power_outage_in_play()
	_test_communication_disruption_in_play()
	_test_heavy_rain_effect()
	_test_explosion_effect()
	_test_uncertain_shot_via_resolver()
	_test_reload_via_resolver()
	_test_steal_and_pick_via_resolver()
	_test_unexpected_event()
	_test_log_privacy()
	print("PHASE9 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_seeded_resolver() -> void:
	var a := RandomResolver.new(42)
	var b := RandomResolver.new(42)
	_check(a.seed_value == 42 and b.seed_value == 42, "seed value is stored")
	var same := true
	for i in 30:
		if a.roll_int(1, 6) != b.roll_int(1, 6):
			same = false
	_check(same, "same seed gives the same roll_int sequence")
	var reference := RandomResolver.new(42).roll_int(1, 6)
	a.set_seed(42)
	_check(a.roll_int(1, 6) == reference, "set_seed repeats the sequence")
	a.set_seed(42)
	b.set_seed(42)
	var same_chance := true
	for i in 20:
		if a.roll_chance(0.5) != b.roll_chance(0.5):
			same_chance = false
	_check(same_chance, "same seed gives the same roll_chance sequence")
	var c := RandomResolver.new(43)
	a.set_seed(42)
	var differs := false
	for i in 10:
		if a.roll_int(1, 100) != c.roll_int(1, 100):
			differs = true
	_check(differs, "different seeds give different rolls")
	a.set_seed(1)
	c.set_seed(2)
	var differs2 := false
	for i in 5:
		if a.roll_int(1, 1000) != c.roll_int(1, 1000):
			differs2 = true
	_check(differs2, "different small seeds differ")

	var extremes := true
	for i in 30:
		if a.roll_chance(0.0) or not a.roll_chance(1.0):
			extremes = false
	_check(extremes, "0% never succeeds and 100% always succeeds")
	var chance_seen := {}
	var r := RandomResolver.new(0)
	for s in range(1, 60):
		r.set_seed(s)
		chance_seen[r.roll_chance(0.5)] = true
	_check(chance_seen.has(true) and chance_seen.has(false), "50% chance produces both results across seeds")
	_check(r.roll_int(3, 3) == 3, "fixed range roll returns the only value")
	_check(r.roll_int(5, 2) == 5, "reversed range returns the minimum")
	_check(r.pick_index(0) == -1 and r.pick_index(-3) == -1, "pick_index returns -1 for empty size")
	var picks_valid := true
	for s in range(1, 30):
		r.set_seed(s)
		var pick := r.pick_index(3)
		if pick < 0 or pick > 2:
			picks_valid = false
	_check(picks_valid, "pick_index stays inside the size")
	r.set_seed(12)
	r.roll_int(1, 6)
	r.reseed(-1)
	_check(r.seed_value == -1, "reseed with a negative value randomizes")
	_check(RandomResolver.new().seed_value == -1, "default resolver has a random start")

func _test_single_rng_source() -> void:
	var mm := MatchManager.new()
	mm.setup(99)
	_check(mm.random_resolver.seed_value == 99, "match setup stores the seed in its RandomResolver")
	_check(mm.rng == mm.random_resolver.rng, "match rng is the resolver stream")
	var standalone := RandomResolver.new(99)
	var same_stream := true
	for i in 5:
		if mm.rng.randi() != standalone.rng.randi():
			same_stream = false
	_check(same_stream, "match rng and a resolver with the same seed give the same stream")
	mm.setup(7)
	_check(mm.random_resolver.seed_value == 7 and mm.rng == mm.random_resolver.rng, "setup reseeds the resolver")
	mm.rng.seed = 123
	var expected := RandomResolver.new(123).rng.randi()
	_check(mm.rng.randi() == expected, "seeding mm.rng seeds the shared resolver stream")

func _test_event_data_and_costs() -> void:
	_check(RandomSettings.EVENT_IDS.size() == 4, "four events are defined")
	for event_id in RandomSettings.EVENT_IDS:
		var def: Dictionary = RandomSettings.EVENT_DEFS.get(event_id, {})
		_check(not def.is_empty(), "event %s has a definition" % event_id)
		_check(str(def.get("label", "")) != "" and str(def.get("text", "")) != "", "event %s has label and text" % event_id)
	_check(RandomSettings.EVENT_DEFS.size() == 4, "no extra undefined events")
	_check(RandomSettings.EVENT_IDS.has("power_outage") and RandomSettings.EVENT_IDS.has("heavy_rain") and RandomSettings.EVENT_IDS.has("environmental_explosion") and RandomSettings.EVENT_IDS.has("communication_disruption"), "the four events are power outage, heavy rain, environmental explosion and communication disruption")

	var c := _setup(1234, false)
	var events: RandomEventManager = c["events"]
	var mm: MatchManager = c["mm"]
	events.attach(mm)

	events.select_event("power_outage")
	_check(events.active_event_id == "power_outage" and events.has_active_event(), "forced power outage is active")
	_check(events.get_card_cost(0, CardDB.get_by_id("spy")) == 2, "power outage raises spy cost from 1 to 2")
	_check(events.get_card_cost(0, CardDB.get_by_id("recon")) == 2, "power outage raises recon cost from 1 to 2")
	_check(events.get_card_cost(0, CardDB.get_by_id("standard_shot")) == 1, "power outage does not change standard shot cost")
	_check(events.get_card_cost(0, CardDB.get_by_id("mark_target")) == 1, "power outage does not change non-info cards")
	_check(events.extra_cost_for(CardDB.get_by_id("spy")) == 1 and events.is_card_limited(CardDB.get_by_id("spy")), "spy is limited under power outage")
	_check(not events.is_card_limited(CardDB.get_by_id("standard_shot")), "standard shot is not limited")

	events.select_event("communication_disruption")
	_check(events.get_card_cost(0, CardDB.get_by_id("mark_target")) == 2, "communication disruption raises mark_target cost to 2")
	_check(events.get_card_cost(0, CardDB.get_by_id("sabotage")) == 3, "communication disruption raises sabotage cost to 3")
	_check(events.get_card_cost(0, CardDB.get_by_id("smoke_screen")) == 2, "communication disruption raises smoke_screen cost to 2")
	_check(events.get_card_cost(0, CardDB.get_by_id("spy")) == 2 and events.get_card_cost(0, CardDB.get_by_id("recon")) == 2, "tactical info cards are also tactical cards")
	_check(events.get_card_cost(0, CardDB.get_by_id("standard_shot")) == 1 and events.get_card_cost(0, CardDB.get_by_id("bayonet_strike")) == 1, "communication disruption does not change attack costs")
	_check(events.get_card_cost(0, CardDB.get_by_id("dodge")) == 0 and events.get_card_cost(0, CardDB.get_by_id("trench")) == 1, "communication disruption leaves reactions and non-tactical cards alone")

	events.select_event("heavy_rain")
	_check(events.get_card_cost(0, CardDB.get_by_id("spy")) == 1, "heavy rain changes no card cost")
	_check(not events.is_card_limited(CardDB.get_by_id("spy")) and not events.is_card_limited(CardDB.get_by_id("mark_target")), "heavy rain limits no cards")
	events.select_event("environmental_explosion")
	_check(events.get_card_cost(0, CardDB.get_by_id("mark_target")) == 1, "explosion changes no card cost")
	_check(events.get_card_cost(0, null) == 0 and events.extra_cost_for(null) == 0, "null card cost is 0")

	var view := events.get_active_view()
	_check(view["id"] == "environmental_explosion" and view["label"] == "انفجار محیطی" and view["round"] == 1, "active event view has id, label and round")
	_check(str(view["text"]) != "", "active event view has effect text")

	events.select_event("not_a_real_event")
	_check(RandomSettings.EVENT_IDS.has(events.active_event_id), "unknown forced event falls back to a random valid event")

func _test_event_random_selection() -> void:
	var r := RandomResolver.new(5)
	var rolled := {}
	for i in 100:
		rolled[r.roll_event_id()] = true
	_check(rolled.size() == 4, "roll_event_id reaches all four events")
	for event_id in RandomSettings.EVENT_IDS:
		_check(rolled.has(event_id), "roll_event_id can roll %s" % event_id)

	var seen := {}
	var pool := _pool_ids()
	for s in range(1, 25):
		var mm := MatchManager.new()
		mm.setup(s)
		mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
		mm.set_first_starter(0)
		var events := RandomEventManager.new()
		events.attach(mm)
		mm.begin_round()
		_check(RandomSettings.EVENT_IDS.has(events.last_event_id), "round start picks one of the four events (seed %d)" % s)
		seen[events.last_event_id] = true
		_check(events.active_event_id == events.last_event_id, "active event matches the picked event")
	_check(seen.size() == 4, "all four events are chosen across seeds")

	# Same seed reproduces the same event and the same round state.
	var first := _event_round_snapshot(777)
	var second := _event_round_snapshot(777)
	_check(first == second, "same seed gives the same event and the same starting state")

	# Signal and log on round start; a new event is chosen for the next round.
	_logger.clear()
	var c := _setup(2024, false)
	var mm2: MatchManager = c["mm"]
	var events2: RandomEventManager = c["events"]
	var started: Array = []
	events2.event_started.connect(func(view: Dictionary) -> void: started.append(view))
	# Attach before a new round so the next round picks an event.
	events2.attach(mm2)
	_check(mm2.finish_round(0, MatchManager.RoundEndReason.HP_ZERO), "round 1 finishes")
	_check(mm2.begin_round() and mm2.round_number == 2, "round 2 starts")
	_check(started.size() == 1 and started[0]["round"] == 2 and RandomSettings.EVENT_IDS.has(started[0]["id"]), "event_started fires at round start with round 2 view")
	var event_logs := _entries_of_type("random_event")
	_check(event_logs.size() == 1, "event is written to the battle log")
	if event_logs.size() == 1:
		_check(event_logs[0]["hidden"] == false and event_logs[0]["data"].get("event") == events2.active_event_id, "event log is public and holds the event id")
		_check(str(event_logs[0]["text"]).contains(events2.active_label()), "event log text shows the event label")
	_check(events2.get_active_view()["round"] == 2, "active event view shows round 2")

func _event_round_snapshot(seed_value: int) -> Dictionary:
	var pool := _pool_ids()
	var mm := MatchManager.new()
	mm.setup(seed_value)
	mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)])
	mm.set_first_starter(0)
	var events := RandomEventManager.new()
	events.attach(mm)
	mm.begin_round()
	var players := []
	for p in mm.players:
		players.append({"hp": p.hp, "shield": p.shield, "jam": p.jam_modifiers.duplicate(true), "hand": p.hand.map(func(card: CardData) -> String: return card.id)})
	return {"event": events.active_event_id, "players": players, "round": mm.round_number}

func _test_power_outage_in_play() -> void:
	_logger.clear()
	var c := _setup(1234, true)
	var mm: MatchManager = c["mm"]
	var cr: CombatResolver = c["cr"]
	var rm: ReactionManager = c["rm"]
	var events: RandomEventManager = c["events"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	events.select_event("power_outage")
	_hand(p0, ["spy", "standard_shot"])
	p0.energy = 3
	p0.ammo = 3
	mm.rng.seed = 7
	var result: Dictionary = cr.play_card(0, CardDB.get_by_id("spy"))
	_check(result.get("pending", false), "spy opens the reaction window")
	_check(p0.energy == 1, "spy costs 2 energy under power outage")
	rm.pass_reaction()
	var energy_logs := _entries_of_type("energy")
	_check(energy_logs.size() == 1 and int(energy_logs.back()["data"].get("cost", 0)) == 2, "energy log records the raised cost 2")
	result = cr.play_card(0, CardDB.get_by_id("standard_shot"))
	_check(result.get("pending", false) and p0.energy == 0, "standard shot still costs 1 energy")
	rm.pass_reaction()
	_check(p1.hp < 20, "shot resolved after the window")
	var play_logs := _entries_of_type("card_play")
	_check(play_logs.size() == 2 and int(play_logs[0]["data"].get("cost", 0)) == 2, "card_play log records the paid cost")

	# A limited card that costs more than the remaining energy is rejected.
	c = _setup(1234, true)
	cr = c["cr"]
	events = c["events"]
	p0 = c["p0"]
	events.select_event("power_outage")
	_hand(p0, ["recon"])
	p0.energy = 1
	result = cr.play_card(0, CardDB.get_by_id("recon"))
	_check(not result["ok"] and result["reason"] == "no_energy", "limited card is rejected when energy is below the raised cost")
	_check(p0.energy == 1 and p0.hand.has(CardDB.get_by_id("recon")), "rejection costs no energy and keeps the card")
	p0.energy = 2
	result = cr.play_card(0, CardDB.get_by_id("recon"))
	_check(result["ok"] and p0.energy == 0, "recon plays for 2 energy under power outage")
	_check(int(result.get("cost", -1)) == 2, "resolution result records the raised cost")

func _test_communication_disruption_in_play() -> void:
	_logger.clear()
	var c := _setup(1234, true)
	var cr: CombatResolver = c["cr"]
	var rm: ReactionManager = c["rm"]
	var events: RandomEventManager = c["events"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	events.select_event("communication_disruption")
	_hand(p0, ["mark_target", "recon"])
	p0.energy = 3
	var result: Dictionary = cr.play_card(0, CardDB.get_by_id("mark_target"))
	_check(result.get("pending", false), "mark_target opens the reaction window")
	_check(p0.energy == 1, "mark_target costs 2 energy under communication disruption")
	rm.pass_reaction()
	_check(p1.has_status("marked"), "limited tactical card still resolves its effect")
	result = cr.play_card(0, CardDB.get_by_id("recon"))
	_check(not result["ok"] and result["reason"] == "no_energy", "second tactical card is too expensive")
	_check(p0.energy == 1, "rejected tactical card costs nothing")

func _test_heavy_rain_effect() -> void:
	_logger.clear()
	var c := _setup(1234, true)
	var mm: MatchManager = c["mm"]
	var events: RandomEventManager = c["events"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_logger.clear()
	events.select_event("heavy_rain")
	_check(events.active_event_id == "heavy_rain", "heavy rain is active")
	_check(p0.jam_modifiers.size() == 1 and p1.jam_modifiers.size() == 1, "heavy rain adds one jam modifier to both players")
	_check(is_equal_approx(WeaponManager.jam_chance(p0), 0.10), "healthy weapon jam chance becomes 10%")
	_check(is_equal_approx(WeaponManager.jam_chance(p1), 0.10), "both players get the rain penalty")
	_check(is_equal_approx(float(p0.jam_modifiers[0].get("delta", 0.0)), 0.05), "rain modifier is +5% from data")
	_check(_entries_of_type("random_event").size() == 1, "event start is logged")
	var effects := _entries_of_type("random_event_effect")
	_check(effects.size() == 2, "rain effect is logged for both players")
	if effects.size() == 2:
		_check(effects[0]["hidden"] == false and effects[0]["data"].get("event") == "heavy_rain", "rain effect log is public")

	# A roll in [5%, 10%) jams only with rain.
	var rain_seed := _seed_in_range(0.05, 0.10)
	_check(rain_seed > 0, "found a seed in the 5%..10% band")
	p0.weapon_state = PlayerState.WeaponState.HEALTHY
	p0.ammo = 3
	p0.energy = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = rain_seed
	_check(WeaponManager.attempt_shot(p0, rng) == WeaponManager.ShotResult.JAMMED, "rain makes a 5%..10% roll jam")
	p0.ammo = 3
	p0.energy = 3
	p0.jam_count = 0
	var dry := PlayerState.new("dry", "بی‌باران")
	rng.seed = rain_seed
	_check(WeaponManager.attempt_shot(dry, rng) == WeaponManager.ShotResult.FIRED, "same roll fires without rain")
	p0.weapon_state = PlayerState.WeaponState.TAMPERED
	_check(is_equal_approx(WeaponManager.jam_chance(p0), 0.40), "tampered weapon with rain has 40% jam chance")

	# Round reset clears the rain modifier.
	p0.reset_for_round()
	_check(p0.jam_modifiers.is_empty() and is_equal_approx(WeaponManager.jam_chance(p0), 0.05), "round reset clears rain modifier")
	_check(mm.round_active, "round stays active")

func _test_explosion_effect() -> void:
	_logger.clear()
	var c := _setup(1234, true)
	var events: RandomEventManager = c["events"]
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	p0.hp = 20
	p0.shield = 0
	p1.hp = 20
	p1.shield = 0
	_logger.clear()
	events.select_event("environmental_explosion")
	_check(p0.hp == 18 and p1.hp == 18, "explosion deals 2 damage to both players")
	_check(_entries_of_type("random_event").size() == 1, "explosion start is logged")
	var effects := _entries_of_type("random_event_effect")
	_check(effects.size() == 2, "explosion damage is logged for both players")
	if effects.size() == 2:
		_check(int(effects[0]["data"].get("damage", 0)) == 2 and effects[0]["data"].get("event") == "environmental_explosion", "explosion log holds damage 2 and event id")
		_check(effects[0]["hidden"] == false, "explosion log is public")
		_check(not effects[0]["data"].has("ammo") and not effects[0]["data"].has("hand"), "explosion log leaks no hidden data")
	# Shield absorbs environmental damage before HP.
	p0.hp = 20
	p0.shield = 2
	p1.hp = 20
	p1.shield = 1
	_logger.clear()
	events.select_event("environmental_explosion")
	_check(p0.hp == 20 and p0.shield == 0, "2 shield absorbs the full explosion")
	_check(p1.hp == 19 and p1.shield == 0, "1 shield absorbs 1 and 1 HP is lost")
	effects = _entries_of_type("random_event_effect")
	_check(effects.size() == 2 and int(effects[1]["data"].get("shield_absorbed", 0)) == 1, "explosion log records shield absorption")

func _test_uncertain_shot_via_resolver() -> void:
	var card := CardDB.get_by_id("uncertain_shot")
	var hit_seed := _seed_in_range(0.0, 0.6)
	var miss_seed := _seed_in_range(0.6, 1.0)
	_check(hit_seed > 0 and miss_seed > 0, "found hit and miss seeds for 60% accuracy")
	_logger.clear()
	var resolver := RandomResolver.new(hit_seed)
	var out: Dictionary = resolver.roll_hit(card, "بازیکن ۱", "player_0", 0)
	_check(out["hit"] and not out["skipped"], "roll_hit hits on a roll below hit_chance")
	var logs := _entries_of_type("random")
	_check(logs.size() == 1 and logs[0]["hidden"] == false and logs[0]["data"].get("success") == true, "hit result is logged publicly")
	if logs.size() == 1:
		_check(int(logs[0]["data"].get("player", -9)) == 0 and logs[0]["data"].get("card") == "uncertain_shot", "hit log names the card and player")
	resolver = RandomResolver.new(miss_seed)
	out = resolver.roll_hit(card, "بازیکن ۱", "player_0", 0)
	_check(not out["hit"], "roll_hit misses on a roll at or above hit_chance")
	logs = _entries_of_type("random")
	_check(logs.size() == 2 and logs.back()["data"].get("success") == false, "miss result is logged publicly")
	out = RandomResolver.new(1).roll_hit(CardDB.get_by_id("standard_shot"))
	_check(out["hit"] and out["skipped"], "cards without hit_chance always hit and skip the roll")
	out = RandomResolver.new(1).roll_hit(null)
	_check(out["hit"] and out["skipped"], "null card is handled safely")

	# CombatResolver uses the resolver; the same seed repeats the same shot.
	var shot_seed := _uncertain_hit_seed()
	_check(shot_seed > 0, "found a hit seed that does not jam")
	_logger.clear()
	var c1 := _setup(1234, false)
	c1["mm"].rng.seed = shot_seed
	_hand(c1["p0"], ["uncertain_shot"])
	var first: Dictionary = c1["cr"].play_card(0, card)
	if first.get("pending", false):
		first = c1["cr"].resolve_pending()
	_check(not first["miss"] and not first["jammed"], "uncertain shot hits with the controlled seed")
	_check(_entries_of_type("random").size() == 1 and _entries_of_type("random")[0]["data"].get("success") == true, "resolver logs the uncertain shot hit")

	var c2 := _setup(1234, false)
	c2["mm"].rng.seed = shot_seed
	_hand(c2["p0"], ["uncertain_shot"])
	var second: Dictionary = c2["cr"].play_card(0, card)
	if second.get("pending", false):
		second = c2["cr"].resolve_pending()
	_check(int(first["damage"]) == int(second["damage"]) and c1["p1"].hp == c2["p1"].hp, "same seed repeats the same shot damage")
	_check(c1["p0"].ammo == c2["p0"].ammo and c1["p0"].ammo == 2, "same seed spends the same ammo")

	# A miss uses no ammo and deals no damage; the resolver logs it.
	var c3 := _setup(1234, false)
	c3["mm"].rng.seed = _seed_in_range(0.6, 1.0)
	_hand(c3["p0"], ["uncertain_shot"])
	_logger.clear()
	var miss: Dictionary = c3["cr"].play_card(0, card)
	if miss.get("pending", false):
		miss = c3["cr"].resolve_pending()
	_check(miss["miss"] and c3["p1"].hp == 20 and c3["p0"].ammo == 3, "uncertain shot miss deals no damage and spends no ammo")
	_check(_entries_of_type("random").size() == 1 and _entries_of_type("random")[0]["data"].get("success") == false, "miss is logged by the resolver")
	_check(not card.has_effect("execute"), "uncertain shot has no instant removal effect")

func _test_reload_via_resolver() -> void:
	var reload_card := CardDB.get_by_id("random_reload")
	var r1 := RandomResolver.new(31)
	var r2 := RandomResolver.new(31)
	_check(r1.roll_reload(reload_card.randomness) == r2.roll_reload(reload_card.randomness), "same seed rolls the same reload amount")
	var seen := {}
	var resolver := RandomResolver.new(0)
	for s in range(1, 400):
		resolver.set_seed(s)
		var amount := resolver.roll_reload(reload_card.randomness)
		_check(amount >= 1 and amount <= 4, "random_reload roll stays in 1..4")
		seen[amount] = true
	_check(seen.has(1) and seen.has(2) and seen.has(3) and seen.has(4), "random_reload rolls 1..3 and the 25% bonus 4")
	var plain_seen := {}
	for s in range(1, 200):
		resolver.set_seed(s)
		var amount := resolver.roll_reload(CardDB.get_by_id("reload").randomness)
		_check(amount >= 1 and amount <= 3, "plain reload roll stays in 1..3")
		plain_seen[amount] = true
	_check(plain_seen.has(1) and plain_seen.has(2) and plain_seen.has(3), "plain reload rolls 1..3")
	_check(CardDB.get_by_id("reload").randomness.get("reload_min") == 1 and CardDB.get_by_id("reload").randomness.get("reload_max") == 3, "reload range comes from card data")
	_check(is_equal_approx(float(reload_card.randomness.get("bonus_chance", 0.0)), 0.25), "bonus chance comes from card data")

	# CombatResolver pre-rolls through RandomResolver and passes the amount to WeaponManager.
	for s in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]:
		var c := _setup(1234, false)
		c["mm"].rng.seed = s
		var p0: PlayerState = c["p0"]
		p0.ammo = 0
		_hand(p0, ["random_reload"])
		var result: Dictionary = c["cr"].play_card(0, CardDB.get_by_id("random_reload"))
		var expected: int = RandomResolver.new(s).roll_reload(reload_card.randomness)
		_check(int(result["reloaded"]) == mini(3, expected) and p0.ammo == mini(3, expected), "resolver reload matches the seeded roll (seed %d)" % s)
		_check(p0.energy == 3, "random_reload costs 0 energy")
	for s in [2, 4, 6]:
		_logger.clear()
		var c2 := _setup(1234, false)
		c2["mm"].rng.seed = s
		var p: PlayerState = c2["p0"]
		p.ammo = 0
		_hand(p, ["reload"])
		var result2: Dictionary = c2["cr"].play_card(0, CardDB.get_by_id("reload"))
		var expected2: int = RandomResolver.new(s).roll_reload(CardDB.get_by_id("reload").randomness)
		_check(int(result2["reloaded"]) == expected2 and p.ammo == expected2, "reload card matches the seeded roll (seed %d)" % s)
		_check(_entries_of_type("reload_amount", true).size() == 1, "reload amount still goes to a hidden log entry")

func _test_steal_and_pick_via_resolver() -> void:
	_logger.clear()
	var c := _setup(1234, false)
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	_hand(p1, ["dodge", "trench", "morale"])
	_hand(p0, ["steal_card"])
	var result: Dictionary = c["cr"].play_card(0, CardDB.get_by_id("steal_card"))
	if result.get("pending", false):
		result = c["cr"].resolve_pending()
	_check(result["stolen_cards"].size() == 1 and result["stolen"] == result["stolen_cards"][0], "steal_card takes one card as set by steal_count")
	_check(p1.hand.size() == 2 and p0.hand.has(CardDB.get_by_id(result["stolen"])), "stolen card moves to the actor hand")
	var random_logs := _entries_of_type("random")
	_check(random_logs.size() == 1 and random_logs[0]["data"].get("kind") == "steal_count" and int(random_logs[0]["data"].get("count", 0)) == 1, "steal count is rolled and logged")
	_check(random_logs[0]["hidden"] == false, "steal count roll is public")

	# Same seed steals the same card.
	var c2 := _setup(1234, false)
	c2["mm"].rng.seed = 123
	_hand(c2["p1"], ["dodge", "trench", "morale"])
	_hand(c2["p0"], ["steal_card"])
	var r_a: Dictionary = c2["cr"].play_card(0, CardDB.get_by_id("steal_card"))
	if r_a.get("pending", false):
		r_a = c2["cr"].resolve_pending()
	var c3 := _setup(1234, false)
	c3["mm"].rng.seed = 123
	_hand(c3["p1"], ["dodge", "trench", "morale"])
	_hand(c3["p0"], ["steal_card"])
	var r_b: Dictionary = c3["cr"].play_card(0, CardDB.get_by_id("steal_card"))
	if r_b.get("pending", false):
		r_b = c3["cr"].resolve_pending()
	_check(r_a["stolen"] == r_b["stolen"], "same seed steals the same card")

	# Resolver helpers: steal count from data and repeatable picks.
	var resolver := RandomResolver.new(8)
	_logger.clear()
	_check(resolver.roll_steal_count({"steal_count": 2}, "بازیکن ۱", "player_0", 0) == 2, "steal count reads steal_count from data")
	_check(_entries_of_type("random").size() == 1 and int(_entries_of_type("random")[0]["data"].get("count", 0)) == 2, "multi steal count is logged")
	_check(resolver.roll_steal_count({}) == 1, "missing steal_count defaults to 1")
	_check(RandomResolver.new(9).pick_index(5) == RandomResolver.new(9).pick_index(5), "same seed gives the same pick_index")

func _test_unexpected_event() -> void:
	_check(is_equal_approx(RandomSettings.UNEXPECTED_EVENT_CHANCE, 0.25), "unexpected event chance comes from settings")
	var hit_seed := _seed_in_range(0.0, 0.25)
	var miss_seed := _seed_in_range(0.25, 1.0)
	_check(hit_seed > 0 and miss_seed > 0, "found seeds inside and outside the unexpected event chance")
	_logger.clear()
	var event_id := RandomResolver.new(hit_seed).roll_unexpected_event()
	_check(RandomSettings.EVENT_IDS.has(event_id), "unexpected event succeeds below 25% and picks a valid event")
	var logs := _entries_of_type("random")
	_check(logs.size() == 1 and logs[0]["data"].get("kind") == "unexpected_event" and logs[0]["data"].get("success") == true, "unexpected event is logged publicly")
	if logs.size() == 1:
		_check(logs[0]["data"].get("event") == event_id and logs[0]["hidden"] == false, "unexpected event log holds the chosen event")
	_check(RandomResolver.new(hit_seed).roll_unexpected_event() == event_id, "same seed repeats the same unexpected event")
	_check(RandomResolver.new(miss_seed).roll_unexpected_event() == "", "unexpected event does not happen at or above 25%")
	logs = _entries_of_type("random")
	_check(logs.size() == 3 and logs.back()["data"].get("success") == false, "failed unexpected event roll is logged")
	_check(RandomResolver.new(1).roll_unexpected_event(1.0) != "", "100% chance always creates an event")
	_check(RandomResolver.new(1).roll_unexpected_event(0.0) == "", "0% chance never creates an event")

func _test_log_privacy() -> void:
	_logger.clear()
	var c := _setup(1234, true)
	var p0: PlayerState = c["p0"]
	var p1: PlayerState = c["p1"]
	c["events"].select_event("heavy_rain")
	_hand(p1, ["dodge"])
	_hand(p0, ["random_reload", "steal_card"])
	p0.ammo = 0
	p0.energy = 3
	c["mm"].rng.seed = 7
	c["cr"].play_card(0, CardDB.get_by_id("random_reload"))
	var steal: Dictionary = c["cr"].play_card(0, CardDB.get_by_id("steal_card"))
	if steal.get("pending", false):
		c["cr"].resolve_pending()
	var public_entries: Array = _logger.get_public_entries()
	var hidden_count := 0
	for entry in _logger.get_entries(true):
		if entry["hidden"]:
			hidden_count += 1
	for entry in public_entries:
		_check(not entry["hidden"], "public entries are never hidden")
		if entry["type"] == "reload":
			_check(not entry["data"].has("added") and not entry["data"].has("ammo"), "public reload log leaks no amount")
		if entry["type"] == "steal":
			_check(not entry["data"].has("card") and not entry["data"].has("stolen_cards"), "public steal log leaks no card id")
		if entry["type"] == "random":
			_check(not entry["data"].has("ammo") and not entry["data"].has("hand"), "public random log leaks no hidden data")
	_check(hidden_count == 2, "hidden entries keep the reload amount and the stolen card")
