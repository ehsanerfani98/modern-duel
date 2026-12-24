class_name ReactionManager
extends RefCounted
## Reaction system (GDD section 8): the reaction window, the five reaction cards
## and the limit of one reaction per opponent turn.
## Reactions are free (no energy), consume the card and need a valid trigger.
## A reaction never opens another reaction window (no reaction to reaction).
## The window logic is time-driven; the UI ticks it with check_timeout().

signal window_opened(info: Dictionary)
signal window_closed(info: Dictionary)

var match_manager: MatchManager
var turn_manager: TurnManager
var combat_resolver: CombatResolver
var window_open := false

var _incoming: Dictionary = {}
var _info: Dictionary = {}
var _deadline_ms := 0
var _window_seq := 0
var _blocked_reason := ""
var _reacting := false

func attach(manager: MatchManager, turns: TurnManager, resolver: CombatResolver) -> void:
	match_manager = manager
	turn_manager = turns
	combat_resolver = resolver
	reset()
	if turns != null and not turns.reaction_window_opened.is_connected(_on_reaction_window_opened):
		turns.reaction_window_opened.connect(_on_reaction_window_opened)
	if manager != null and not manager.round_started.is_connected(_on_round_started):
		manager.round_started.connect(_on_round_started)

func reset() -> void:
	window_open = false
	_incoming = {}
	_info = {}
	_deadline_ms = 0
	_blocked_reason = ""
	_reacting = false

func _on_round_started(_round_number: int, _starting_player: int) -> void:
	reset()

func is_window_open() -> bool:
	return window_open

func get_window_info() -> Dictionary:
	return _info.duplicate(true) if window_open else {}

func time_left_ms(now_ms: int = -1) -> int:
	if not window_open:
		return 0
	var now := _now(now_ms)
	return maxi(0, _deadline_ms - now)

## Reaction cards in the responder's hand that are valid for this window.
func available_reactions(responder_index: int = -1) -> Array[CardData]:
	var result: Array[CardData] = []
	if not window_open or _blocked_reason != "" or match_manager == null:
		return result
	var index := responder_index
	if index < 0:
		index = int(_info.get("responder", -1))
	if index < 0 or index >= MatchManager.PLAYER_COUNT:
		return result
	var responder := match_manager.players[index]
	if not responder.can_react():
		return result
	var incoming := _incoming_card()
	for card in responder.hand:
		if card != null and card.is_reaction() and _trigger_valid(card, incoming):
			result.append(card)
	return result

## Checks whether a reaction card could be used right now.
## Returns {"ok": bool, "reason": String}. Reasons: no_window, reaction_to_reaction,
## stunned, no_reactions_left, not_reaction, not_in_hand, trigger_not_met,
## invalid_cancel_op.
func can_react(card_or_id: Variant, options: Dictionary = {}) -> Dictionary:
	var card := _resolve_card(card_or_id)
	var reason := _validate(card, options)
	return {"ok": reason == "", "reason": reason, "card_id": card.id if card != null else ""}

## Uses a reaction card: free of energy, card consumed, one reaction per turn.
## Returns {"ok", "reason", "card_id", "result", "counterattack", "window"}.
## Reasons: no_window, timeout, reaction_to_reaction, stunned, no_reactions_left,
##          not_reaction, not_in_hand, trigger_not_met, invalid_cancel_op.
func react(card_or_id: Variant, options: Dictionary = {}, now_ms: int = -1) -> Dictionary:
	if not window_open:
		return {"ok": false, "reason": "no_window", "card_id": ""}
	if _now(now_ms) >= _deadline_ms:
		_do_pass()
		return {"ok": false, "reason": "timeout", "card_id": ""}
	var card := _resolve_card(card_or_id)
	var reason := _validate(card, options)
	if reason != "":
		return {"ok": false, "reason": reason, "card_id": card.id if card != null else ""}
	var responder_index := int(_info.get("responder", -1))
	var responder := match_manager.players[responder_index]
	var reaction_options := {}
	if card.has_effect("cancel_ability"):
		var ops := _cancellable_ops(_incoming_card())
		var chosen := str(options.get("cancelled_op", ""))
		if chosen == "" and not ops.is_empty():
			chosen = ops[0]
		reaction_options["cancelled_op"] = chosen

	# Pay the reaction: no energy, card goes from hand to discard, limit drops to 0.
	responder.reactions_left_this_turn = maxi(0, responder.reactions_left_this_turn - 1)
	responder.remove_from_hand(card)
	responder.discard_pile.append(card)
	_log("reaction", "%s واکنش «%s» را بازی کرد" % [responder.display_name, card.name], responder.player_id, false, {
		"player": responder_index, "card": card.id,
		"against": str(_incoming.get("card_id", "")), "actor": int(_incoming.get("actor", -1)),
	})

	_reacting = true
	var result := combat_resolver.resolve_pending(card.id, reaction_options)
	var counter := {}
	if card.trigger == CardData.Trigger.ON_BEING_ATTACKED and card.type == CardData.Type.ATTACK:
		counter = _apply_counterattack(responder_index, int(_incoming.get("actor", -1)), card, result)
	_reacting = false
	var info := _close_window(card, counter)
	return {"ok": true, "reason": "", "card_id": card.id, "result": result, "counterattack": counter, "window": info}

## The responder declines to react. The card resolves without a reaction.
func pass_reaction() -> Dictionary:
	if not window_open:
		return {"ok": false, "reason": "no_window", "card_id": ""}
	if _reacting or combat_resolver == null:
		return {"ok": false, "reason": "no_window", "card_id": ""}
	return _do_pass()

## Auto-passes the window when the choice time has run out.
## Returns true when the timeout closed the window.
func check_timeout(now_ms: int = -1) -> bool:
	if not window_open or _reacting or _blocked_reason != "":
		return false
	if _now(now_ms) < _deadline_ms:
		return false
	_do_pass()
	return true

func _do_pass() -> Dictionary:
	var responder_index := int(_info.get("responder", -1))
	_reacting = true
	var result := combat_resolver.resolve_pending("")
	_reacting = false
	_log("reaction_passed", "%s واکنش نداد" % _responder_name(responder_index), _responder_id(responder_index), false, {
		"player": responder_index, "against": str(_incoming.get("card_id", "")), "reason": "pass",
	})
	var info := _close_window(null, {})
	return {"ok": true, "reason": "", "card_id": "", "result": result, "window": info}

func _on_reaction_window_opened(active_player: int, responder_index: int, context: Dictionary) -> void:
	_incoming = context.duplicate(true)
	_blocked_reason = ""
	var card := CardDB.get_by_id(str(context.get("card_id", "")))
	# Reactions cannot be answered with another reaction.
	if bool(context.get("is_reaction", false)) or (card != null and card.is_reaction()):
		_blocked_reason = "reaction_to_reaction"
	_window_seq += 1
	var now := Time.get_ticks_msec()
	_deadline_ms = now + ReactionSettings.WINDOW_TIMEOUT_MS
	window_open = true
	_info = _build_info(active_player, responder_index, card, now)
	window_opened.emit(_info.duplicate(true))

func _build_info(active_player: int, responder_index: int, card: CardData, now_ms: int) -> Dictionary:
	var options: Array[String] = []
	for option in available_reactions(responder_index):
		options.append(option.id)
	return {
		"seq": _window_seq,
		"active_player": active_player,
		"responder": responder_index,
		"card_id": card.id if card != null else "",
		"card_name": card.name if card != null else "",
		"is_attack": card != null and card.type == CardData.Type.ATTACK and not card.is_reaction(),
		"direct": DamageCalculator.is_direct_attack(card),
		"attack_level": card.attack_level if card != null else CardData.AttackLevel.NONE,
		"options": options,
		"timeout_ms": ReactionSettings.WINDOW_TIMEOUT_MS,
		"started_ms": now_ms,
		"deadline_ms": _deadline_ms,
		"blocked_reason": _blocked_reason,
	}

func _validate(card: CardData, options: Dictionary) -> String:
	if not window_open:
		return "no_window"
	if _blocked_reason != "":
		return _blocked_reason
	if _reacting or match_manager == null:
		return "no_window"
	var responder_index := int(_info.get("responder", -1))
	if responder_index < 0 or responder_index >= MatchManager.PLAYER_COUNT:
		return "no_window"
	var responder := match_manager.players[responder_index]
	if StatusEffectManager.blocks_reactions(responder):
		return "stunned"
	if responder.reactions_left_this_turn <= 0:
		return "no_reactions_left"
	var incoming := _incoming_card()
	if bool(_incoming.get("is_reaction", false)) or (incoming != null and incoming.is_reaction()):
		return "reaction_to_reaction"
	if card == null or not card.is_reaction():
		return "not_reaction"
	if not responder.hand.has(card):
		return "not_in_hand"
	if not _trigger_valid(card, incoming):
		return "trigger_not_met"
	if card.has_effect("cancel_ability"):
		var ops := _cancellable_ops(incoming)
		var chosen := str(options.get("cancelled_op", ""))
		if chosen != "" and not (chosen in ops):
			return "invalid_cancel_op"
	return ""

func _trigger_valid(card: CardData, incoming: CardData) -> bool:
	if incoming == null or incoming.is_reaction():
		return false
	match card.trigger:
		CardData.Trigger.ON_DIRECT_ATTACK:
			return DamageCalculator.is_direct_attack(incoming)
		CardData.Trigger.ON_ATTACK:
			return incoming.type == CardData.Type.ATTACK
		CardData.Trigger.ON_BEING_ATTACKED:
			return incoming.type == CardData.Type.ATTACK
		CardData.Trigger.ON_ABILITY:
			return not _cancellable_ops(incoming).is_empty()
		CardData.Trigger.ON_SPECIAL_ATTACK:
			return incoming.attack_level == CardData.AttackLevel.ENHANCED or incoming.attack_level == CardData.AttackLevel.EXECUTION
	return false

## Effect operations that Disrupt can cancel.
static func _cancellable_ops(card: CardData) -> Array[String]:
	var ops: Array[String] = []
	if card == null:
		return ops
	for effect in card.effects:
		var op := str(effect.get("op", ""))
		if op == "" or op == "execute" or op in CombatResolver.REACTION_OPS:
			continue
		if not (op in ops):
			ops.append(op)
	return ops

## Counterattack deals its damage to the attacker after the attack resolved.
## It does not trigger on a jammed or missed shot, or after the round ended.
func _apply_counterattack(responder_index: int, attacker_index: int, card: CardData, attack_result: Dictionary) -> Dictionary:
	if match_manager == null or not match_manager.round_active:
		return {}
	if bool(attack_result.get("jammed", false)) or bool(attack_result.get("miss", false)):
		return {}
	if responder_index < 0 or attacker_index < 0:
		return {}
	if responder_index >= match_manager.players.size() or attacker_index >= match_manager.players.size():
		return {}
	var responder := match_manager.players[responder_index]
	var attacker := match_manager.players[attacker_index]
	if responder.is_defeated() or attacker.is_defeated():
		return {}
	var calc := DamageCalculator.compute_attack(responder, attacker, card, match_manager.rng, {})
	var final := int(calc.get("final", 0))
	var shield_before := attacker.shield
	var hp_before := attacker.hp
	var hp_loss := attacker.take_damage(final)
	var counter := {
		"damage": final, "hp_loss": hp_loss, "shield_absorbed": shield_before - attacker.shield,
		"hp_before": hp_before, "hp_after": attacker.hp, "round_ended": false,
	}
	_log("counterattack", "%s ضدحمله زد: %d آسیب به %s" % [responder.display_name, final, attacker.display_name], responder.player_id, false, {
		"player": responder_index, "target": attacker_index, "card": card.id,
		"damage": final, "hp_loss": hp_loss, "shield_absorbed": counter["shield_absorbed"],
		"hp_before": hp_before, "hp_after": attacker.hp,
	})
	if attacker.is_defeated():
		match_manager.check_round_end()
	counter["round_ended"] = not match_manager.round_active
	return counter

func _close_window(card: CardData, counter: Dictionary) -> Dictionary:
	var info := _info.duplicate(true)
	info["closed"] = true
	info["reaction_card_id"] = card.id if card != null else ""
	info["counterattack"] = counter.duplicate(true)
	window_open = false
	_blocked_reason = ""
	_incoming = {}
	_info = {}
	_deadline_ms = 0
	window_closed.emit(info.duplicate(true))
	return info

func _incoming_card() -> CardData:
	return CardDB.get_by_id(str(_incoming.get("card_id", "")))

func _resolve_card(card_or_id: Variant) -> CardData:
	if card_or_id is CardData:
		return card_or_id as CardData
	if card_or_id is String or card_or_id is StringName:
		return CardDB.get_by_id(str(card_or_id))
	return null

func _responder_name(index: int) -> String:
	if match_manager == null or index < 0 or index >= match_manager.players.size():
		return ""
	return match_manager.players[index].display_name

func _responder_id(index: int) -> String:
	if match_manager == null or index < 0 or index >= match_manager.players.size():
		return "system"
	return match_manager.players[index].player_id

func _now(now_ms: int) -> int:
	return now_ms if now_ms >= 0 else Time.get_ticks_msec()

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)
