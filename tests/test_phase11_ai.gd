extends SceneTree
## Phase 11 check: SimpleAI turn/draft/reaction decisions, honest information,
## hidden AI hand and a complete human-versus-AI match through the real UI.
## Run: godot --headless --path . --script tests/test_phase11_ai.gd

var _failures := 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	_test_draft_logic()
	_test_prefers_enhanced_and_ends_turn()
	_test_unaffordable_card_and_turn_end()
	_test_uses_reaction_in_window()
	_test_passes_when_reaction_invalid()
	_test_every_playable_card_scored()
	_test_remaining_reactions()
	_test_only_public_opponent_information()
	await _test_menu_mode_buttons()
	await _test_draft_ui_and_full_ai_match()
	print("PHASE11 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

# ---------------- Helpers ----------------

func _set_hand(player: PlayerState, card_ids: Array) -> void:
	player.hand.clear()
	for raw_id in card_ids:
		var card := CardDB.get_by_id(str(raw_id))
		_check(card != null, "test card exists: %s" % str(raw_id))
		if card != null:
			player.hand.append(card)

func _new_battle(seed_value: int, starter: int) -> Dictionary:
	var mm := MatchManager.new()
	mm.setup(seed_value, ["انسان", "هوش مصنوعی"])
	mm.set_first_starter(starter)
	var pool := DraftManager.default_pool_ids()
	_check(mm.set_decks([pool.slice(0, 30), pool.slice(30, 60)]), "fixture decks are accepted")
	var tm := TurnManager.new()
	var cr := CombatResolver.new()
	var ev := RandomEventManager.new()
	var rm := ReactionManager.new()
	tm.attach(mm)
	cr.attach(mm, tm, ev)
	rm.attach(mm, tm, cr)
	ev.attach(mm)
	_check(mm.begin_round(), "fixture round starts")
	_check(tm.begin_first_turn(), "fixture first turn starts")
	var ai := SimpleAI.new(1)
	ai.setup(1, mm, tm, cr, rm, ev)
	return {"mm": mm, "tm": tm, "cr": cr, "ev": ev, "rm": rm, "ai": ai}

## Removes test noise from the random environment event while keeping a
## neutral public event and zero jam chance for deterministic unit checks.
func _neutralize(b: Dictionary) -> void:
	var mm: MatchManager = b.mm
	var ev: RandomEventManager = b.ev
	ev.active_event_id = "heavy_rain"
	for player in mm.players:
		player.hp = PlayerState.MAX_HP
		player.energy = 0
		player.shield = 0
		player.statuses.clear()
		player.equipment.clear()
		player.jam_modifiers.clear()
		player.jam_modifiers.append({"delta": -1.0, "turns": 99})
		player.jam_count = 0
		player.next_attack_penalty = 0
		player.weapon_state = PlayerState.WeaponState.HEALTHY
		player.ammo = PlayerState.MAGAZINE_CAPACITY
		player.healing_enabled = true
		player.reactions_left_this_turn = 1

# ---------------- Draft ----------------

func _run_ai_draft(seed_value: int) -> Dictionary:
	var dm := DraftManager.new()
	var ai := SimpleAI.new(1)
	dm.start(seed_value, 0)
	var legal := true
	var ai_picks := 0
	var guard := 0
	while not dm.finished and guard < 200:
		guard += 1
		if dm.active_player == 1:
			var before := dm.deck_size(1)
			var chosen := ai.choose_draft_pick(dm)
			if chosen == "" or not dm.is_in_offer(chosen) or not dm.can_pick(chosen):
				legal = false
			if not ai.auto_pick_draft(dm):
				legal = false
				break
			ai_picks += 1
			if dm.deck_size(1) != before + 1:
				legal = false
		else:
			var offer := dm.get_offer()
			if offer.is_empty() or not dm.pick(offer[0].id):
				legal = false
				break
	return {
		"finished": dm.finished, "legal": legal, "errors": dm.validate_result(),
		"decks": dm.decks.duplicate(true), "ai_picks": ai_picks,
		"ai_size": dm.deck_size(1), "human_size": dm.deck_size(0),
	}

func _test_draft_logic() -> void:
	var first := _run_ai_draft(1101)
	_check(bool(first.finished), "AI draft helper finishes")
	_check(bool(first.legal), "AI always drafts a legal card from the current offer")
	_check((first.errors as PackedStringArray).is_empty(), "AI-drafted decks validate")
	_check(int(first.ai_picks) == 30 and int(first.ai_size) == 30, "AI picks all 30 cards of its deck")
	_check(int(first.human_size) == 30, "human scripted picks also make 30 cards")
	var second := _run_ai_draft(1101)
	_check(first.decks == second.decks, "AI draft is deterministic for the same seed")
	var other := _run_ai_draft(1102)
	_check(first.decks != other.decks, "different draft seeds give different offers/decks")

# ---------------- Turn choices ----------------

func _test_prefers_enhanced_and_ends_turn() -> void:
	var b := _new_battle(4242, 1)
	var mm: MatchManager = b.mm
	var tm: TurnManager = b.tm
	var ev: RandomEventManager = b.ev
	var rm: ReactionManager = b.rm
	var ai: SimpleAI = b.ai
	_neutralize(b)
	_set_hand(mm.players[0], [])
	_set_hand(mm.players[1], ["mark_target", "aimed_shot", "standard_shot"])
	mm.players[1].energy = 3
	mm.players[1].ammo = 3
	ev.active_event_id = "heavy_rain"
	_check(tm.active_player_index == 1 and tm.phase == TurnManager.TurnPhase.MAIN, "fixture is the AI Main phase")

	var first_plan := ai.choose_action()
	_check(str(first_plan.get("type", "")) == "play" and str(first_plan.get("card_id", "")) == "mark_target", "AI sets up Marked when it holds an enhanced attack")
	var mark_action := ai.take_action()
	_check(bool(mark_action.get("ok", false)) and str(mark_action.get("card_id", "")) == "mark_target", "AI plays Marked through CombatResolver")
	_check(bool(mark_action.get("pending", false)) and rm.is_window_open(), "a reaction window opens for the human")
	_check(mm.players[1].energy == 2, "mark_target costs its 1 energy")
	rm.pass_reaction()
	_check(mm.players[0].has_status("marked"), "Marked lands after the human passes")
	_check(int(mm.players[0].status_turns("marked")) == 2, "Marked gets its two-turn duration")

	var second_plan := ai.choose_action()
	_check(str(second_plan.get("type", "")) == "play" and str(second_plan.get("card_id", "")) == "aimed_shot", "AI prefers the enhanced aimed shot once the trigger is valid")
	_check(float(second_plan.get("score", 0.0)) > 200.0, "enhanced attack is ranked as a high-value play")
	var hp_before := mm.players[0].hp
	var shot_action := ai.take_action()
	_check(bool(shot_action.get("ok", false)) and str(shot_action.get("card_id", "")) == "aimed_shot", "AI plays the enhanced attack through CombatResolver")
	_check(bool(shot_action.get("pending", false)) and rm.is_window_open(), "enhanced shot opens its reaction window")
	_check(mm.players[1].energy == 0, "aimed shot spends its 2 energy")
	var resolved := rm.pass_reaction()
	var result: Dictionary = resolved.get("result", {})
	_check(mm.players[1].ammo == 2, "resolving the successful shot uses one hidden-to-human ammo round")
	_check(int(result.get("hp_loss", 0)) > 0 and mm.players[0].hp < hp_before, "enhanced shot resolves damage after the window")
	_check(str(result.get("card_id", "")) == "aimed_shot", "resolved card is aimed_shot")

	_check(str(ai.choose_action().get("type", "")) == "end_turn", "AI ends its turn when no affordable card remains")
	var end_action := ai.take_action()
	_check(str(end_action.get("type", "")) == "end_turn" and bool(end_action.get("ok", false)), "take_action ends the AI turn")
	_check(tm.active_player_index == 0 and tm.phase == TurnManager.TurnPhase.MAIN, "ending the AI turn hands Main to the human")

func _test_unaffordable_card_and_turn_end() -> void:
	var b := _new_battle(777, 1)
	var mm: MatchManager = b.mm
	var tm: TurnManager = b.tm
	var ai: SimpleAI = b.ai
	_neutralize(b)
	_set_hand(mm.players[0], [])
	_set_hand(mm.players[1], ["aimed_shot"])
	mm.players[0].add_status("marked", 2)
	mm.players[1].energy = 1
	mm.players[1].ammo = 3
	_check(str(ai.choose_action().get("type", "")) == "end_turn", "AI does not choose a card it cannot afford")
	var actions := ai.take_turn()
	_check(actions.size() == 1 and str(actions[0].get("type", "")) == "end_turn", "a turn with only an unaffordable card ends immediately")
	_check(mm.players[1].hand.size() == 1 and mm.players[1].energy == 1, "rejected expensive card stays in hand and energy is untouched")
	_check(tm.active_player_index == 0 and tm.phase == TurnManager.TurnPhase.MAIN, "turn passes after the no-action end")

# ---------------- Reactions ----------------

func _test_uses_reaction_in_window() -> void:
	var b := _new_battle(888, 0)
	var mm: MatchManager = b.mm
	var cr: CombatResolver = b.cr
	var rm: ReactionManager = b.rm
	var ai: SimpleAI = b.ai
	_neutralize(b)
	_set_hand(mm.players[0], ["standard_shot"])
	_set_hand(mm.players[1], ["dodge"])
	mm.players[0].energy = 3
	mm.players[0].ammo = 3
	mm.players[1].energy = 3
	mm.players[1].reactions_left_this_turn = 1
	var played := cr.play_card(0, CardDB.get_by_id("standard_shot"))
	_check(bool(played.get("ok", false)) and bool(played.get("pending", false)) and rm.is_window_open(), "human shot opens the AI reaction window")
	var info := rm.get_window_info()
	_check(int(info.get("responder", -1)) == 1, "AI is the responder")
	var decision := ai.decide_reaction()
	_check(str(decision.get("type", "")) == "react" and str(decision.get("card_id", "")) == "dodge", "AI chooses Dodge against a direct shot")
	var reacted := ai.take_reaction()
	_check(bool(reacted.get("ok", false)) and str(reacted.get("card_id", "")) == "dodge", "AI uses the chosen reaction through ReactionManager")
	_check(not rm.is_window_open(), "reaction window closes")
	_check(mm.players[1].hp == PlayerState.MAX_HP, "Dodge cancels the direct attack and preserves AI health")
	_check(not mm.players[1].hand.has(CardDB.get_by_id("dodge")), "reaction card is consumed")
	_check(mm.players[1].reactions_left_this_turn == 0, "AI respects the one-reaction limit")
	_check(mm.players[1].energy == 3, "AI reaction is free of energy")
	var reaction_result: Dictionary = reacted.get("result", {})
	_check(bool(reaction_result.get("cancelled", false)), "the shot is recorded as cancelled")

func _test_passes_when_reaction_invalid() -> void:
	var b := _new_battle(889, 0)
	var mm: MatchManager = b.mm
	var cr: CombatResolver = b.cr
	var rm: ReactionManager = b.rm
	var ai: SimpleAI = b.ai
	_neutralize(b)
	_set_hand(mm.players[0], ["bayonet_strike"])
	_set_hand(mm.players[1], ["dodge"])
	mm.players[0].energy = 3
	var played := cr.play_card(0, CardDB.get_by_id("bayonet_strike"))
	_check(bool(played.get("ok", false)) and rm.is_window_open(), "melee attack also opens a reaction window")
	_check(rm.available_reactions(1).is_empty(), "Dodge is not valid against melee")
	var decision := ai.decide_reaction()
	_check(str(decision.get("type", "")) == "pass", "AI passes when no reaction card satisfies the trigger")
	var passed := ai.take_reaction()
	_check(bool(passed.get("ok", false)) and str(passed.get("card_id", "")) == "", "AI clearly passes the window")
	_check(not rm.is_window_open(), "pass closes the window and resolves the attack")
	_check(mm.players[1].hp < PlayerState.MAX_HP, "un-blocked melee attack deals damage")
	_check(mm.players[1].hand.has(CardDB.get_by_id("dodge")), "invalid reaction card is not wasted")

func _test_every_playable_card_scored() -> void:
	var b := _new_battle(1234, 1)
	var mm: MatchManager = b.mm
	var cr: CombatResolver = b.cr
	var ai: SimpleAI = b.ai
	var playable_ids := [
		"standard_shot", "aimed_shot", "burst_fire", "surprise_attack", "execution",
		"uncertain_shot", "bayonet_strike", "trench", "ballistic_shield",
		"emergency_shield", "mark_target", "spy", "smoke_screen", "sabotage", "recon",
		"deception", "steal_card", "weapon_repair", "weapon_oil", "reload",
		"random_reload", "first_aid", "supplies", "morale", "armored_support",
	]
	for raw_id in playable_ids:
		var card_id := str(raw_id)
		_neutralize(b)
		var human: PlayerState = mm.players[0]
		var me: PlayerState = mm.players[1]
		_set_hand(human, ["dodge"])
		_set_hand(me, [card_id])
		me.energy = 3
		me.ammo = 3
		if card_id == "aimed_shot" or card_id == "execution":
			human.add_status("marked", 2)
		if card_id == "first_aid":
			me.hp = 10
		if card_id == "weapon_repair":
			me.weapon_state = PlayerState.WeaponState.DAMAGED
		if card_id == "weapon_oil":
			me.jam_modifiers.clear()
		if card_id == "reload" or card_id == "random_reload":
			me.ammo = 0
		var card := CardDB.get_by_id(card_id)
		var check := cr.can_play(1, card)
		_check(bool(check.get("ok", false)), "fixture makes %s playable" % card_id)
		var plan := ai.choose_action()
		_check(str(plan.get("type", "")) == "play" and str(plan.get("card_id", "")) == card_id, "AI scores %s positively with only owner/public views" % card_id)

func _test_remaining_reactions() -> void:
	# Take Cover reduces a direct shot when Dodge is not in hand.
	var b := _new_battle(501, 0)
	_neutralize(b)
	_set_hand(b.mm.players[0], ["standard_shot"])
	_set_hand(b.mm.players[1], ["take_cover"])
	b.mm.players[0].energy = 3
	b.mm.players[0].ammo = 3
	b.cr.play_card(0, CardDB.get_by_id("standard_shot"))
	_check(b.ai.choose_reaction() == "take_cover", "AI uses Take Cover as the available damage reduction against a shot")
	var cover_result: Dictionary = b.ai.take_reaction()
	_check(bool(cover_result.get("ok", false)) and not b.rm.is_window_open(), "Take Cover resolves its reaction window")
	_check(not b.mm.players[1].hand.has(CardDB.get_by_id("take_cover")), "Take Cover is consumed")

	# Counterattack is a valid free reaction when no better defence is offered.
	b = _new_battle(502, 0)
	_neutralize(b)
	_set_hand(b.mm.players[0], ["standard_shot"])
	_set_hand(b.mm.players[1], ["counterattack"])
	b.mm.players[0].energy = 3
	b.mm.players[0].ammo = 3
	b.cr.play_card(0, CardDB.get_by_id("standard_shot"))
	_check(b.ai.choose_reaction() == "counterattack", "AI uses Counterattack against an attack when it is the only reaction")
	var counter_result: Dictionary = b.ai.take_reaction()
	_check(bool(counter_result.get("ok", false)) and b.mm.players[1].hp < PlayerState.MAX_HP, "Counterattack lets the incoming shot resolve")
	var counter: Dictionary = counter_result.get("counterattack", {})
	_check(int(counter.get("damage", 0)) == 3 and b.mm.players[0].hp == PlayerState.MAX_HP - 3, "Counterattack deals its 3 free damage to the attacker")

	# Disrupt cancels Marked's status effect before it lands.
	b = _new_battle(503, 0)
	_neutralize(b)
	_set_hand(b.mm.players[0], ["mark_target"])
	_set_hand(b.mm.players[1], ["disrupt"])
	b.mm.players[0].energy = 3
	b.cr.play_card(0, CardDB.get_by_id("mark_target"))
	_check(b.ai.choose_reaction() == "disrupt", "AI uses Disrupt on a valid ability window")
	var disrupt_result: Dictionary = b.ai.take_reaction()
	var disrupted: Dictionary = disrupt_result.get("result", {})
	_check(str(disrupted.get("cancel_ability", "")) == "status", "Disrupt cancels the chosen status operation")
	_check(not b.mm.players[1].has_status("marked"), "cancelled Marked never reaches the AI")
	_check(not b.mm.players[1].hand.has(CardDB.get_by_id("disrupt")), "Disrupt is consumed")

	# Redirect Target weakens an enhanced (special) attack.
	b = _new_battle(504, 0)
	_neutralize(b)
	_set_hand(b.mm.players[0], ["aimed_shot"])
	_set_hand(b.mm.players[1], ["redirect_target"])
	b.mm.players[0].energy = 3
	b.mm.players[0].ammo = 3
	b.mm.players[1].add_status("marked", 2)
	b.cr.play_card(0, CardDB.get_by_id("aimed_shot"))
	_check(b.ai.choose_reaction() == "redirect_target", "AI redirects an enhanced attack when Redirect Target is its valid reaction")
	var redirect_result: Dictionary = b.ai.take_reaction()
	_check(bool(redirect_result.get("ok", false)), "Redirect Target reacts inside the window")
	_check(b.mm.players[1].hp < PlayerState.MAX_HP and not b.mm.players[1].is_defeated(), "redirected enhanced shot still deals reduced damage")
	var redirected_result: Dictionary = redirect_result.get("result", {})
	_check(str(redirected_result.get("reaction_card_id", "")) == "redirect_target", "resolved attack records Redirect Target as its reaction")

# ---------------- Honest information ----------------

func _test_only_public_opponent_information() -> void:
	var b := _new_battle(999, 1)
	var mm: MatchManager = b.mm
	var ai: SimpleAI = b.ai
	_neutralize(b)
	var human: PlayerState = mm.players[0]
	var me: PlayerState = mm.players[1]
	_set_hand(human, ["dodge", "take_cover", "first_aid"])
	_set_hand(me, ["standard_shot", "emergency_shield", "smoke_screen"])
	me.energy = 3
	me.ammo = 3
	human.hp = 15
	human.shield = 2
	human.add_status("marked", 2)
	human.ammo = 3

	var view := ai.get_decision_view()
	var opponent_view: Dictionary = view.get("opponent", {})
	_check(opponent_view == human.get_public_view(), "AI opponent context is exactly PlayerState.get_public_view()")
	_check(not opponent_view.has("hand") and not opponent_view.has("ammo"), "AI context has no opponent hand or ammo")
	_check(not opponent_view.has("deck_pile") and not opponent_view.has("discard_pile"), "AI context has no pile contents/order")
	var rng_state_before: int = mm.rng.state
	var plan_a := ai.choose_action()
	_check(mm.rng.state == rng_state_before, "choosing does not peek at or consume the RNG")
	_check(str(plan_a.get("type", "")) == "play", "fixture AI has a legal offensive play")

	# Change ONLY hidden opponent data (same public hand_count/deck_count).
	var public_before := human.get_public_view()
	_set_hand(human, ["execution", "aimed_shot", "reload"])
	human.ammo = 0
	human.next_attack_penalty = 9
	human.deck_pile.reverse()
	var public_after := human.get_public_view()
	_check(public_before == public_after, "test tampering leaves the public human view unchanged")
	var plan_b := ai.choose_action()
	_check(plan_a == plan_b, "AI action is identical when only opponent hand, ammo, penalty and deck order change")
	_check(str(plan_b.get("card_id", "")) == "standard_shot", "AI chooses from its own hand and public statuses only")

# ---------------- Menu mode selection ----------------

func _test_menu_mode_buttons() -> void:
	GameSession.clear()
	var packed: PackedScene = load("res://scenes/ui/MainMenu.tscn")
	_check(packed != null, "MainMenu loads")
	if packed == null:
		return
	var menu: Control = packed.instantiate()
	menu.theme = UiTheme.build()
	var screens: Array[String] = []
	menu.navigate_requested.connect(func(screen: String) -> void: screens.append(screen))
	root.add_child(menu)
	await process_frame
	var ai_button: Button = menu.get_node("%VsAiButton")
	var local_button: Button = menu.get_node("%StartButton")
	_check(ai_button != null and local_button != null, "main menu offers AI and local buttons")
	ai_button.pressed.emit()
	_check(GameSession.is_ai_mode() and GameSession.ai_player_index == 1, "AI button enables human-vs-AI mode with AI on seat 1")
	_check(screens == ["draft"], "AI button navigates to draft")
	local_button.pressed.emit()
	_check(not GameSession.is_ai_mode(), "local button restores two-player local mode")
	_check(screens.size() == 2 and screens[1] == "draft", "local button also navigates to draft")
	menu.queue_free()
	await process_frame
	GameSession.clear()

# ---------------- Draft UI + complete human-vs-AI match ----------------

func _test_draft_ui_and_full_ai_match() -> void:
	GameSession.clear()
	GameSession.set_ai_mode(true, 1)
	GameSession.draft_seed = 1101
	GameSession.match_seed = 24680
	var logger := root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.clear()

	# --- Real DraftScreen: human taps cards, AI picks automatically. ---
	var draft_packed: PackedScene = load("res://scenes/ui/DraftScreen.tscn")
	_check(draft_packed != null, "DraftScreen loads")
	if draft_packed == null:
		return
	var draft_screen: Control = draft_packed.instantiate()
	draft_screen.ai_pick_delay = 0.0
	draft_screen.theme = UiTheme.build()
	root.add_child(draft_screen)
	await process_frame
	var dm: DraftManager = draft_screen.draft
	var grid: GridContainer = draft_screen.get_node("%OfferGrid")
	var picks_guard := 0
	while not dm.finished and picks_guard < 100:
		picks_guard += 1
		_check(dm.active_player == 0, "after each automatic AI pick the human is the active drafter")
		var offer := dm.get_offer()
		_check(grid.get_child_count() == offer.size(), "offer grid matches the current offer")
		if grid.get_child_count() == 0:
			break
		var ai_before := dm.deck_size(1)
		var view := grid.get_child(0) as CardView
		_check(view != null, "first offer widget is a CardView")
		if view == null:
			break
		view.card_clicked.emit(view.card_id)
		# ai_pick_delay is zero in the test, so the AI answers immediately.
		_check(dm.deck_size(1) == ai_before + 1, "AI draft pick happens automatically after the human pick")
	await process_frame
	_check(dm.finished, "AI draft UI reaches a finished draft")
	_check(dm.validate_result().is_empty(), "AI draft UI decks are valid 30-card decks")
	_check(dm.deck_size(0) == 30 and dm.deck_size(1) == 30, "both UI draft decks have 30 cards")
	_check(GameSession.has_decks(), "draft hands both decks to GameSession")
	var next_button: Button = draft_screen.get_node("%NextButton")
	_check(next_button.visible, "UI enables the continue button after automatic AI draft")
	draft_screen.queue_free()
	await process_frame
	logger.clear()

	# --- Real BattleScreen in AI mode. ---
	var battle_packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	_check(battle_packed != null, "BattleScreen loads")
	if battle_packed == null:
		return
	var screen: Control = battle_packed.instantiate()
	# A tiny positive delay lets the test observe the real AI turn state.
	screen.ai_action_delay = 0.05
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	await process_frame
	var mm: MatchManager = screen.match_manager
	var tm: TurnManager = screen.turn_manager
	var cr: CombatResolver = screen.combat_resolver
	var rm: ReactionManager = screen.reaction_manager
	var ev: RandomEventManager = screen.event_manager
	var ai: SimpleAI = screen.ai
	_check(ai != null and ai.player_index == 1, "BattleScreen creates SimpleAI for seat 1 in AI mode")
	_check(mm.players[1].display_name == "هوش مصنوعی", "AI seat has a clear display name")
	_check(mm.round_active and tm.phase != TurnManager.TurnPhase.IDLE, "AI-mode match starts in an active round")
	# A separate policy drives the scripted human's choices only; it never acts for the AI.
	var human_policy := SimpleAI.new(0)
	human_policy.setup(0, mm, tm, cr, rm, ev)
	var hand_row: HBoxContainer = screen.get_node("%HandRow")
	var ai_own_hud: PlayerHud = screen.get_node("%OpponentHud")
	var ai_ammo_label: Label = ai_own_hud.get_node("%AmmoLabel")

	var frames := 0
	var human_actions := 0
	var saw_ai_turn := false
	var saw_ai_hand_hidden := false
	var saw_ai_ammo_hidden := false
	var ai_played_cards := 0
	var ai_used_reaction := 0
	while mm.match_winner_id == "" and frames < 30000:
		frames += 1
		await process_frame
		if mm.match_winner_id != "":
			break
		if not mm.round_active and mm.phase == MatchManager.Phase.ROUND_END:
			var round_button: Button = screen.get_node("%NextRoundButton")
			_check(round_button.visible, "round-end shows the next-round button")
			round_button.pressed.emit()
			await process_frame
			continue
		if not mm.round_active or mm.phase != MatchManager.Phase.BATTLE:
			continue
		if rm.is_window_open():
			var info := rm.get_window_info()
			if int(info.get("responder", -1)) == 0:
				# Scripted human reaction choice through the real reaction screen handler.
				var choice := human_policy.choose_reaction()
				if choice != "":
					screen._on_reaction_choice_pressed(choice)
				else:
					screen._on_pass_reaction_pressed()
				await process_frame
			continue
		if tm.phase == TurnManager.TurnPhase.MAIN and tm.active_player_index == 1:
			saw_ai_turn = true
			if hand_row.get_child_count() == 0:
				saw_ai_hand_hidden = true
			if not ai_ammo_label.visible:
				saw_ai_ammo_hidden = true
			# Do not act: the AI driver must resolve its own turn.
			continue
		if tm.phase == TurnManager.TurnPhase.MAIN and tm.active_player_index == 0:
			var intel_overlay: Control = screen.get_node("%IntelOverlay")
			if intel_overlay.visible:
				var close_intel: Button = screen.get_node("%CloseIntelButton")
				close_intel.pressed.emit()
			var plan := human_policy.choose_action()
			var plan_type := str(plan.get("type", "wait"))
			if plan_type == "play":
				var card := CardDB.get_by_id(str(plan.get("card_id", "")))
				if card != null:
					screen._play_card(card)
					human_actions += 1
					await process_frame
			elif plan_type == "end_turn":
				screen._on_end_turn_pressed()
				human_actions += 1
				await process_frame

	_check(mm.match_winner_id != "", "human-vs-AI full match completes without manual input on AI turns")
	_check(mm.phase == MatchManager.Phase.MATCH_END, "completed match reaches MATCH_END")
	_check(frames < 30000, "match did not hit the test safety frame limit")
	_check(saw_ai_turn, "AI had at least one Main-phase turn")
	_check(saw_ai_hand_hidden, "AI hand cards are never rendered to the human during AI turns")
	_check(saw_ai_ammo_hidden, "AI ammo stays hidden from the human")
	for entry in logger.get_entries():
		if str(entry.get("actor", "")) == "player_1":
			if str(entry.get("type", "")) == "card_play":
				ai_played_cards += 1
			elif str(entry.get("type", "")) == "reaction":
				ai_used_reaction += 1
	_check(ai_played_cards > 0, "AI played cards on its own turns")
	_check(human_actions > 0, "scripted human also took actions during the match")
	var winner: PlayerState = null
	for player in mm.players:
		if player.player_id == mm.match_winner_id:
			winner = player
	_check(winner != null and winner.rounds_won >= MatchManager.ROUNDS_TO_WIN, "match winner reached two round wins")
	print("PHASE11 full match: rounds=%d winner=%s ai_plays=%d ai_reactions=%d human_actions=%d frames=%d" % [
		mm.round_number, mm.match_winner_id, ai_played_cards, ai_used_reaction, human_actions, frames,
	])
	screen.queue_free()
	await process_frame
	GameSession.clear()
