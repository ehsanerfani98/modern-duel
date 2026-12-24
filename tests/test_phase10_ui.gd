extends SceneTree
## Phase 10 check: battle UI with hand, targeting, reaction window, log,
## environment event, status/equipment display and hidden information control.
## Run: godot --headless --path . --script tests/test_phase10_ui.gd

var _failures := 0
var _screen: Control

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	await _test_battle_ui()
	print("PHASE10 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _hand_views() -> Array:
	var row: HBoxContainer = _screen.get_node("%HandRow")
	return row.get_children()

func _find_hand_view(card_id: String) -> HandCard:
	for child in _hand_views():
		var view := child as HandCard
		if view != null and view.card_id == card_id:
			return view
	return null

func _press_target_option() -> void:
	var list: VBoxContainer = _screen.get_node("%TargetList")
	var buttons := list.get_children()
	if buttons.is_empty():
		return
	(buttons[0] as Button).pressed.emit()

func _find_reaction_button(card_id: String) -> Button:
	var box: VBoxContainer = _screen.get_node("%ReactionButtons")
	for child in box.get_children():
		var button := child as Button
		if button != null and str(button.get_meta("card_id", "")) == card_id:
			return button
	return null

func _log_text() -> String:
	var box: VBoxContainer = _screen.get_node("%LogList")
	var text := ""
	for child in box.get_children():
		var label := child as Label
		if label != null:
			text += label.text + "\n"
	return text

func _test_battle_ui() -> void:
	GameSession.clear()
	var packed: PackedScene = load("res://scenes/ui/BattleScreen.tscn")
	_check(packed != null, "BattleScreen.tscn loads")
	if packed == null:
		return
	_screen = packed.instantiate()
	_screen.theme = UiTheme.build()
	root.add_child(_screen)
	await process_frame
	await process_frame

	var mm: MatchManager = _screen.match_manager
	var tm: TurnManager = _screen.turn_manager
	var events: RandomEventManager = _screen.event_manager
	var combat: CombatResolver = _screen.combat_resolver
	var reactions: ReactionManager = _screen.reaction_manager
	var logger := root.get_node("BattleLogManager")
	_check(mm.round_active and tm.phase == TurnManager.TurnPhase.MAIN, "round starts in MAIN")
	_check(events.has_active_event(), "a random environment event is active")

	# Force a known event: Power Outage only affects info cards.
	events.select_event("power_outage")
	_screen._refresh()
	await process_frame
	var event_title: Label = _screen.get_node("%EventTitle")
	_check("قطع برق" in event_title.text, "event panel shows the active event")

	var p0: PlayerState = mm.players[0]
	var p1: PlayerState = mm.players[1]
	var hand_title: Label = _screen.get_node("%HandTitle")
	var hand_row: HBoxContainer = _screen.get_node("%HandRow")
	_check(hand_row.get_child_count() == p0.hand.size(), "hand shows every card of the active player")
	_check(p0.display_name in hand_title.text, "hand title names the active player")
	var opponent_hand_label: Label = _screen.get_node("%OpponentHud").get_node("%HandLabel")
	_check("%s کارت" % UiTheme.fa_number(p1.hand.size()) in opponent_hand_label.text, "opponent HUD shows only the hand count")

	# Status and equipment display is public information.
	p1.add_status("marked", 2)
	if not p1.equipment.has("armor"):
		p1.equipment.append("armor")
	_screen._refresh()
	await process_frame
	var opponent_status: Label = _screen.get_node("%OpponentHud").get_node("%StatusLabel")
	var opponent_equipment: Label = _screen.get_node("%OpponentHud").get_node("%EquipmentLabel")
	_check(StatusEffectManager.display_name("marked") in opponent_status.text, "HUD shows opponent statuses")
	_check(StatusEffectManager.equipment_display_name("armor") in opponent_equipment.text, "HUD shows opponent equipment")
	var public_view := p1.get_public_view()
	_check(not public_view.has("hand") and not public_view.has("ammo"), "public view hides hand and ammo")

	# Play a simple card from the hand widgets.
	var log_before: int = logger.get_public_entries().size()
	p0.hand.clear()
	p0.hand.append(CardDB.get_by_id("trench"))
	p0.energy = 3
	_screen._refresh()
	await process_frame
	var trench_view := _find_hand_view("trench")
	_check(trench_view != null, "hand widget for trench exists")
	if trench_view != null:
		trench_view.card_clicked.emit("trench")
	await process_frame
	_check(p0.has_status("covered"), "playing trench via the UI applies Covered")
	_check(p0.energy == 2, "playing a card via the UI spends energy")
	_check(logger.get_public_entries().size() > log_before, "card play adds a public log entry")
	_check(_log_text().length() > 0, "log panel shows public entries")

	# Targeting and a real reaction through the reaction window.
	p0.hand.clear()
	p0.hand.append(CardDB.get_by_id("aimed_shot"))
	p0.energy = 3
	p0.ammo = 3
	p1.hand.clear()
	p1.hand.append(CardDB.get_by_id("dodge"))
	p1.hand.append(CardDB.get_by_id("take_cover"))
	p1.reactions_left_this_turn = 1
	p0.remove_status("covered")
	_screen._refresh()
	await process_frame
	var aimed_view := _find_hand_view("aimed_shot")
	_check(aimed_view != null, "hand widget for aimed_shot exists")
	if aimed_view != null:
		aimed_view.card_clicked.emit("aimed_shot")
	await process_frame
	var target_overlay: Control = _screen.get_node("%TargetOverlay")
	var target_list: VBoxContainer = _screen.get_node("%TargetList")
	_check(target_overlay.visible, "target selection opens for an enemy card")
	_check(target_list.get_child_count() == 1, "target list offers the opponent")
	var hp_before := p1.hp
	_press_target_option()
	await process_frame
	var reaction_overlay: Control = _screen.get_node("%ReactionOverlay")
	var reaction_timer: Label = _screen.get_node("%ReactionTimer")
	_check(reaction_overlay.visible, "reaction window opens in the UI")
	_check("ثانیه" in reaction_timer.text, "reaction window shows the countdown")
	_check(_hand_views().is_empty(), "the active player's hand is hidden during the reaction window")
	var dodge_button := _find_reaction_button("dodge")
	_check(dodge_button != null, "dodge is offered as a reaction")
	if dodge_button != null:
		dodge_button.pressed.emit()
	await process_frame
	_check(not reaction_overlay.visible, "reaction window closes after the choice")
	_check(not p1.hand.has(CardDB.get_by_id("dodge")), "the reaction card is consumed")
	_check(p1.hp == hp_before, "dodge cancels the attack")
	_check("واکنش" in _log_text(), "reaction appears in the public log")

	# Second play: no reactions left, so pass the window.
	p0.hand.clear()
	p0.hand.append(CardDB.get_by_id("standard_shot"))
	p0.energy = 3
	p1.reactions_left_this_turn = 0
	_screen._refresh()
	await process_frame
	var shot_view := _find_hand_view("standard_shot")
	if shot_view != null:
		shot_view.card_clicked.emit("standard_shot")
	await process_frame
	_press_target_option()
	await process_frame
	_check(reaction_overlay.visible, "reaction window opens again")
	var pass_button: Button = _screen.get_node("%PassReactionButton")
	pass_button.pressed.emit()
	await process_frame
	_check(not reaction_overlay.visible, "passing closes the reaction window")
	_check(not p0.hand.has(CardDB.get_by_id("standard_shot")), "played card leaves the hand")

	# Intel popup: spy reveals hidden hand cards to its owner only.
	p0.hand.clear()
	p0.hand.append(CardDB.get_by_id("spy"))
	p0.energy = 3
	p1.hand.clear()
	p1.hand.append(CardDB.get_by_id("take_cover"))
	p1.hand.append(CardDB.get_by_id("bayonet_strike"))
	_screen._refresh()
	await process_frame
	var spy_view := _find_hand_view("spy")
	if spy_view != null:
		spy_view.card_clicked.emit("spy")
	await process_frame
	var spy_check := combat.can_play(0, CardDB.get_by_id("spy"))
	_check(int(spy_check.get("cost", 0)) == 2, "event raises the spy cost to 2")
	_press_target_option()
	await process_frame
	# Spy opens a reaction window; pass it so the card can resolve.
	if reaction_overlay.visible:
		_screen.get_node("%PassReactionButton").pressed.emit()
		await process_frame
		await process_frame
	var intel_overlay: Control = _screen.get_node("%IntelOverlay")
	var intel_text: Label = _screen.get_node("%IntelText")
	_check(intel_overlay.visible, "intel popup opens after spy")
	_check("پناه گرفتن" in intel_text.text, "intel popup shows revealed card names")
	_screen.get_node("%CloseIntelButton").pressed.emit()
	await process_frame
	_check(not intel_overlay.visible, "closing the intel popup works")

	# Hidden log entries must never reach the log panel.
	var leak := false
	var panel_text := _log_text()
	for entry in logger.get_entries(true):
		if bool(entry.get("hidden", false)) and str(entry.get("text", "")) in panel_text:
			leak = true
	_check(not leak, "hidden log entries are not shown in the UI")

	# End turn through the button: the hand must switch to the other player.
	var end_button: Button = _screen.get_node("%EndTurnButton")
	_check(not end_button.disabled, "end turn is enabled in MAIN")
	end_button.pressed.emit()
	await process_frame
	_check(tm.active_player_index == 1, "end turn passes to player 2")
	_check(p1.display_name in hand_title.text, "hand title switches to player 2")
	_check(hand_row.get_child_count() == p1.hand.size(), "hand shows player 2 cards")

	_screen.queue_free()
	await process_frame
	GameSession.clear()
