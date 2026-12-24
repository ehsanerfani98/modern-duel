extends SceneTree
## Phase 1 check: card data model and the 30-card bank.
## Run: godot --headless --path . --script tests/test_phase1_cards.gd

var _failures := 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	var cards := CardDB.all()
	_check(cards.size() == 30, "expected 30 cards, got %d" % cards.size())

	# Unique ids, valid fields, working view mapping.
	var seen := {}
	for card in cards:
		_check(not seen.has(card.id), "duplicate id '%s'" % card.id)
		seen[card.id] = true
		for err in card.validate():
			_check(false, "%s: %s" % [card.id, err])
		var info: Dictionary = card.to_view_info()
		for key in ["cost", "title", "kind_label", "kind", "damage_text", "effect_text"]:
			_check(info.has(key), "%s: view info missing '%s'" % [card.id, key])
	_check(CardDB.validate_all().is_empty(), "validate_all reported errors")
	_check(CardDB.get_by_id("standard_shot") != null, "get_by_id failed")
	_check(CardDB.get_by_id("no_such_card") == null, "unknown id should return null")

	# Family counts (GDD section 3).
	var expected := {
		CardData.Type.ATTACK: 8,
		CardData.Type.DEFENSE: 5,
		CardData.Type.TACTICAL: 6,
		CardData.Type.TRICK: 3,
		CardData.Type.EQUIPMENT: 4,
		CardData.Type.SUPPORT: 4,
	}
	var sum := 0
	for card_type in expected:
		var count: int = CardDB.by_type(card_type).size()
		sum += count
		_check(count == expected[card_type], "family %s count %d != %d" % [CardData.TYPE_LABELS[card_type], count, expected[card_type]])
	_check(sum == 30, "family sum %d != 30" % sum)

	# Shared draft pool: two players x 30 cards.
	_check(CardDB.draft_pool_size() == 60, "draft pool %d != 60" % CardDB.draft_pool_size())

	# Five reaction cards, free of energy (GDD section 8).
	var reaction_ids: Array = []
	for card in cards:
		if card.is_reaction():
			reaction_ids.append(card.id)
			_check(card.cost == 0, "%s: reaction should cost 0 energy" % card.id)
			_check(not card.reaction_window, "%s: reaction cannot open a reaction window" % card.id)
	reaction_ids.sort()
	var expected_reactions: Array = ["counterattack", "disrupt", "dodge", "redirect_target", "take_cover"]
	_check(reaction_ids == expected_reactions, "reaction cards: %s" % str(reaction_ids))

	# Three attack levels (GDD section 6).
	var normal_count := 0
	var enhanced_count := 0
	var execution_count := 0
	for card in cards:
		if card.is_reaction():
			continue
		match card.attack_level:
			CardData.AttackLevel.NORMAL:
				normal_count += 1
				_check(card.damage_min >= 4 and card.damage_max <= 6, "%s: normal damage %d-%d out of 4-6" % [card.id, card.damage_min, card.damage_max])
				_check(card.cost >= 1 and card.cost <= 2, "%s: normal cost %d out of 1-2" % [card.id, card.cost])
			CardData.AttackLevel.ENHANCED:
				enhanced_count += 1
				_check(card.damage_min >= 8 and card.damage_max <= 12, "%s: enhanced damage %d-%d out of 8-12" % [card.id, card.damage_min, card.damage_max])
				_check(card.cost >= 2 and card.cost <= 3, "%s: enhanced cost %d out of 2-3" % [card.id, card.cost])
				_check(card.trigger != CardData.Trigger.NONE or not card.combo_tags.is_empty(), "%s: enhanced attack needs a condition or combo" % card.id)
			CardData.AttackLevel.EXECUTION:
				execution_count += 1
				_check(card.trigger == CardData.Trigger.TARGET_VULNERABLE, "%s: execution needs a vulnerable target" % card.id)
				_check(card.has_effect("execute"), "%s: execution effect missing" % card.id)
				_check(card.reaction_window, "%s: execution must open a defense reaction window" % card.id)
				_check(card.cost >= 1, "%s: execution cost must depend on the card" % card.id)
	_check(normal_count >= 3, "normal attack count %d" % normal_count)
	_check(enhanced_count >= 1, "enhanced attack count %d" % enhanced_count)
	_check(execution_count == 1, "execution attack count %d" % execution_count)

	# No public card can kill without conditions: only execution has the execute op.
	for card in cards:
		if card.has_effect("execute"):
			_check(card.id == "execution", "%s: unexpected execute effect" % card.id)

	# Combo tags from GDD section 9.
	for tag in ["mark", "shot", "smoke", "surprise_attack", "spy", "deception", "sabotage"]:
		var found: bool = cards.any(func(c: CardData) -> bool: return tag in c.combo_tags)
		_check(found, "combo tag missing: %s" % tag)

	# Hidden information cards (GDD section 10).
	var spy := CardDB.get_by_id("spy")
	var recon := CardDB.get_by_id("recon")
	_check(spy != null and spy.has_effect("reveal_hand"), "spy must reveal hand cards")
	_check(recon != null and recon.has_effect("reveal_traps") and recon.has_effect("estimate_ammo"), "recon must reveal traps and estimate ammo")
	_check("info" in spy.tags and "info" in recon.tags, "info cards need the info tag")

	# Weapon reload, repair and jam reducers (GDD section 7).
	for reload_id in ["reload", "random_reload"]:
		var reload_card := CardDB.get_by_id(reload_id)
		_check(reload_card != null, "missing reload card %s" % reload_id)
		if reload_card != null:
			var reload_ok := reload_card.effects.any(func(e: Dictionary) -> bool:
				return e.get("op", "") == "reload" and int(e.get("min", 0)) >= 1 and int(e.get("max", 0)) <= 3)
			_check(reload_ok, "%s: reload must add 1-3 rounds" % reload_id)
	var repair := CardDB.get_by_id("weapon_repair")
	_check(repair != null and repair.has_effect("set_weapon_state"), "weapon_repair must set weapon state")
	var oil := CardDB.get_by_id("weapon_oil")
	_check(oil != null and oil.effects.any(func(e: Dictionary) -> bool:
		return e.get("op", "") == "jam_modifier" and float(e.get("delta", 0.0)) < 0.0), "weapon_oil must lower jam chance")

	# Random cards (GDD section 11).
	var random_cards := cards.filter(func(c: CardData) -> bool: return "random" in c.tags)
	_check(random_cards.size() >= 3, "random card count %d" % random_cards.size())
	for card in random_cards:
		_check(not card.randomness.is_empty(), "%s: random card without randomness data" % card.id)

	# All six status effects are applied by at least one card (GDD section 12).
	var applied := {}
	for card in cards:
		for effect in card.effects:
			if effect.get("op", "") == "status":
				applied[effect.get("status", "")] = true
	for status_id in CardData.STATUS_IDS:
		_check(applied.has(status_id), "no card applies status: %s" % status_id)
	_check(CardData.STATUS_IDS.size() == 6, "expected 6 statuses")

	print("cards=%d reactions=%d normal=%d enhanced=%d execution=%d random=%d pool=%d" % [
		cards.size(), reaction_ids.size(), normal_count, enhanced_count, execution_count,
		random_cards.size(), CardDB.draft_pool_size()])
	print("PHASE1 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)
