class_name DamageCalculator
extends RefCounted
## Final damage calculation (GDD sections 6 and 9).
## Chain: base damage + modifiers (combo, statuses, equipment, attacker penalty)
##        -> reductions (Covered, reaction card, equipment) -> final damage.
## The Calculator is pure: it changes no player state.

const EXECUTION := CardData.AttackLevel.EXECUTION
const ENHANCED := CardData.AttackLevel.ENHANCED
const NORMAL := CardData.AttackLevel.NORMAL

## A direct attack is a ranged shot (an attack card that uses ammo).
## Melee attacks do not count as direct attacks.
static func is_direct_attack(card: CardData) -> bool:
	return card != null and card.type == CardData.Type.ATTACK and card.uses_ammo and not card.is_reaction()

static func roll_damage(card: CardData, rng: RandomNumberGenerator) -> int:
	if card == null or rng == null or card.damage_max <= 0:
		return 0
	if card.damage_max <= card.damage_min:
		return maxi(0, card.damage_min)
	return rng.randi_range(card.damage_min, card.damage_max)

## Computes an attack without applying it.
## options:
##   "combo_memory": Dictionary of combo tags active for the attacker this turn.
##   "reaction_card": CardData of the defensive reaction card (optional).
## Returns a breakdown dictionary. Key fields: base, combo_bonus, status_bonus,
## equipment_bonus, attacker_penalty, raw, total_reduction, final, cancelled,
## cancel_reason, executed, combos, applies_damage.
static func compute_attack(
	attacker: PlayerState,
	target: PlayerState,
	card: CardData,
	rng: RandomNumberGenerator,
	options: Dictionary = {}
) -> Dictionary:
	var result := {
		"card_id": card.id if card != null else "",
		"attack_level": card.attack_level if card != null else CardData.AttackLevel.NONE,
		"direct": is_direct_attack(card),
		"base": 0, "combo_bonus": 0, "status_bonus": 0, "equipment_bonus": 0,
		"attacker_penalty": 0, "raw": 0,
		"covered_reduction": 0, "reaction_reduction": 0, "equipment_reduction": 0,
		"total_reduction": 0, "final": 0,
		"cancelled": false, "cancel_reason": "", "executed": false,
		"applies_damage": false, "combos": [] as Array[String],
		"ignore_covered": false, "reaction_card_id": "",
	}
	if attacker == null or target == null or card == null or card.attack_level == CardData.AttackLevel.NONE:
		return result

	var direct: bool = is_direct_attack(card)
	var reaction: CardData = options.get("reaction_card")
	if reaction != null:
		result["reaction_card_id"] = reaction.id

	# 1. Reaction that cancels the attack before any damage.
	if reaction != null:
		if reaction.has_effect("cancel_direct_attack") and direct:
			result["cancelled"] = true
			result["cancel_reason"] = "dodge"
			return result
		if reaction.has_effect("weaken_special_attack") and card.attack_level == EXECUTION:
			result["cancelled"] = true
			result["cancel_reason"] = "redirected"
			return result

	# 2. Execution: conditional removal, not numeric damage.
	if card.attack_level == EXECUTION:
		if not target.is_vulnerable():
			result["cancel_reason"] = "target_not_vulnerable"
			return result
		result["executed"] = true
		return result

	# 3. Base damage roll.
	result["base"] = roll_damage(card, rng)

	# 4. Combo bonuses from combo_tags and the target's statuses.
	var combo_memory: Dictionary = options.get("combo_memory", {})
	var combos: Array[String] = []
	var combo_bonus := 0
	var ignore_covered := false
	if "shot" in card.combo_tags and target.has_status("marked"):
		combos.append("mark_shot")
		combo_bonus += CombatSettings.COMBO_MARK_SHOT_BONUS
	if "surprise_attack" in card.combo_tags and combo_memory.has("smoke"):
		combos.append("smoke_surprise")
		combo_bonus += CombatSettings.COMBO_SMOKE_SURPRISE_BONUS
	if "shot" in card.combo_tags and target.has_status("exposed"):
		combos.append("sabotage_shot")
		combo_bonus += CombatSettings.COMBO_SABOTAGE_SHOT_BONUS
		ignore_covered = true
	result["combos"] = combos
	result["combo_bonus"] = combo_bonus
	result["ignore_covered"] = ignore_covered

	# 5. Status modifiers come from the status definitions.
	var status_bonus: int = StatusEffectManager.attack_status_bonus(target, card.attack_level)
	result["status_bonus"] = status_bonus

	# 6. Equipment modifiers (visible equipment lists).
	var equipment_bonus: int = StatusEffectManager.equipment_damage_bonus(attacker)
	var equipment_reduction: int = StatusEffectManager.equipment_damage_reduction(target)
	result["equipment_bonus"] = equipment_bonus
	result["equipment_reduction"] = equipment_reduction

	# 7. Attacker penalty (e.g. deception weakens the next attack).
	var penalty: int = maxi(0, attacker.next_attack_penalty)
	result["attacker_penalty"] = penalty
	var raw: int = maxi(0, int(result["base"]) + combo_bonus + status_bonus + equipment_bonus - penalty)
	result["raw"] = raw

	# 8. Reductions: Covered (direct attacks only), reaction, equipment.
	var covered_reduction: int = StatusEffectManager.covered_reduction(direct, target, ignore_covered)
	var reaction_reduction := 0
	if reaction != null:
		if card.attack_level == ENHANCED and reaction.has_effect("weaken_special_attack"):
			reaction_reduction += _effect_amount(reaction, "weaken_special_attack")
		if reaction.has_effect("reduce_damage"):
			reaction_reduction += _effect_amount(reaction, "reduce_damage")
	result["covered_reduction"] = covered_reduction
	result["reaction_reduction"] = reaction_reduction
	var total_reduction := covered_reduction + reaction_reduction + equipment_reduction
	result["total_reduction"] = total_reduction

	# 9. Final damage.
	result["final"] = maxi(0, raw - total_reduction)
	result["applies_damage"] = true
	return result

static func _effect_amount(card: CardData, op: String) -> int:
	for effect in card.effects:
		if str(effect.get("op", "")) == op:
			return int(effect.get("amount", 0))
	return 0
