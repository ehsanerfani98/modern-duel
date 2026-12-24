class_name CombatSettings
extends RefCounted
## Combat tuning values (GDD sections 6, 9 and 12).
## DamageCalculator and CombatResolver read every modifier from here.

## Combo bonuses (GDD section 9).
const COMBO_MARK_SHOT_BONUS := 2
const COMBO_SMOKE_SURPRISE_BONUS := 2
const COMBO_SABOTAGE_SHOT_BONUS := 2

## Status modifiers.
const WOUNDED_NORMAL_BONUS := 2
const EXPOSED_BONUS := 2
const MARKED_ENHANCED_BONUS := 2
const COVERED_DIRECT_REDUCTION := 2

const COMBO_LABELS := {
	"mark_shot": "نشانه‌گیری + شلیک",
	"smoke_surprise": "پرده دود + حمله غافلگیرانه",
	"sabotage_shot": "خرابکاری + شلیک",
	"spy_deception": "جاسوسی + فریب",
}
