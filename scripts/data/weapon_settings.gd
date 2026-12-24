class_name WeaponSettings
extends RefCounted
## Weapon tuning values (GDD sections 5 and 7).
## Kept in data so cards, logic and tests read one source.

const MAGAZINE_CAPACITY := 3

## Base jam chance for each weapon state.
const BASE_JAM_CHANCES := {
	PlayerState.WeaponState.HEALTHY: 0.05,
	PlayerState.WeaponState.DAMAGED: 0.20,
	PlayerState.WeaponState.TAMPERED: 0.35,
}

const RELOAD_MIN := 1
const RELOAD_MAX := 3
const JAM_ENERGY_LOSS := 1
