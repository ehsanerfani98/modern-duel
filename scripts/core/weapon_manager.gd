class_name WeaponManager
extends RefCounted
## Weapon system (GDD sections 5 and 7): ammo, reload and jamming.
## Ammo is secret: public log entries never contain ammo counts or reload amounts.

enum ShotResult { FIRED, JAMMED, NO_AMMO, INVALID }

const EVENT_SHOT := "shot"
const EVENT_JAM := "weapon_jam"
const EVENT_RELOAD := "reload"
const EVENT_RELOAD_AMOUNT := "reload_amount"
const EVENT_WEAPON_STATE := "weapon_state"
const EVENT_JAM_MODIFIER := "jam_modifier"

const STATE_NAMES := {
	PlayerState.WeaponState.HEALTHY: "healthy",
	PlayerState.WeaponState.DAMAGED: "damaged",
	PlayerState.WeaponState.TAMPERED: "tampered",
}

static func weapon_state_from_string(state_text: String) -> int:
	var wanted := state_text.strip_edges().to_lower()
	for state in STATE_NAMES:
		if STATE_NAMES[state] == wanted:
			return state
	return -1

static func base_jam_chance(player: PlayerState) -> float:
	if player == null:
		return 0.0
	return float(WeaponSettings.BASE_JAM_CHANCES.get(player.weapon_state, 0.0))

## Jam chance after the base value and every active modifier (clamped to 0..1).
static func jam_chance(player: PlayerState) -> float:
	if player == null:
		return 0.0
	var chance := base_jam_chance(player)
	for modifier in player.jam_modifiers:
		chance += float(modifier.get("delta", 0.0))
	return clampf(chance, 0.0, 1.0)

static func ammo_count(player: PlayerState) -> int:
	return player.ammo if player != null else 0

static func can_fire(player: PlayerState) -> bool:
	return player != null and player.ammo > 0

static func free_space(player: PlayerState) -> int:
	if player == null:
		return 0
	return maxi(0, player.magazine_capacity - player.ammo)

## Tries to fire one shot. The jam roll happens first.
## - JAMMED: no shot, no ammo spent, 1 energy lost, disruption recorded in the log.
## - FIRED: 1 ammo spent, public "shot" sign logged without any ammo count.
## - NO_AMMO: nothing happens, no roll and no energy loss.
static func attempt_shot(player: PlayerState, rng: RandomNumberGenerator) -> int:
	if player == null or rng == null:
		return ShotResult.INVALID
	if player.ammo <= 0:
		return ShotResult.NO_AMMO
	var chance := jam_chance(player)
	if chance > 0.0 and rng.randf() < chance:
		var lost: int = mini(WeaponSettings.JAM_ENERGY_LOSS, player.energy)
		player.energy -= lost
		player.jam_count += 1
		_log(player, EVENT_JAM, "%s: سلاح گیر کرد؛ شلیک انجام نشد و ۱ انرژی از دست رفت" % player.display_name, false, {
			"player": player.player_id, "energy_lost": lost, "jam_chance": chance,
		})
		return ShotResult.JAMMED
	player.ammo -= 1
	_log(player, EVENT_SHOT, "%s شلیک کرد" % player.display_name, false, {
		"player": player.player_id,
	})
	return ShotResult.FIRED

## Reloads 1..3 bullets (plus one bonus bullet with bonus_chance) up to magazine capacity.
## Returns the number of bullets actually added. The amount is hidden; the public log
## only shows that the reload happened.
static func reload_weapon(
	player: PlayerState,
	rng: RandomNumberGenerator,
	min_add: int = WeaponSettings.RELOAD_MIN,
	max_add: int = WeaponSettings.RELOAD_MAX,
	bonus_chance: float = 0.0,
	card_id: String = "",
	pre_rolled: int = -1
) -> int:
	if player == null or rng == null:
		return 0
	var low: int = maxi(0, mini(min_add, max_add))
	var high: int = maxi(low, max_add)
	var rolled := pre_rolled
	if rolled < 0:
		rolled = rng.randi_range(low, high)
		if bonus_chance > 0.0 and rng.randf() < bonus_chance:
			rolled += 1
	var added: int = mini(rolled, free_space(player))
	player.ammo += added
	_log(player, EVENT_RELOAD, "%s سلاح را بارگذاری کرد" % player.display_name, false, {
		"player": player.player_id, "card": card_id,
	})
	_log(player, EVENT_RELOAD_AMOUNT, "مقدار بارگذاری برای %s: %d گلوله" % [player.display_name, added], true, {
		"player": player.player_id, "added": added, "ammo": player.ammo, "card": card_id,
	})
	return added

static func set_weapon_state(player: PlayerState, state: int, card_id: String = "") -> bool:
	if player == null:
		return false
	if not STATE_NAMES.has(state):
		return false
	var changed: bool = player.weapon_state != state
	player.weapon_state = state
	var state_name: String = STATE_NAMES[state]
	_log(player, EVENT_WEAPON_STATE, "%s وضعیت سلاح: %s" % [player.display_name, state_name], false, {
		"player": player.player_id, "state": state_name, "jam_chance": jam_chance(player), "card": card_id,
	})
	return changed

## Adds a timed jam-chance change. A negative delta lowers the chance.
static func add_jam_modifier(player: PlayerState, delta: float, turns: int, card_id: String = "") -> bool:
	if player == null or turns <= 0:
		return false
	player.jam_modifiers.append({"delta": delta, "turns": turns})
	var percent := int(roundf(delta * 100.0))
	_log(player, EVENT_JAM_MODIFIER, "%s: احتمال گیرکردن سلاح %d درصد تغییر کرد (%d نوبت)" % [player.display_name, percent, turns], false, {
		"player": player.player_id, "delta": delta, "turns": turns, "jam_chance": jam_chance(player), "card": card_id,
	})
	return true

## Runs the repair / equipment operations of a card on the owner's weapon:
## set_weapon_state, jam_modifier and reload. Other operations are ignored here.
## Returns {"applied", "reloaded", "state_changed", "jam_modifier_added"}.
static func apply_equipment_card(player: PlayerState, card: CardData, rng: RandomNumberGenerator) -> Dictionary:
	var result := {"applied": false, "reloaded": 0, "state_changed": false, "jam_modifier_added": false}
	if player == null or card == null:
		return result
	for effect in card.effects:
		var op := str(effect.get("op", ""))
		match op:
			"set_weapon_state":
				var state := weapon_state_from_string(str(effect.get("state", "")))
				if state >= 0:
					result["state_changed"] = set_weapon_state(player, state, card.id)
					result["applied"] = true
			"jam_modifier":
				if add_jam_modifier(player, float(effect.get("delta", 0.0)), int(effect.get("duration", 0)), card.id):
					result["jam_modifier_added"] = true
					result["applied"] = true
			"reload":
				var min_add := int(effect.get("min", WeaponSettings.RELOAD_MIN))
				var max_add := int(effect.get("max", WeaponSettings.RELOAD_MAX))
				var bonus := float(card.randomness.get("bonus_chance", 0.0))
				result["reloaded"] = reload_weapon(player, rng, min_add, max_add, bonus, card.id)
				result["applied"] = true
	return result

## Weapon data for UI. The opponent's view never includes the ammo count.
static func get_weapon_view(player: PlayerState, is_owner: bool) -> Dictionary:
	if player == null:
		return {}
	var view := {
		"capacity": player.magazine_capacity,
		"weapon_state": player.weapon_state,
		"jam_chance": jam_chance(player),
	}
	if is_owner:
		view["ammo"] = player.ammo
	return view

static func _log(player: PlayerState, event_type: String, text: String, hidden: bool, data: Dictionary) -> void:
	var logger := _get_logger()
	if logger != null:
		logger.log_event(event_type, text, player.player_id, hidden, data)

static func _get_logger() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("BattleLogManager")
