class_name StatusEffectManager
extends RefCounted
## Status effects and visible equipment (GDD sections 10 and 12).
## - Six statuses: Marked, Wounded, Stunned, Covered, Poisoned, Exposed.
## - Durations tick at the owner's turn end; Poisoned hits at the owner's turn start.
## - Equipment stays in PlayerState.equipment and is part of the public view.
## Every number comes from StatusSettings / EquipmentSettings.

const EVENT_STATUS := "status"
const EVENT_STATUS_EXPIRED := "status_expired"
const EVENT_STATUS_REMOVED := "status_removed"
const EVENT_EQUIPMENT := "equipment"
const EVENT_EQUIPMENT_REMOVED := "equipment_removed"

const ATTACK_NORMAL := CardData.AttackLevel.NORMAL
const ATTACK_ENHANCED := CardData.AttackLevel.ENHANCED

# ---------------- Status definitions ----------------

static func all_status_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for status_id in StatusSettings.STATUS_DEFS:
		ids.append(str(status_id))
	return ids

static func is_valid_status(status_id: String) -> bool:
	return StatusSettings.STATUS_DEFS.has(status_id)

static func definition(status_id: String) -> Dictionary:
	return StatusSettings.STATUS_DEFS.get(status_id, {})

static func display_name(status_id: String) -> String:
	return str(definition(status_id).get("label", status_id))

static func default_duration(status_id: String) -> int:
	return int(definition(status_id).get("default_duration", 0))

static func effect_timing(status_id: String) -> String:
	return str(definition(status_id).get("effect_timing", StatusSettings.EFFECT_PASSIVE))

# ---------------- Apply, remove, tick ----------------

## Applies a status. A longer remaining duration is kept when applied again.
## Returns {"ok", "status", "turns", "refreshed"}.
static func apply_status(target: PlayerState, status_id: String, turns: int, actor_label: String = "", actor_id: String = "", card_id: String = "") -> Dictionary:
	var result := {"ok": false, "status": status_id, "turns": 0, "refreshed": false}
	if target == null or not is_valid_status(status_id) or turns <= 0:
		return result
	var before: int = target.status_turns(status_id)
	target.add_status(status_id, turns)
	var after: int = target.status_turns(status_id)
	result["ok"] = true
	result["turns"] = after
	result["refreshed"] = before > 0
	var source := actor_label if actor_label != "" else target.display_name
	var actor := actor_id if actor_id != "" else target.player_id
	_log(EVENT_STATUS, "%s: وضعیت %s روی %s (%d نوبت)" % [source, status_id, target.display_name, after], actor, false, {
		"target": target.player_id, "status": status_id, "turns": after, "refreshed": before > 0, "card": card_id,
	})
	return result

static func remove_status(target: PlayerState, status_id: String, reason: String = "") -> bool:
	if target == null or not target.has_status(status_id):
		return false
	target.remove_status(status_id)
	_log(EVENT_STATUS_REMOVED, "وضعیت %s از %s حذف شد" % [status_id, target.display_name], target.player_id, false, {
		"target": target.player_id, "status": status_id, "reason": reason,
	})
	return true

## Turn Start: statuses with a start-of-turn effect act. Returns {"damage", "effects"}.
static func tick_turn_start(player: PlayerState, owner_index: int = -1) -> Dictionary:
	var result := {"damage": 0, "effects": []}
	if player == null:
		return result
	for status_id in all_status_ids():
		if not player.has_status(status_id):
			continue
		var def := definition(status_id)
		if str(def.get("effect_timing", StatusSettings.EFFECT_PASSIVE)) != StatusSettings.EFFECT_TURN_START:
			continue
		var amount := int(def.get("turn_start_damage", 0))
		if amount <= 0:
			continue
		var loss := player.take_damage(amount)
		result["damage"] = int(result["damage"]) + loss
		var effects: Array = result["effects"]
		effects.append({"status": status_id, "damage": loss})
		_log(EVENT_STATUS, "%s: %s %d آسیب گرفت" % [def.get("name", status_id), player.display_name, loss], player.player_id, false, {
			"player": owner_index, "status": status_id, "damage": loss,
		})
	return result

## Turn End of the status owner: every duration drops by one and expired statuses are removed.
## Returns the list of expired status ids.
static func tick_turn_end(player: PlayerState, owner_index: int = -1) -> Array[String]:
	var expired: Array[String] = []
	if player == null:
		return expired
	for key in player.statuses.keys():
		var status_id := str(key)
		var remaining := int(player.statuses[key]) - 1
		if remaining <= 0:
			player.statuses.erase(key)
			expired.append(status_id)
			_log(EVENT_STATUS_EXPIRED, "وضعیت %s روی %s تمام شد" % [status_id, player.display_name], player.player_id, false, {
				"player": owner_index, "status": status_id,
			})
		else:
			player.statuses[key] = remaining
	return expired

# ---------------- Status rules used by combat ----------------

## True when the player has a status that allows conditional execution.
static func is_vulnerable(player: PlayerState) -> bool:
	if player == null:
		return false
	for status_id in player.statuses:
		if bool(definition(str(status_id)).get("vulnerable", false)):
			return true
	return false

static func blocks_reactions(player: PlayerState) -> bool:
	if player == null:
		return false
	for status_id in player.statuses:
		if bool(definition(str(status_id)).get("blocks_reactions", false)):
			return true
	return false

## Damage added by the target's statuses for this attack level.
static func attack_status_bonus(target: PlayerState, attack_level: int) -> int:
	if target == null:
		return 0
	var bonus := 0
	if target.has_status("wounded") and attack_level == ATTACK_NORMAL:
		bonus += int(definition("wounded").get("normal_damage_bonus", 0))
	if target.has_status("exposed"):
		bonus += int(definition("exposed").get("all_damage_bonus", 0))
	if target.has_status("marked") and attack_level == ATTACK_ENHANCED:
		bonus += int(definition("marked").get("enhanced_damage_bonus", 0))
	return bonus

## Damage taken off a direct attack by the target's Covered status.
static func covered_reduction(is_direct: bool, target: PlayerState, ignore_covered: bool = false) -> int:
	if target == null or ignore_covered or not is_direct or not target.has_status("covered"):
		return 0
	return int(definition("covered").get("direct_damage_reduction", 0))

## Status list for the UI: [{"id", "label", "turns", "timing"}].
static func get_status_view(player: PlayerState) -> Array[Dictionary]:
	var view: Array[Dictionary] = []
	if player == null:
		return view
	for status_id in CardData.STATUS_IDS:
		if not player.has_status(status_id):
			continue
		view.append({
			"id": status_id,
			"label": display_name(status_id),
			"turns": player.status_turns(status_id),
			"timing": effect_timing(status_id),
		})
	return view

# ---------------- Equipment ----------------

static func is_valid_equipment(equipment_id: String) -> bool:
	return EquipmentSettings.EQUIPMENT_DEFS.has(equipment_id)

static func equipment_definition(equipment_id: String) -> Dictionary:
	return EquipmentSettings.EQUIPMENT_DEFS.get(equipment_id, {})

static func equipment_display_name(equipment_id: String) -> String:
	return str(equipment_definition(equipment_id).get("label", equipment_id))

static func has_equipment(player: PlayerState, equipment_id: String) -> bool:
	return player != null and player.equipment.has(equipment_id)

## Installs visible equipment on a player. Unknown or duplicate equipment is rejected.
static func install_equipment(player: PlayerState, equipment_id: String, owner_index: int = -1) -> bool:
	if player == null or not is_valid_equipment(equipment_id) or player.equipment.has(equipment_id):
		return false
	player.equipment.append(equipment_id)
	_log(EVENT_EQUIPMENT, "%s تجهیزات «%s» را نصب کرد" % [player.display_name, equipment_display_name(equipment_id)], player.player_id, false, {
		"player": owner_index, "equipment": equipment_id,
	})
	return true

static func remove_equipment(player: PlayerState, equipment_id: String, reason: String = "") -> bool:
	if player == null or not player.equipment.has(equipment_id):
		return false
	player.equipment.erase(equipment_id)
	_log(EVENT_EQUIPMENT_REMOVED, "%s: تجهیزات «%s» برداشته شد" % [player.display_name, equipment_display_name(equipment_id)], player.player_id, false, {
		"equipment": equipment_id, "reason": reason,
	})
	return true

static func equipment_damage_bonus(player: PlayerState) -> int:
	if player == null:
		return 0
	var bonus := 0
	for item in player.equipment:
		bonus += int(equipment_definition(str(item)).get("damage_bonus", 0))
	return bonus

static func equipment_damage_reduction(player: PlayerState) -> int:
	if player == null:
		return 0
	var reduction := 0
	for item in player.equipment:
		reduction += int(equipment_definition(str(item)).get("damage_reduction", 0))
	return reduction

static func equipment_labels(player: PlayerState) -> Array[String]:
	var labels: Array[String] = []
	if player == null:
		return labels
	for item in player.equipment:
		labels.append(equipment_display_name(str(item)))
	return labels

static func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)
