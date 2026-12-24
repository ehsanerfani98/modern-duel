class_name SimpleAI
extends RefCounted
## Simple, honest AI for the human-versus-AI mode (task 11.1).
##
## Decisions are made from:
##   - its own owner view (its hand, ammo and weapon knowledge),
##   - the opponent's public PlayerState view,
##   - the public environment event and public turn state.
## It never reads the opponent's hand, ammo, deck order, discard pile or RNG.
## Every card play and reaction still goes through CombatResolver and
## ReactionManager, so the AI cannot bypass any game rule.

const TYPE_DRAFT_PREF := {
	CardData.Type.ATTACK: 68.0,
	CardData.Type.DEFENSE: 56.0,
	CardData.Type.TACTICAL: 55.0,
	CardData.Type.TRICK: 52.0,
	CardData.Type.EQUIPMENT: 49.0,
	CardData.Type.SUPPORT: 54.0,
}

## Initial preference for each card in the 30-card draft pool.
## These are only starting points; _score_draft_card() balances the deck.
const DRAFT_CARD_PREF := {
	"standard_shot": 76.0,
	"aimed_shot": 84.0,
	"burst_fire": 70.0,
	"surprise_attack": 63.0,
	"execution": 58.0,
	"uncertain_shot": 57.0,
	"counterattack": 65.0,
	"bayonet_strike": 72.0,
	"dodge": 74.0,
	"take_cover": 65.0,
	"trench": 58.0,
	"ballistic_shield": 54.0,
	"emergency_shield": 62.0,
	"mark_target": 77.0,
	"spy": 39.0,
	"smoke_screen": 57.0,
	"sabotage": 73.0,
	"disrupt": 54.0,
	"recon": 31.0,
	"deception": 66.0,
	"steal_card": 53.0,
	"redirect_target": 55.0,
	"weapon_repair": 47.0,
	"weapon_oil": 39.0,
	"reload": 54.0,
	"random_reload": 64.0,
	"first_aid": 58.0,
	"supplies": 62.0,
	"morale": 25.0,
	"armored_support": 57.0,
}

var player_index: int = 1
var match_manager: MatchManager
var turn_manager: TurnManager
var combat_resolver: CombatResolver
var reaction_manager: ReactionManager
var event_manager: RandomEventManager

func _init(index: int = 1) -> void:
	player_index = clampi(index, 0, MatchManager.PLAYER_COUNT - 1)

## Primary wiring used by BattleScreen.
func setup(index: int, manager: MatchManager, turns: TurnManager, resolver: CombatResolver, reactions: ReactionManager = null, events: RandomEventManager = null) -> void:
	player_index = clampi(index, 0, MatchManager.PLAYER_COUNT - 1)
	match_manager = manager
	turn_manager = turns
	combat_resolver = resolver
	reaction_manager = reactions
	event_manager = events
	if event_manager == null and resolver != null:
		event_manager = resolver.event_manager

## Convenience alias: attach(manager, turns, resolver, reactions, events, [index]).
func attach(manager: MatchManager, turns: TurnManager, resolver: CombatResolver, reactions: ReactionManager = null, events: RandomEventManager = null, index: int = -1) -> void:
	setup(player_index if index < 0 else index, manager, turns, resolver, reactions, events)

func is_ai_player(index: int) -> bool:
	return index == player_index

func _is_attached() -> bool:
	return match_manager != null and turn_manager != null and combat_resolver != null and player_index >= 0 and player_index < match_manager.players.size() and match_manager.players.size() == MatchManager.PLAYER_COUNT

func _is_ai_main_phase() -> bool:
	if not _is_attached():
		return false
	return match_manager.round_active and turn_manager.phase == TurnManager.TurnPhase.MAIN and turn_manager.active_player_index == player_index

## The complete information the AI is allowed to base a decision on.
## "own" is this player's owner view (private information belongs to the AI),
## "opponent" is only PlayerState.get_public_view(). No opponent hidden fields
## (hand, ammo, deck_pile, discard_pile) are present.
func get_decision_view() -> Dictionary:
	if not _is_attached():
		return {}
	var own_state: PlayerState = match_manager.players[player_index]
	var opponent_state: PlayerState = match_manager.players[1 - player_index]
	var own: Dictionary = own_state.get_owner_view()
	# Fields that are private to this player but part of its normal owner view.
	own["weapon_jam_chance"] = WeaponManager.jam_chance(own_state)
	own["next_attack_penalty"] = own_state.next_attack_penalty
	own["healing_enabled"] = own_state.healing_enabled
	var opponent: Dictionary = opponent_state.get_public_view()
	var event_view: Dictionary = {}
	if event_manager != null:
		event_view = event_manager.get_active_view()
	var costs: Dictionary = {}
	for raw_id in own.get("hand", []):
		var card := CardDB.get_by_id(str(raw_id))
		if card == null:
			continue
		if event_manager != null:
			costs[card.id] = event_manager.get_card_cost(player_index, card)
		else:
			costs[card.id] = card.cost
	return {
		"own": own,
		"opponent": opponent,
		"event": event_view,
		"costs": costs,
		"turn_index": turn_manager.turn_index,
		"round_number": match_manager.round_number,
		"active_player": turn_manager.active_player_index,
		"phase": int(turn_manager.phase),
		"sudden_death": match_manager.sudden_death,
	}

# ---------------- Draft ----------------

## Returns the best legal card id from the current offer for the active drafter.
## Only the offer and that drafter's own deck are inspected.
func choose_draft_pick(draft: DraftManager, acting_player: int = -1) -> String:
	if draft == null or draft.finished:
		return ""
	if acting_player >= 0 and acting_player != draft.active_player:
		return ""
	var deck: Array = draft.decks[draft.active_player]
	var best_id := ""
	var best_score := -1.0e9
	for card in draft.get_offer():
		if card == null or not draft.can_pick(card.id):
			continue
		var score := _score_draft_card(card, deck)
		if score > best_score:
			best_score = score
			best_id = card.id
	return best_id

## Picks for the active AI drafter. Returns false when there is no legal pick.
func auto_pick_draft(draft: DraftManager, acting_player: int = -1) -> bool:
	var card_id := choose_draft_pick(draft, acting_player)
	if card_id == "":
		return false
	return draft.pick(card_id)

func _score_draft_card(card: CardData, deck: Array) -> float:
	var score := float(DRAFT_CARD_PREF.get(card.id, TYPE_DRAFT_PREF.get(card.type, 40.0)))
	var counts := {}
	var has := {}
	for raw_id in deck:
		var owned := CardDB.get_by_id(str(raw_id))
		if owned == null:
			continue
		counts[owned.type] = int(counts.get(owned.type, 0)) + 1
		has[owned.id] = int(has.get(owned.id, 0)) + 1
	var attacks := int(counts.get(CardData.Type.ATTACK, 0))
	var defenses := int(counts.get(CardData.Type.DEFENSE, 0))
	var supports := int(counts.get(CardData.Type.SUPPORT, 0))
	var reactions := int(has.get("dodge", 0)) + int(has.get("take_cover", 0)) + int(has.get("counterattack", 0)) + int(has.get("disrupt", 0)) + int(has.get("redirect_target", 0))
	if card.type == CardData.Type.ATTACK:
		if attacks < 9:
			score += 10.0
		elif attacks >= 15:
			score -= 16.0
	elif card.type == CardData.Type.DEFENSE and defenses < 4:
		score += 6.0
	elif card.type == CardData.Type.SUPPORT and supports < 3:
		score += 5.0
	if card.is_reaction():
		if reactions < 2:
			score += 5.0
		elif reactions >= 5:
			score -= 8.0
	# Synergy packages the simple AI also likes to play.
	if card.id == "aimed_shot" or card.id == "execution":
		if int(has.get("mark_target", 0)) > 0 or int(has.get("sabotage", 0)) > 0:
			score += 9.0
	if card.id == "mark_target" and (int(has.get("aimed_shot", 0)) > 0 or int(has.get("execution", 0)) > 0):
		score += 7.0
	if card.id == "smoke_screen" and int(has.get("surprise_attack", 0)) > 0:
		score += 8.0
	if card.id == "sabotage" and int(has.get("standard_shot", 0)) + int(has.get("burst_fire", 0)) + int(has.get("uncertain_shot", 0)) > 0:
		score += 6.0
	if card.id == "weapon_repair" or card.id == "weapon_oil":
		var ammo_cards := 0
		for card_id in has:
			var owned := CardDB.get_by_id(str(card_id))
			if owned != null and owned.uses_ammo:
				ammo_cards += int(has[card_id])
		if ammo_cards >= 7:
			score += 5.0
	if card.type == CardData.Type.ATTACK and card.cost >= 3 and attacks >= 11:
		score -= 3.0
	return score

# ---------------- Turn decisions ----------------

## Picks one action for the AI during its Main phase without changing state.
## Returns {"type": "play", "card_id", "score", "cost"},
## {"type": "end_turn"} when nothing useful is affordable, or
## {"type": "wait"} when it is not the AI's Main phase.
func choose_action() -> Dictionary:
	if not _is_ai_main_phase():
		return {"type": "wait", "card_id": "", "score": 0.0, "cost": 0}
	var ctx := get_decision_view()
	var own: Dictionary = ctx["own"]
	var best_card: CardData = null
	var best_score := 0.0
	var best_cost := 0
	for raw_id in own.get("hand", []):
		var card := CardDB.get_by_id(str(raw_id))
		if card == null:
			continue
		var check := combat_resolver.can_play(player_index, card)
		if not bool(check.get("ok", false)):
			continue
		var cost := int(check.get("cost", card.cost))
		var score := _score_play(card, ctx, cost)
		if score > best_score:
			best_score = score
			best_card = card
			best_cost = cost
	if best_card == null:
		return {"type": "end_turn", "card_id": "", "score": 0.0, "cost": 0}
	return {"type": "play", "card_id": best_card.id, "score": best_score, "cost": best_cost}

## Executes one decision: plays a card through CombatResolver, or ends the turn.
## Returns {"type", "ok", "card_id", "result"?, "pending", "reason"}.
## If a card unexpectedly fails validation the turn is ended safely so the UI
## can never spin forever on the same rejected card.
func take_action() -> Dictionary:
	var plan := choose_action()
	var kind := str(plan.get("type", "wait"))
	if kind == "wait":
		return {"type": "wait", "ok": false, "card_id": "", "pending": false, "reason": "not_ai_turn"}
	if kind == "end_turn":
		var ended := turn_manager.end_turn()
		return {"type": "end_turn", "ok": ended, "card_id": "", "pending": false, "reason": "" if ended else "turn_end_rejected"}
	var card := CardDB.get_by_id(str(plan.get("card_id", "")))
	if card == null:
		return {"type": "play", "ok": false, "card_id": "", "pending": false, "reason": "invalid"}
	var result := combat_resolver.play_card(player_index, card)
	var ok := bool(result.get("ok", false))
	var action := {
		"type": "play", "ok": ok, "card_id": card.id, "result": result,
		"pending": bool(result.get("pending", false)), "reason": str(result.get("reason", "")),
	}
	if not ok and _is_ai_main_phase():
		turn_manager.end_turn()
		action["pending"] = false
		action["turn_abandoned"] = true
	return action

## Plays a complete AI turn synchronously. Stops when the turn is over, the
## round ends, or a Reaction Window is waiting for the human to answer.
func take_turn(max_steps: int = 64) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	for i in max_steps:
		if not _is_ai_main_phase():
			break
		var action := take_action()
		actions.append(action)
		if str(action.get("type", "")) == "end_turn" or bool(action.get("pending", false)) or not bool(action.get("ok", false)):
			break
	if _is_ai_main_phase():
		# Safety valve: a long chain of extra-energy cards must never stall the UI.
		actions.append(take_action())
	return actions

func play_turn(max_steps: int = 64) -> Array[Dictionary]:
	return take_turn(max_steps)

func _has_in_hand(ctx: Dictionary, card_id: String) -> bool:
	var own: Dictionary = ctx.get("own", {})
	for raw_id in own.get("hand", []):
		if str(raw_id) == card_id:
			return true
	return false

func _cost_in_hand(ctx: Dictionary, card_id: String) -> int:
	var costs: Dictionary = ctx.get("costs", {})
	return int(costs.get(card_id, 999))

func _has_status(view: Dictionary, status_id: String) -> bool:
	var statuses: Dictionary = view.get("statuses", {})
	return int(statuses.get(status_id, 0)) > 0

func _status_turns(view: Dictionary, status_id: String) -> int:
	var statuses: Dictionary = view.get("statuses", {})
	return int(statuses.get(status_id, 0))

func _equipment_amount(view: Dictionary, key: String) -> float:
	var total := 0.0
	for raw_id in view.get("equipment", []):
		var def := StatusEffectManager.equipment_definition(str(raw_id))
		total += float(def.get(key, 0.0))
	return total

func _has_combo_tag(tag: String) -> bool:
	if combat_resolver == null:
		return false
	return combat_resolver.has_combo_tag(player_index, tag)

## Expected damage of a numerical attack from public opponent state and own
## owner view. It is only a heuristic for ranking cards (no RNG is rolled).
func _estimate_outgoing(card: CardData, ctx: Dictionary) -> float:
	var own: Dictionary = ctx.get("own", {})
	var enemy: Dictionary = ctx.get("opponent", {})
	var damage := (float(card.damage_min) + float(card.damage_max)) * 0.5
	if card.randomness.has("hit_chance"):
		damage *= float(card.randomness.get("hit_chance", 1.0))
	if damage <= 0.0:
		return 0.0
	var marked := _has_status(enemy, "marked")
	var exposed := _has_status(enemy, "exposed")
	var wounded := _has_status(enemy, "wounded")
	if "shot" in card.combo_tags:
		if marked:
			damage += float(CombatSettings.COMBO_MARK_SHOT_BONUS)
		if exposed:
			damage += float(CombatSettings.COMBO_SABOTAGE_SHOT_BONUS)
	if "surprise_attack" in card.combo_tags and _has_combo_tag("smoke"):
		damage += float(CombatSettings.COMBO_SMOKE_SURPRISE_BONUS)
	if exposed:
		damage += float(CombatSettings.EXPOSED_BONUS)
	if wounded and card.attack_level == CardData.AttackLevel.NORMAL:
		damage += float(CombatSettings.WOUNDED_NORMAL_BONUS)
	if marked and card.attack_level == CardData.AttackLevel.ENHANCED:
		damage += float(CombatSettings.MARKED_ENHANCED_BONUS)
	damage += _equipment_amount(own, "damage_bonus")
	damage -= float(maxi(0, int(own.get("next_attack_penalty", 0))))
	var direct := DamageCalculator.is_direct_attack(card)
	var ignore_covered := exposed and ("shot" in card.combo_tags)
	if direct and _has_status(enemy, "covered") and not ignore_covered:
		damage -= float(CombatSettings.COVERED_DIRECT_REDUCTION)
	damage -= _equipment_amount(enemy, "damage_reduction")
	return maxf(0.0, damage)

func _score_play(card: CardData, ctx: Dictionary, cost: int) -> float:
	var own: Dictionary = ctx.get("own", {})
	var enemy: Dictionary = ctx.get("opponent", {})
	var energy := int(own.get("energy", 0))
	var remaining := energy - cost
	var hp := int(own.get("hp", 0))
	var max_hp := int(own.get("max_hp", PlayerState.MAX_HP))
	var enemy_hp := int(enemy.get("hp", 0))
	var enemy_shield := int(enemy.get("shield", 0))
	var hand_count := int(own.get("hand_count", 0))
	var ammo := int(own.get("ammo", 0))
	var capacity := int(own.get("magazine_capacity", PlayerState.MAGAZINE_CAPACITY))
	var enemy_marked := _has_status(enemy, "marked")
	var enemy_exposed := _has_status(enemy, "exposed")
	var enemy_stunned := _has_status(enemy, "stunned")
	var own_covered := _has_status(own, "covered")

	# ---- Attacks: execution first, then enhanced attacks, then normal ones. ----
	if card.type == CardData.Type.ATTACK and card.attack_level != CardData.AttackLevel.NONE:
		if card.attack_level == CardData.AttackLevel.EXECUTION:
			if enemy_marked or enemy_exposed:
				return 2000.0 + float(enemy_hp) * 5.0
			return -1.0
		var expected := _estimate_outgoing(card, ctx)
		var effective_hp := float(enemy_hp + enemy_shield)
		var score := 0.0
		if expected <= 0.0:
			score = 8.0
		elif expected >= effective_hp:
			score = 820.0 + expected * 5.0
		elif card.attack_level == CardData.AttackLevel.ENHANCED:
			score = 270.0 + expected * 6.0 - float(cost) * 2.0
		else:
			score = 105.0 + expected * 10.0 - float(cost) * 4.0
		# Damaging attacks that also apply a harmful status (e.g. Bayonet Strike).
		for effect in card.effects:
			if str(effect.get("op", "")) != "status":
				continue
			var status_id := str(effect.get("status", ""))
			if status_id != "" and not _has_status(enemy, status_id):
				score += _status_apply_value(status_id)
		return maxf(score, 1.0)

	match card.id:
		"mark_target":
			if enemy_marked:
				return -1.0
			var score := 52.0
			var has_aimed := _has_in_hand(ctx, "aimed_shot")
			var has_execution := _has_in_hand(ctx, "execution")
			if ammo > 0 and has_aimed and remaining >= _cost_in_hand(ctx, "aimed_shot"):
				score = 290.0
			elif ammo > 0 and has_execution:
				# Marks now, then executes next turn when the marked target is still vulnerable.
				score = 230.0
			elif has_aimed or has_execution:
				score = 120.0
			elif _has_affordable_shot(ctx, remaining):
				score = 88.0
			return score
		"sabotage":
			var has_poison := _has_status(enemy, "poisoned")
			if enemy_exposed and has_poison:
				return -1.0
			var score := 95.0
			if not enemy_exposed:
				score += 28.0
			if not has_poison:
				score += 16.0
			if not enemy_exposed and ammo > 0 and _has_in_hand(ctx, "execution") and remaining >= _cost_in_hand(ctx, "execution"):
				score = 360.0
			elif not enemy_exposed and _has_affordable_shot(ctx, remaining):
				score = 240.0
			elif ammo > 0 and _has_in_hand(ctx, "execution"):
				score += 70.0
			return score
		"deception":
			if enemy_stunned:
				return -1.0
			var score := 150.0
			if _has_affordable_attack(ctx, remaining):
				score += 70.0
			if int(enemy.get("hand_count", 0)) > 0:
				score += 35.0
			return score
		"smoke_screen":
			var has_surprise := _has_in_hand(ctx, "surprise_attack")
			if has_surprise and remaining >= _cost_in_hand(ctx, "surprise_attack") and not _has_combo_tag("smoke"):
				return 250.0
			if own_covered:
				return -1.0
			var score := 52.0
			if hp <= 10:
				score += 45.0
			return score - float(cost) * 3.0
		"trench":
			if own_covered and _status_turns(own, "covered") >= 2:
				return -1.0
			var score := 62.0
			if hp <= 11:
				score += 55.0
			return score - float(cost) * 4.0
		"ballistic_shield":
			if own_covered and _status_turns(own, "covered") >= 3:
				return -1.0
			var score := 54.0
			if hp <= 12:
				score += 52.0
			if hp <= 8:
				score += 35.0
			return score - float(cost) * 4.0
		"emergency_shield":
			if int(own.get("shield", 0)) >= 9:
				return -1.0
			var score := 32.0
			if hp <= 14:
				score += 24.0
			if hp <= 10:
				score += 68.0
			if hp <= 6:
				score += 55.0
			return score - float(cost) * 4.0
		"armored_support":
			var score := 72.0
			if hp <= 12:
				score += 55.0
			if not own_covered:
				score += 24.0
			return score - float(cost) * 4.0
		"first_aid":
			if bool(ctx.get("sudden_death", false)) or not bool(own.get("healing_enabled", true)):
				return -1.0
			var missing := maxi(0, max_hp - hp)
			if missing <= 0:
				return -1.0
			var healed := mini(3, missing)
			var score := float(healed) * 16.0
			if hp <= 7:
				score += 90.0
			elif hp <= 12:
				score += 32.0
			return score - float(cost) * 3.0
		"supplies":
			if hand_count >= PlayerState.HAND_LIMIT:
				return -1.0
			var available_cards := int(own.get("deck_count", 0)) + int(own.get("discard_count", 0))
			if available_cards <= 0:
				return -1.0
			var expected_draws := mini(2, mini(PlayerState.HAND_LIMIT - hand_count, available_cards))
			return 28.0 + float(expected_draws) * 18.0 - float(cost) * 3.0
		"spy":
			if int(enemy.get("hand_count", 0)) <= 0:
				return -1.0
			return 15.0
		"recon":
			return 8.0
		"steal_card":
			if int(enemy.get("hand_count", 0)) <= 0 or hand_count >= PlayerState.HAND_LIMIT:
				return -1.0
			return 150.0 - float(cost) * 3.0
		"reload", "random_reload":
			if ammo >= capacity:
				return -1.0
			var free_space := capacity - ammo
			var expected_added := minf(float(free_space), 2.0)
			if card.id == "random_reload":
				expected_added = minf(float(free_space), 2.0 + float(card.randomness.get("bonus_chance", 0.0)))
			var score := 30.0 + expected_added * 32.0
			if _has_ammo_attack_in_hand(ctx):
				score += 50.0
				if ammo == 0:
					score += 30.0
			else:
				score *= 0.45
			return score - float(cost) * 3.0
		"weapon_repair":
			var state := int(own.get("weapon_state", PlayerState.WeaponState.HEALTHY))
			if state == PlayerState.WeaponState.HEALTHY:
				return -1.0
			return (170.0 if state == PlayerState.WeaponState.DAMAGED else 225.0) - float(cost) * 3.0
		"weapon_oil":
			var jam := float(own.get("weapon_jam_chance", 0.0))
			if jam <= 0.0:
				return -1.0
			var score := 18.0 + jam * 360.0
			if not _has_ammo_attack_in_hand(ctx):
				score *= 0.55
			return score - float(cost) * 3.0
		"morale":
			# Costs 1 and refunds 1: it is a free cantrip that frees a hand slot.
			return 2.0
		_:
			# Unknown future non-attack cards: still affordable utility, but low priority.
			if card.type == CardData.Type.ATTACK:
				return 10.0
			return maxf(1.0, 12.0 - float(cost) * 2.0)

func _status_apply_value(status_id: String) -> float:
	match status_id:
		"wounded":
			return 24.0
		"stunned":
			return 40.0
		"marked":
			return 35.0
		"exposed":
			return 32.0
		"poisoned":
			return 22.0
		"covered":
			return 20.0
	return 15.0

func _has_ammo_attack_in_hand(ctx: Dictionary) -> bool:
	var own: Dictionary = ctx.get("own", {})
	for raw_id in own.get("hand", []):
		var card := CardDB.get_by_id(str(raw_id))
		if card != null and card.uses_ammo and card.type == CardData.Type.ATTACK and not card.is_reaction():
			return true
	return false

func _has_affordable_shot(ctx: Dictionary, remaining_energy: int) -> bool:
	var own: Dictionary = ctx.get("own", {})
	var enemy: Dictionary = ctx.get("opponent", {})
	var ammo := int(own.get("ammo", 0))
	if ammo <= 0:
		return false
	for raw_id in own.get("hand", []):
		var card := CardDB.get_by_id(str(raw_id))
		if card == null or card.type != CardData.Type.ATTACK or card.is_reaction():
			continue
		if not ("shot" in card.combo_tags):
			continue
		if _cost_in_hand(ctx, card.id) > remaining_energy:
			continue
		if card.trigger == CardData.Trigger.TARGET_MARKED and not _has_status(enemy, "marked"):
			continue
		if card.attack_level == CardData.AttackLevel.EXECUTION:
			continue
		return true
	return false

func _has_affordable_attack(ctx: Dictionary, remaining_energy: int) -> bool:
	var own: Dictionary = ctx.get("own", {})
	var enemy: Dictionary = ctx.get("opponent", {})
	var ammo := int(own.get("ammo", 0))
	for raw_id in own.get("hand", []):
		var card := CardDB.get_by_id(str(raw_id))
		if card == null or card.type != CardData.Type.ATTACK or card.attack_level == CardData.AttackLevel.NONE or card.is_reaction():
			continue
		if card.uses_ammo and ammo <= 0:
			continue
		if _cost_in_hand(ctx, card.id) > remaining_energy:
			continue
		if card.trigger == CardData.Trigger.TARGET_MARKED and not _has_status(enemy, "marked"):
			continue
		if card.trigger == CardData.Trigger.TARGET_VULNERABLE and not (_has_status(enemy, "marked") or _has_status(enemy, "exposed")):
			continue
		return true
	return false

# ---------------- Reaction decisions ----------------

## Chooses a valid reaction in the currently open window. Returns
## {"type": "react", "card_id", "options", "score"} or
## {"type": "pass", "card_id": "", "reason"}.
## Only the public window info and valid own reaction cards are considered.
func decide_reaction() -> Dictionary:
	if reaction_manager == null or match_manager == null or not reaction_manager.is_window_open():
		return {"type": "pass", "card_id": "", "options": {}, "reason": "no_window"}
	var info := reaction_manager.get_window_info()
	if int(info.get("responder", -1)) != player_index:
		return {"type": "pass", "card_id": "", "options": {}, "reason": "not_responder"}
	var options := reaction_manager.available_reactions(player_index)
	if options.is_empty():
		return {"type": "pass", "card_id": "", "options": {}, "reason": "no_valid_reaction"}
	var attacker_index := int(info.get("active_player", -1))
	var incoming := CardDB.get_by_id(str(info.get("card_id", "")))
	if incoming == null or attacker_index < 0 or attacker_index >= match_manager.players.size():
		return {"type": "pass", "card_id": "", "options": {}, "reason": "invalid_incoming"}
	var attacker_view: Dictionary = match_manager.players[attacker_index].get_public_view()
	var own_state: PlayerState = match_manager.players[player_index]
	var own_view: Dictionary = own_state.get_owner_view()
	# Only public defensive fields are needed from the owner view.
	var expected := _estimate_incoming(incoming, attacker_index, attacker_view, own_view)
	var best_card: CardData = null
	var best_score := 0.0
	for card in options:
		var score := _score_reaction_card(card, incoming, expected, attacker_view, own_view)
		if score > best_score:
			best_score = score
			best_card = card
	if best_card == null:
		return {"type": "pass", "card_id": "", "options": {}, "reason": "not_worth_it"}
	var reaction_options := {}
	if best_card.has_effect("cancel_ability"):
		reaction_options["cancelled_op"] = _best_cancel_op(incoming)
	return {"type": "react", "card_id": best_card.id, "options": reaction_options, "score": best_score}

func choose_reaction(_unused: Variant = null) -> String:
	var decision := decide_reaction()
	if str(decision.get("type", "pass")) == "react":
		return str(decision.get("card_id", ""))
	return ""

## Uses the chosen reaction (free of energy) or passes. Returns the
## ReactionManager result dictionary.
func take_reaction() -> Dictionary:
	if reaction_manager == null or not reaction_manager.is_window_open():
		return {"ok": false, "reason": "no_window", "card_id": ""}
	var info := reaction_manager.get_window_info()
	if int(info.get("responder", -1)) != player_index:
		return {"ok": false, "reason": "not_responder", "card_id": ""}
	var decision := decide_reaction()
	if str(decision.get("type", "pass")) == "react":
		return reaction_manager.react(str(decision.card_id), decision.get("options", {}))
	return reaction_manager.pass_reaction()

func respond_to_reaction() -> Dictionary:
	return take_reaction()

## Estimated numeric damage the incoming attack would deal, from public data.
## RNG is never rolled here: the average damage (times hit chance) is used.
func _estimate_incoming(incoming: CardData, attacker_index: int, attacker_view: Dictionary, own_view: Dictionary) -> float:
	if incoming.attack_level == CardData.AttackLevel.EXECUTION:
		return float(maxi(1, int(own_view.get("hp", 0)) + int(own_view.get("shield", 0))))
	var damage := (float(incoming.damage_min) + float(incoming.damage_max)) * 0.5
	if incoming.randomness.has("hit_chance"):
		damage *= float(incoming.randomness.get("hit_chance", 1.0))
	if damage <= 0.0:
		return 0.0
	var marked := _has_status(own_view, "marked")
	var exposed := _has_status(own_view, "exposed")
	var wounded := _has_status(own_view, "wounded")
	if "shot" in incoming.combo_tags:
		if marked:
			damage += float(CombatSettings.COMBO_MARK_SHOT_BONUS)
		if exposed:
			damage += float(CombatSettings.COMBO_SABOTAGE_SHOT_BONUS)
	if "surprise_attack" in incoming.combo_tags and combat_resolver != null and combat_resolver.has_combo_tag(attacker_index, "smoke"):
		damage += float(CombatSettings.COMBO_SMOKE_SURPRISE_BONUS)
	if exposed:
		damage += float(CombatSettings.EXPOSED_BONUS)
	if wounded and incoming.attack_level == CardData.AttackLevel.NORMAL:
		damage += float(CombatSettings.WOUNDED_NORMAL_BONUS)
	if marked and incoming.attack_level == CardData.AttackLevel.ENHANCED:
		damage += float(CombatSettings.MARKED_ENHANCED_BONUS)
	damage += _equipment_amount(attacker_view, "damage_bonus")
	var direct := DamageCalculator.is_direct_attack(incoming)
	var ignore_covered := exposed and ("shot" in incoming.combo_tags)
	if direct and _has_status(own_view, "covered") and not ignore_covered:
		damage -= float(CombatSettings.COVERED_DIRECT_REDUCTION)
	damage -= _equipment_amount(own_view, "damage_reduction")
	return clampi(int(roundf(damage)), 0, 99)

func _score_reaction_card(card: CardData, incoming: CardData, expected: float, attacker_view: Dictionary, own_view: Dictionary) -> float:
	var own_hp := int(own_view.get("hp", 0))
	var own_shield := int(own_view.get("shield", 0))
	var attacker_hp := int(attacker_view.get("hp", 0))
	var attacker_shield := int(attacker_view.get("shield", 0))
	var special := incoming.attack_level == CardData.AttackLevel.ENHANCED or incoming.attack_level == CardData.AttackLevel.EXECUTION
	if card.has_effect("cancel_direct_attack"):
		if incoming.attack_level == CardData.AttackLevel.EXECUTION:
			return 650.0
		if DamageCalculator.is_direct_attack(incoming):
			return 180.0 + expected * 8.0
		return -1.0
	if card.has_effect("weaken_special_attack"):
		if incoming.attack_level == CardData.AttackLevel.EXECUTION:
			return 600.0
		if not special:
			return -1.0
		var prevented := minf(4.0, expected)
		return (70.0 + prevented * 12.0) if prevented > 0.0 else -1.0
	if card.has_effect("reduce_damage"):
		if incoming.attack_level == CardData.AttackLevel.EXECUTION:
			# Damage reduction does not stop conditional removal.
			return -1.0
		var prevented := minf(5.0, expected)
		if prevented <= 0.0:
			return -1.0
		return 20.0 + prevented * 13.0
	if card.type == CardData.Type.ATTACK and card.trigger == CardData.Trigger.ON_BEING_ATTACKED:
		if incoming.type != CardData.Type.ATTACK or incoming.attack_level == CardData.AttackLevel.EXECUTION:
			return -1.0
		# Counterattack is not applied if this hit already defeats the responder.
		if expected >= float(own_hp + own_shield):
			return -1.0
		var counter_damage := float(card.damage_min + card.damage_max) * 0.5
		if attacker_hp + attacker_shield <= int(ceil(counter_damage)):
			return 460.0 + counter_damage * 10.0
		return 20.0 + counter_damage * 9.0
	if card.has_effect("cancel_ability"):
		var cancel_op := _best_cancel_op(incoming)
		if cancel_op == "":
			return -1.0
		return _cancel_op_value(cancel_op, incoming, attacker_view, own_view)
	return -1.0

## Denial value of cancelling one effect operation (for Disrupt).
func _cancel_op_value(op: String, incoming: CardData, attacker_view: Dictionary, own_view: Dictionary) -> float:
	match op:
		"weaken_next_attack":
			return 86.0
		"status":
			var total := 0.0
			for effect in incoming.effects:
				if str(effect.get("op", "")) != "status":
					continue
				match str(effect.get("status", "")):
					"exposed":
						total += 115.0
					"marked":
						total += 100.0
					"poisoned":
						total += 58.0
					"wounded":
						total += 48.0
					"covered":
						total += 55.0
					"stunned":
						# The AI is about to spend its only reaction, so the stun is less important.
						total += 28.0
					_:
						total += 30.0
			return total
		"steal_card":
			return 125.0
		"heal":
			var missing := int(attacker_view.get("max_hp", 20)) - int(attacker_view.get("hp", 0))
			return 55.0 if missing > 0 else 8.0
		"shield":
			return 42.0
		"set_weapon_state":
			return 38.0
		"draw":
			return 36.0
		"gain_energy":
			return 22.0
		"weaken_special_attack":
			return 30.0
		"reveal_hand":
			return 24.0
		"jam_modifier":
			return 20.0
		"reload":
			return 18.0
		"reveal_traps", "estimate_ammo":
			return 5.0
	return 12.0

## Picks the most valuable effect operation that Disrupt can cancel.
func _best_cancel_op(incoming: CardData) -> String:
	if incoming == null:
		return ""
	var best_op := ""
	var best_value := -1.0
	# Reuse ReactionManager's public rule for which operations are cancellable.
	for op in ReactionManager._cancellable_ops(incoming):
		var value := _cancel_op_value(str(op), incoming, {}, {})
		if value > best_value:
			best_value = value
			best_op = str(op)
	return best_op
