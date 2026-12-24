extends Resource
class_name CardData
## Data definition of one card (GDD section 14).
## Cards hold data only; CombatResolver resolves every effect in later phases.

enum Type { ATTACK, DEFENSE, TACTICAL, TRICK, EQUIPMENT, SUPPORT }
enum Target { NONE, SELF, ENEMY }
enum AttackLevel { NONE, NORMAL, ENHANCED, EXECUTION }
enum Trigger {
	NONE,
	TARGET_MARKED,
	TARGET_VULNERABLE,
	ON_DIRECT_ATTACK,
	ON_ATTACK,
	ON_ABILITY,
	ON_BEING_ATTACKED,
	ON_SPECIAL_ATTACK,
}

const TYPE_LABELS := {
	Type.ATTACK: "حمله",
	Type.DEFENSE: "دفاع",
	Type.TACTICAL: "تاکتیکی",
	Type.TRICK: "فریب",
	Type.EQUIPMENT: "تجهیزات",
	Type.SUPPORT: "پشتیبانی",
}

const TRIGGER_LABELS := {
	Trigger.NONE: "",
	Trigger.TARGET_MARKED: "هدف باید نشانه‌گذاری‌شده باشد",
	Trigger.TARGET_VULNERABLE: "هدف باید آسیب‌پذیر باشد",
	Trigger.ON_DIRECT_ATTACK: "واکنش به حمله مستقیم",
	Trigger.ON_ATTACK: "واکنش به حمله",
	Trigger.ON_ABILITY: "واکنش به قابلیت",
	Trigger.ON_BEING_ATTACKED: "واکنش به حمله به خود",
	Trigger.ON_SPECIAL_ATTACK: "واکنش به حمله ویژه",
}

## Triggers that mark a card as a reaction card (GDD section 8).
const REACTION_TRIGGERS := [
	Trigger.ON_DIRECT_ATTACK,
	Trigger.ON_ATTACK,
	Trigger.ON_ABILITY,
	Trigger.ON_BEING_ATTACKED,
	Trigger.ON_SPECIAL_ATTACK,
]

## Six status effects (GDD section 12).
const STATUS_IDS: PackedStringArray = ["marked", "wounded", "stunned", "covered", "poisoned", "exposed"]

## Effect operations understood by CombatResolver and its helpers.
const EFFECT_OPS: PackedStringArray = [
	"status", "shield", "heal", "draw", "gain_energy", "reload",
	"set_weapon_state", "jam_modifier", "reveal_hand", "reveal_traps",
	"estimate_ammo", "weaken_next_attack", "steal_card", "cancel_direct_attack",
	"reduce_damage", "cancel_ability", "weaken_special_attack", "execute",
]

@export var id: String = ""
@export var name: String = ""
@export var type: Type = Type.ATTACK
@export var cost: int = 0
@export var target: Target = Target.NONE
@export var attack_level: AttackLevel = AttackLevel.NONE
@export var uses_ammo: bool = false
## Damage is stored as a min/max range (GDD: damage).
@export var damage_min: int = 0
@export var damage_max: int = 0
@export var effects: Array[Dictionary] = []
@export var trigger: Trigger = Trigger.NONE
## True when playing this card opens a reaction window for the opponent.
@export var reaction_window: bool = false
@export var randomness: Dictionary = {}
@export var duration: int = 0
@export var combo_tags: PackedStringArray = PackedStringArray()
@export var tags: PackedStringArray = PackedStringArray()
@export var max_copies: int = 2
@export var text: String = ""

func is_reaction() -> bool:
	return trigger in REACTION_TRIGGERS

func has_effect(op: String) -> bool:
	for effect in effects:
		if effect.get("op", "") == op:
			return true
	return false

func damage_text() -> String:
	if attack_level == AttackLevel.EXECUTION:
		return "حذف مشروط"
	if damage_max <= 0:
		return ""
	if damage_min == damage_max:
		return "آسیب %d" % damage_max
	return "آسیب %d تا %d" % [damage_min, damage_max]

func to_view_info() -> Dictionary:
	return {
		"card_id": id,
		"cost": cost,
		"title": name,
		"kind_label": TYPE_LABELS.get(type, ""),
		"kind": type,
		"damage_text": damage_text(),
		"effect_text": text,
	}

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id.strip_edges() == "":
		errors.append("id is empty")
	if name.strip_edges() == "":
		errors.append("name is empty")
	if text.strip_edges() == "":
		errors.append("text is empty")
	if cost < 0:
		errors.append("cost is negative")
	if max_copies < 1:
		errors.append("max_copies must be >= 1")
	if duration < 0:
		errors.append("duration is negative")
	if damage_min < 0 or damage_max < damage_min:
		errors.append("damage range is invalid")
	if attack_level != AttackLevel.NONE and type != Type.ATTACK:
		errors.append("only attack cards can have an attack level")
	if attack_level == AttackLevel.NORMAL and damage_max <= 0:
		errors.append("normal attack needs damage")
	if attack_level == AttackLevel.ENHANCED and trigger == Trigger.NONE and combo_tags.is_empty():
		errors.append("enhanced attack needs a condition or combo")
	if attack_level == AttackLevel.EXECUTION:
		if not has_effect("execute"):
			errors.append("execution attack needs an execute effect")
		if trigger != Trigger.TARGET_VULNERABLE:
			errors.append("execution attack needs the vulnerable trigger")
	if type == Type.ATTACK and target != Target.ENEMY:
		errors.append("attack cards must target the enemy")
	if uses_ammo and attack_level == AttackLevel.NONE:
		errors.append("only attack cards use ammo")
	if is_reaction():
		if reaction_window:
			errors.append("reaction cards cannot open another reaction window")
		if cost != 0:
			errors.append("reaction cards must cost 0 energy")
		if not ("reaction" in tags):
			errors.append("reaction card needs the reaction tag")
	elif "reaction" in tags:
		errors.append("reaction tag without a reaction trigger")
	for effect in effects:
		var op := str(effect.get("op", ""))
		if op == "" or not (op in EFFECT_OPS):
			errors.append("unknown effect op: %s" % (op if op != "" else "<missing>"))
			continue
		if op == "status":
			var status_id := str(effect.get("status", ""))
			if not (status_id in STATUS_IDS):
				errors.append("unknown status: %s" % status_id)
			if int(effect.get("duration", duration)) <= 0:
				errors.append("status effect needs a duration")
	if "random" in tags and randomness.is_empty():
		errors.append("random card needs randomness data")
	for key in randomness:
		if str(key).ends_with("_chance"):
			var p := float(randomness[key])
			if p < 0.0 or p > 1.0:
				errors.append("probability %s out of range: %s" % [str(key), str(p)])
	return errors
