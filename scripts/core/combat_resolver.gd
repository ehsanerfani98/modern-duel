class_name CombatResolver
extends RefCounted
## The only path that executes cards (GDD sections 6, 8, 9 and 10).
## Flow: validate -> pay energy -> remove card from hand -> [Reaction Window] ->
##       Resolution (attack chain, effects, weapon, log) -> round end check.
## It connects to TurnManager.resolution_started, so every card passes through here.

signal card_resolved(result: Dictionary)

const HANDLED_OPS: PackedStringArray = [
	"status", "shield", "heal", "draw", "gain_energy", "reload",
	"set_weapon_state", "jam_modifier", "reveal_hand", "reveal_traps",
	"estimate_ammo", "weaken_next_attack", "steal_card", "cancel_direct_attack",
	"reduce_damage", "cancel_ability", "weaken_special_attack", "execute",
]

## Operations that only work from a Reaction Window (phase 7).
const REACTION_OPS: PackedStringArray = [
	"cancel_direct_attack", "reduce_damage", "cancel_ability", "weaken_special_attack",
]

var match_manager: MatchManager
var turn_manager: TurnManager
## Optional environmental event manager; active events can raise card costs.
var event_manager: RandomEventManager = null
var last_result: Dictionary = {}

## Per player: combo tag -> turn index when the tag was played.
var _combo_memory: Array[Dictionary] = [{}, {}]
## Per player: turn index of the latest misleading information received.
var _misinformation: Array[int] = [0, 0]

func attach(manager: MatchManager, turns: TurnManager, events: RandomEventManager = null) -> void:
	match_manager = manager
	turn_manager = turns
	event_manager = events
	reset()
	if turns != null and not turns.resolution_started.is_connected(_on_resolution_started):
		turns.resolution_started.connect(_on_resolution_started)
	if manager != null and not manager.round_started.is_connected(_on_round_started):
		manager.round_started.connect(_on_round_started)

func reset() -> void:
	_combo_memory = [{}, {}]
	_misinformation = [0, 0]
	last_result = {}

func _on_round_started(_round_number: int, _starting_player: int) -> void:
	reset()

func has_combo_tag(player_index: int, tag: String) -> bool:
	return _active_tags(player_index).has(tag)

func has_misinformation(player_index: int) -> bool:
	if turn_manager == null or player_index < 0 or player_index >= _misinformation.size():
		return false
	return _misinformation[player_index] == turn_manager.turn_index

## Plays a card from the hand of player_index.
## Returns {"ok", "reason", "pending", "card_id", ...}. When "pending" is true the
## reaction window is open; call resolve_pending() to finish the card.
## Reasons: invalid, not_active_turn, wrong_phase, not_in_hand, reaction_only,
##          trigger_not_met, no_ammo, no_energy.
func play_card(player_index: int, card: CardData, _options: Dictionary = {}) -> Dictionary:
	if match_manager == null or turn_manager == null:
		return {"ok": false, "reason": "invalid", "pending": false, "card_id": ""}
	if card == null:
		return {"ok": false, "reason": "invalid", "pending": false, "card_id": ""}
	var rejected := {"ok": false, "pending": false, "card_id": card.id}
	if not match_manager.round_active or not match_manager.phase == MatchManager.Phase.BATTLE:
		rejected["reason"] = "not_active_turn"
		return rejected
	if turn_manager.active_player_index != player_index or player_index < 0 or player_index >= MatchManager.PLAYER_COUNT:
		rejected["reason"] = "not_active_turn"
		return rejected
	if turn_manager.phase != TurnManager.TurnPhase.MAIN:
		rejected["reason"] = "wrong_phase"
		return rejected
	var validation := _validate_play(player_index, card)
	if not bool(validation.get("ok", false)):
		return validation
	var cost := int(validation.get("cost", card.cost))
	var player := match_manager.players[player_index]
	if not turn_manager.try_pay_for_card(player_index, card, cost):
		rejected["reason"] = "no_energy"
		return rejected

	player.remove_from_hand(card)
	player.discard_pile.append(card)
	_log("card_play", "%s کارت «%s» را بازی کرد" % [player.display_name, card.name], player.player_id, false, {
		"player": player_index, "card": card.id, "target": 1 - player_index, "cost": cost,
	})

	var context := {"actor": player_index, "card_id": card.id, "options": {}, "cost": cost}
	if card.reaction_window:
		context["reaction_card_id"] = ""
		context["reaction_options"] = {}
		turn_manager.open_reaction_window(context)
		return {"ok": true, "reason": "", "pending": true, "card_id": card.id, "window_open": true}
	turn_manager.begin_resolution(context)
	var result := last_result.duplicate(true)
	result["ok"] = true
	result["reason"] = ""
	result["pending"] = false
	return result

## Closes the reaction window and resolves the pending card.
## reaction_card_id is the defensive reaction chosen by the opponent ("" = no reaction).
func resolve_pending(reaction_card_id: String = "", reaction_options: Dictionary = {}) -> Dictionary:
	if turn_manager == null or match_manager == null:
		return {}
	if turn_manager.phase != TurnManager.TurnPhase.REACTION_WINDOW:
		return {}
	turn_manager.current_context["reaction_card_id"] = reaction_card_id
	turn_manager.current_context["reaction_options"] = reaction_options.duplicate(true)
	turn_manager.close_reaction_window()
	return last_result.duplicate(true)

## Checks whether a card can be played now without changing any state.
## Returns {"ok", "reason", "pending", "card_id", "cost"}; reasons match play_card().
func can_play(player_index: int, card: CardData) -> Dictionary:
	return _validate_play(player_index, card)

func _validate_play(player_index: int, card: CardData) -> Dictionary:
	if match_manager == null or turn_manager == null:
		return {"ok": false, "reason": "invalid", "pending": false, "card_id": ""}
	if card == null:
		return {"ok": false, "reason": "invalid", "pending": false, "card_id": ""}
	var rejected := {"ok": false, "pending": false, "card_id": card.id}
	if not match_manager.round_active or not match_manager.phase == MatchManager.Phase.BATTLE:
		rejected["reason"] = "not_active_turn"
		return rejected
	if turn_manager.active_player_index != player_index or player_index < 0 or player_index >= MatchManager.PLAYER_COUNT:
		rejected["reason"] = "not_active_turn"
		return rejected
	if turn_manager.phase != TurnManager.TurnPhase.MAIN:
		rejected["reason"] = "wrong_phase"
		return rejected
	var player := match_manager.players[player_index]
	var opponent := match_manager.players[1 - player_index]
	if not player.hand.has(card):
		rejected["reason"] = "not_in_hand"
		return rejected
	if card.is_reaction():
		rejected["reason"] = "reaction_only"
		return rejected
	if not _trigger_met(player, opponent, card):
		rejected["reason"] = "trigger_not_met"
		return rejected
	if card.uses_ammo and player.ammo <= 0:
		rejected["reason"] = "no_ammo"
		return rejected
	var cost := card.cost
	if event_manager != null:
		cost = event_manager.get_card_cost(player_index, card)
	if not player.can_afford(cost):
		rejected["reason"] = "no_energy"
		return rejected
	return {"ok": true, "reason": "", "pending": false, "card_id": card.id, "cost": cost}

func _trigger_met(player: PlayerState, opponent: PlayerState, card: CardData) -> bool:
	match card.trigger:
		CardData.Trigger.TARGET_MARKED:
			return opponent.has_status("marked")
		CardData.Trigger.TARGET_VULNERABLE:
			return opponent.is_vulnerable()
		_:
			return true

func _on_resolution_started(context: Dictionary) -> void:
	var result := _resolve_context(context)
	last_result = result
	turn_manager.finish_resolution()
	card_resolved.emit(result.duplicate(true))

func _resolve_context(context: Dictionary) -> Dictionary:
	var card_id := str(context.get("card_id", ""))
	var card := CardDB.get_by_id(card_id)
	var actor_index := int(context.get("actor", -1))
	var result := {
		"ok": true, "card_id": card_id, "actor": actor_index, "target": 1 - actor_index,
		"cost": int(context.get("cost", 0)),
		"miss": false, "jammed": false, "cancelled": false, "cancel_reason": "",
		"executed": false, "damage": 0, "hp_loss": 0, "shield_absorbed": 0,
		"combos": [] as Array[String], "statuses_applied": [], "effect_results": [],
		"reloaded": 0, "drawn": 0, "stolen": "", "stolen_cards": [], "revealed": [], "ammo_estimate": "",
		"attack": {}, "reaction_card_id": str(context.get("reaction_card_id", "")),
		"cancel_ability": "", "round_ended": false,
	}
	if card == null or match_manager == null or actor_index < 0 or actor_index >= MatchManager.PLAYER_COUNT:
		result["ok"] = false
		return result
	var target_index := 1 - actor_index
	var actor := match_manager.players[actor_index]
	var target := match_manager.players[target_index]
	var rng := match_manager.rng
	var reaction_options: Dictionary = context.get("reaction_options", {})
	var reaction_card: CardData = null
	if result["reaction_card_id"] != "":
		reaction_card = CardDB.get_by_id(result["reaction_card_id"])

	# 1. Random accuracy cards (e.g. uncertain_shot): all chance rolls go through RandomResolver.
	if card.randomness.has("hit_chance"):
		var outcome := match_manager.random_resolver.roll_hit(card, actor.display_name, actor.player_id, actor_index)
		if not bool(outcome.get("hit", true)):
			result["miss"] = true
			_record_combo_tags(actor_index, card)
			result["round_ended"] = not match_manager.round_active
			return result

	# 2. Information combo: Spy + Deception makes misleading information.
	if "deception" in card.combo_tags and _active_tags(actor_index).has("spy"):
		result["combos"].append("spy_deception")
		_misinformation[target_index] = turn_manager.turn_index if turn_manager != null else 0
		_log("combo", "%s: ترکیب «%s» — اطلاعات گمراه‌کننده ایجاد شد" % [actor.display_name, CombatSettings.COMBO_LABELS["spy_deception"]], actor.player_id, false, {
			"player": actor_index, "combo": "spy_deception", "target": target_index,
		})

	# 3. Attack cards.
	if card.type == CardData.Type.ATTACK and not card.is_reaction():
		if card.uses_ammo:
			var shot := WeaponManager.attempt_shot(actor, rng)
			if shot == WeaponManager.ShotResult.JAMMED:
				result["jammed"] = true
				result["round_ended"] = not match_manager.round_active
				return result
			if shot != WeaponManager.ShotResult.FIRED:
				result["cancel_reason"] = "no_ammo"
				return result
		var calc := DamageCalculator.compute_attack(actor, target, card, rng, {
			"combo_memory": _active_tags(actor_index),
			"reaction_card": reaction_card,
		})
		result["attack"] = calc
		for combo_id in calc.get("combos", []):
			var combo_text := str(combo_id)
			if result["combos"].has(combo_text):
				continue
			result["combos"].append(combo_text)
			_log("combo", "%s: ترکیب «%s» فعال شد" % [actor.display_name, CombatSettings.COMBO_LABELS.get(combo_text, combo_text)], actor.player_id, false, {
				"player": actor_index, "combo": combo_text, "target": target_index,
			})
		if calc.get("cancelled", false):
			result["cancelled"] = true
			result["cancel_reason"] = str(calc.get("cancel_reason", "cancelled"))
			_log("attack_cancelled", "حمله %s با واکنش %s خنثی شد" % [actor.display_name, reaction_card.name if reaction_card != null else ""], actor.player_id, false, {
				"player": actor_index, "card": card.id, "reaction": result["reaction_card_id"], "reason": result["cancel_reason"],
			})
			if card.attack_level != CardData.AttackLevel.EXECUTION:
				actor.next_attack_penalty = 0
			return result
		if calc.get("executed", false):
			result["executed"] = true
			var hp_before := target.hp
			_log("execution", "%s حمله مرگبار را روی %s اجرا کرد" % [actor.display_name, target.display_name], actor.player_id, false, {
				"player": actor_index, "target": target_index, "card": card.id,
			})
			match_manager.on_execution(actor_index)
			result["hp_loss"] = hp_before - target.hp
			actor.next_attack_penalty = 0
			result["round_ended"] = not match_manager.round_active
			return result
		# Numeric damage: shield absorbs first, then HP drops.
		var shield_before := target.shield
		var hp_before_damage := target.hp
		var damage := int(calc.get("final", 0))
		var hp_loss := target.take_damage(damage)
		result["damage"] = damage
		result["hp_loss"] = hp_loss
		result["shield_absorbed"] = shield_before - target.shield
		actor.next_attack_penalty = 0
		_log("attack", "%s به %s حمله کرد: %d آسیب (جان: -%d)" % [actor.display_name, target.display_name, damage, hp_loss], actor.player_id, false, {
			"player": actor_index, "target": target_index, "card": card.id,
			"base": calc.get("base", 0), "combo_bonus": calc.get("combo_bonus", 0),
			"status_bonus": calc.get("status_bonus", 0), "equipment_bonus": calc.get("equipment_bonus", 0),
			"attacker_penalty": calc.get("attacker_penalty", 0), "raw": calc.get("raw", 0),
			"total_reduction": calc.get("total_reduction", 0), "final": damage,
			"shield_absorbed": result["shield_absorbed"], "hp_loss": hp_loss,
			"hp_before": hp_before_damage, "hp_after": target.hp, "combos": calc.get("combos", []),
		})

	# 4. Card effects.
	var cancel_op := ""
	if reaction_card != null and reaction_card.has_effect("cancel_ability"):
		cancel_op = str(reaction_options.get("cancelled_op", ""))
		if cancel_op == "":
			cancel_op = _first_cancelable_op(card)
		if cancel_op != "":
			result["cancel_ability"] = cancel_op
			_log("ability_cancelled", "%s: قابلیت «%s» کارت «%s» لغو شد" % [actor.display_name, cancel_op, card.name], actor.player_id, false, {
				"player": actor_index, "card": card.id, "op": cancel_op, "reaction": result["reaction_card_id"],
			})
	for effect in card.effects:
		var op := str(effect.get("op", ""))
		if op == "" or op == cancel_op or op in REACTION_OPS or op == "execute":
			continue
		_apply_effect(op, effect, card, actor_index, target_index, rng, result)

	# 5. Round end check after damage and effects.
	if match_manager.round_active and (target.is_defeated() or actor.is_defeated()):
		match_manager.check_round_end()
	_record_combo_tags(actor_index, card)
	result["round_ended"] = not match_manager.round_active
	return result

func _apply_effect(op: String, effect: Dictionary, card: CardData, actor_index: int, target_index: int, rng: RandomNumberGenerator, result: Dictionary) -> void:
	var actor := match_manager.players[actor_index]
	var target := match_manager.players[target_index]
	match op:
		"status":
			var status_id := str(effect.get("status", ""))
			var turns := int(effect.get("duration", card.duration))
			var status_target_index := actor_index
			if card.target == CardData.Target.ENEMY:
				status_target_index = target_index
			var status_target := match_manager.players[status_target_index]
			var applied := StatusEffectManager.apply_status(status_target, status_id, turns, actor.display_name, actor.player_id, card.id)
			if applied.get("ok", false):
				result["statuses_applied"].append({"status": status_id, "target": status_target_index, "turns": int(applied["turns"])})
		"shield":
			var amount := int(effect.get("amount", 0))
			actor.shield += amount
			result["effect_results"].append({"op": op, "amount": amount})
			_log("effect", "%s %d سپر گرفت" % [actor.display_name, amount], actor.player_id, false, {"player": actor_index, "op": op, "amount": amount})
		"heal":
			var amount := int(effect.get("amount", 0))
			var healed := actor.heal(amount)
			result["effect_results"].append({"op": op, "amount": healed})
			_log("effect", "%s %d جان بازیابی کرد" % [actor.display_name, healed], actor.player_id, false, {"player": actor_index, "op": op, "amount": healed})
		"draw":
			var count := int(effect.get("count", 0))
			var drawn_cards := DeckManager.draw_cards(actor, count, rng)
			result["drawn"] = drawn_cards.size()
			result["effect_results"].append({"op": op, "count": drawn_cards.size()})
			_log("draw", "%s %d کارت کشید" % [actor.display_name, drawn_cards.size()], actor.player_id, false, {"player": actor_index, "count": drawn_cards.size()})
		"gain_energy":
			var amount := int(effect.get("amount", 0))
			actor.gain_energy(amount)
			result["effect_results"].append({"op": op, "amount": amount})
			_log("effect", "%s %d انرژی گرفت" % [actor.display_name, amount], actor.player_id, false, {"player": actor_index, "op": op, "amount": amount})
		"reload":
			var min_add := int(effect.get("min", WeaponSettings.RELOAD_MIN))
			var max_add := int(effect.get("max", WeaponSettings.RELOAD_MAX))
			var bonus := float(card.randomness.get("bonus_chance", 0.0))
			var rolled: int = match_manager.random_resolver.roll_reload(card.randomness)
			var added := WeaponManager.reload_weapon(actor, rng, min_add, max_add, bonus, card.id, rolled)
			result["reloaded"] = added
			result["effect_results"].append({"op": op})
		"set_weapon_state":
			var state := WeaponManager.weapon_state_from_string(str(effect.get("state", "")))
			if state >= 0:
				WeaponManager.set_weapon_state(actor, state, card.id)
				result["effect_results"].append({"op": op, "state": str(effect.get("state", ""))})
		"jam_modifier":
			var delta := float(effect.get("delta", 0.0))
			var turns := int(effect.get("duration", card.duration))
			if WeaponManager.add_jam_modifier(actor, delta, turns, card.id):
				result["effect_results"].append({"op": op, "delta": delta, "turns": turns})
		"reveal_hand":
			var want := int(effect.get("count", 1))
			var pool: Array = target.hand.duplicate()
			var revealed: Array[String] = []
			for i in mini(want, pool.size()):
				var pick := rng.randi_range(0, pool.size() - 1)
				revealed.append(pool[pick].id)
				pool.remove_at(pick)
			result["revealed"] = revealed
			result["effect_results"].append({"op": op, "count": revealed.size()})
			_log("reveal_hand", "%s دست حریف را جاسوسی کرد" % actor.display_name, actor.player_id, false, {"player": actor_index, "count": revealed.size(), "card": card.id})
			_log("reveal_hand_cards", "کارت‌های دیده‌شده: %s" % ", ".join(revealed), actor.player_id, true, {"player": actor_index, "cards": revealed})
		"reveal_traps":
			result["effect_results"].append({"op": op, "traps": []})
			_log("reveal_traps", "%s تله‌های مخفی حریف را بررسی کرد" % actor.display_name, actor.player_id, false, {"player": actor_index, "traps": []})
		"estimate_ammo":
			var estimate := _ammo_estimate(target.ammo, target.magazine_capacity)
			result["ammo_estimate"] = estimate
			result["effect_results"].append({"op": op})
			_log("estimate_ammo", "%s مقدار مهمات حریف را تخمین زد" % actor.display_name, actor.player_id, false, {"player": actor_index, "card": card.id})
			_log("estimate_ammo_value", "تخمین مهمات حریف: %s" % estimate, actor.player_id, true, {"player": actor_index, "estimate": estimate})
		"weaken_next_attack":
			var amount := int(effect.get("amount", 0))
			target.next_attack_penalty += amount
			result["effect_results"].append({"op": op, "amount": amount})
			_log("effect", "حمله بعدی %s %d واحد ضعیف شد" % [target.display_name, amount], actor.player_id, false, {"player": actor_index, "target": target_index, "op": op, "amount": amount})
		"steal_card":
			var count: int = match_manager.random_resolver.roll_steal_count(card.randomness, actor.display_name, actor.player_id, actor_index)
			var stolen_cards: Array[String] = []
			for i in count:
				if target.hand.is_empty() or actor.is_hand_full():
					break
				var index: int = match_manager.random_resolver.pick_index(target.hand.size())
				var stolen: CardData = target.hand[index]
				target.remove_from_hand(stolen)
				actor.add_to_hand(stolen)
				stolen_cards.append(stolen.id)
				result["stolen_cards"].append(stolen.id)
				_log("stolen_card", "کارت سرقت‌شده: %s" % stolen.id, actor.player_id, true, {"player": actor_index, "card": stolen.id})
			if stolen_cards.is_empty():
				result["effect_results"].append({"op": op, "stolen": false})
				_log("steal", "%s نتوانست کارتی بدزدد" % actor.display_name, actor.player_id, false, {"player": actor_index, "success": false, "count": 0})
			else:
				result["stolen"] = stolen_cards[0]
				result["effect_results"].append({"op": op, "stolen": true, "count": stolen_cards.size()})
				_log("steal", "%s %d کارت تصادفی از دست حریف سرقت کرد" % [actor.display_name, stolen_cards.size()], actor.player_id, false, {"player": actor_index, "target": target_index, "success": true, "count": stolen_cards.size()})
		_:
			result["effect_results"].append({"op": op, "handled": false})

func _first_cancelable_op(card: CardData) -> String:
	for effect in card.effects:
		var op := str(effect.get("op", ""))
		if op != "" and op != "execute" and not (op in REACTION_OPS):
			return op
	return ""

static func _ammo_estimate(ammo: int, capacity: int) -> String:
	if ammo <= 0:
		return "empty"
	if ammo >= capacity:
		return "full"
	return "low"

func _active_tags(player_index: int) -> Dictionary:
	var active := {}
	if turn_manager == null or player_index < 0 or player_index >= _combo_memory.size():
		return active
	for tag in _combo_memory[player_index]:
		if int(_combo_memory[player_index][tag]) == turn_manager.turn_index:
			active[tag] = true
	return active

func _record_combo_tags(player_index: int, card: CardData) -> void:
	if turn_manager == null or player_index < 0 or player_index >= _combo_memory.size():
		return
	for tag in card.combo_tags:
		_combo_memory[player_index][str(tag)] = turn_manager.turn_index

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var logger := _get_logger()
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)

func _get_logger() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("BattleLogManager")
