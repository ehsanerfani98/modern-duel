class_name StatusSettings
extends RefCounted
## Six status effects (GDD section 12), data-driven.
## Every status has a duration, an activation source, a removal rule and its effect.

const EFFECT_PASSIVE := "passive"
const EFFECT_TURN_START := "owner_turn_start"
const DURATION_TICK := "owner_turn_end"

const POISON_DAMAGE_PER_TURN := 1

const STATUS_DEFS := {
	"marked": {
		"name": "Marked",
		"label": "نشانه‌گذاری",
		"default_duration": 2,
		"effect_timing": EFFECT_PASSIVE,
		"activates_on": "mark abilities and cards that mark a target",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"vulnerable": true,
		"enhanced_damage_bonus": CombatSettings.MARKED_ENHANCED_BONUS,
	},
	"wounded": {
		"name": "Wounded",
		"label": "زخمی",
		"default_duration": 2,
		"effect_timing": EFFECT_PASSIVE,
		"activates_on": "melee and wounding attacks",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"normal_damage_bonus": CombatSettings.WOUNDED_NORMAL_BONUS,
	},
	"stunned": {
		"name": "Stunned",
		"label": "گیج",
		"default_duration": 1,
		"effect_timing": EFFECT_PASSIVE,
		"activates_on": "deception and stunning tricks",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"blocks_reactions": true,
	},
	"covered": {
		"name": "Covered",
		"label": "در پوشش",
		"default_duration": 2,
		"effect_timing": EFFECT_PASSIVE,
		"activates_on": "cover abilities and cards",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"direct_damage_reduction": CombatSettings.COVERED_DIRECT_REDUCTION,
	},
	"poisoned": {
		"name": "Poisoned",
		"label": "مسموم",
		"default_duration": 2,
		"effect_timing": EFFECT_TURN_START,
		"activates_on": "sabotage and poison abilities",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"turn_start_damage": POISON_DAMAGE_PER_TURN,
	},
	"exposed": {
		"name": "Exposed",
		"label": "آشکار",
		"default_duration": 2,
		"effect_timing": EFFECT_PASSIVE,
		"activates_on": "sabotage and exposing abilities",
		"removes_when": "its duration runs out at the owner's turn end, or the round ends",
		"vulnerable": true,
		"all_damage_bonus": CombatSettings.EXPOSED_BONUS,
	},
}
