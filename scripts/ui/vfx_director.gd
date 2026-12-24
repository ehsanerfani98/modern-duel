class_name VfxDirector
extends RefCounted
## Bridges Modern Duel game events to the 30 procedural VFX imported from vfx-2d.
## All effects remain the original BaseVfx scripts from EffectRegistry; this
## director only chooses an effect, source position and target position.

## Emitted for every started VFX; BattleScreen routes this to the camera shake
## solver and the pooled sound-effect player.
signal effect_started(effect_id: String)

## Per-effect camera feel: strength (0..1 trauma), duration in seconds and an
## optional delay matching the visual impact frame of travelling effects.
## Small shield/heal pulses are gentle; rockets, executions and explosions are
## the big hits. Every registered effect has a non-zero profile.
const SHAKE_PROFILES := {
	"single_shot": {"strength": 0.40, "duration": 0.22, "delay": 0.07},
	"triple_burst": {"strength": 0.46, "duration": 0.34, "delay": 0.08},
	"shotgun": {"strength": 0.68, "duration": 0.30, "delay": 0.04},
	"plasma_bolt": {"strength": 0.58, "duration": 0.34, "delay": 0.50},
	"laser_beam": {"strength": 0.50, "duration": 0.28, "delay": 0.17},
	"rocket": {"strength": 0.95, "duration": 0.58, "delay": 0.52},
	"lightning": {"strength": 0.52, "duration": 0.24, "delay": 0.02},
	"frost_shard": {"strength": 0.44, "duration": 0.28, "delay": 0.10},
	"deflect": {"strength": 0.34, "duration": 0.20, "delay": 0.14},
	"shockwave": {"strength": 0.58, "duration": 0.32, "delay": 0.34},
	"explosion": {"strength": 1.0, "duration": 0.64, "delay": 0.0},
	"slash": {"strength": 0.42, "duration": 0.24, "delay": 0.25},
	"defense_pulse": {"strength": 0.30, "duration": 0.22, "delay": 0.0},
	"enemy_fire": {"strength": 0.40, "duration": 0.32, "delay": 0.08},
	"hit_taken": {"strength": 0.44, "duration": 0.24, "delay": 0.0},
	"heal": {"strength": 0.24, "duration": 0.24, "delay": 0.05},
	"medkit": {"strength": 0.24, "duration": 0.24, "delay": 0.05},
	"health_orb": {"strength": 0.24, "duration": 0.22, "delay": 0.66},
	"revive": {"strength": 0.38, "duration": 0.46, "delay": 0.05},
	"speed_boost": {"strength": 0.26, "duration": 0.24, "delay": 0.0},
	"power_up": {"strength": 0.32, "duration": 0.32, "delay": 0.02},
	"shield_energy": {"strength": 0.28, "duration": 0.24, "delay": 0.0},
	"shield_hex": {"strength": 0.30, "duration": 0.26, "delay": 0.05},
	"shield_ice": {"strength": 0.30, "duration": 0.24, "delay": 0.0},
	"shield_break": {"strength": 0.54, "duration": 0.32, "delay": 0.0},
	"guardian_circle": {"strength": 0.30, "duration": 0.34, "delay": 0.04},
	"enemy_death": {"strength": 0.74, "duration": 0.52, "delay": 0.02},
	"player_death": {"strength": 0.80, "duration": 0.56, "delay": 0.02},
	"xp_pickup": {"strength": 0.22, "duration": 0.22, "delay": 0.40},
	"poison": {"strength": 0.26, "duration": 0.34, "delay": 0.08},
}

var fx_layer: Node2D
var actor_positions: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var played_history: Array[String] = []
var play_counts: Dictionary = {}
var _registry: Dictionary = {}
var _uncertain_variant := 0

func _init() -> void:
	for category in EffectRegistry.CATEGORIES:
		for entry in category.effects:
			_registry[str(entry.id)] = entry

func setup(layer: Node2D, player_position: Vector2, enemy_position: Vector2) -> void:
	fx_layer = layer
	actor_positions[0] = player_position
	actor_positions[1] = enemy_position

func set_actor_positions(player_position: Vector2, enemy_position: Vector2) -> void:
	actor_positions[0] = player_position
	actor_positions[1] = enemy_position

func all_effect_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in _registry:
		ids.append(str(id))
	ids.sort()
	return ids

func has_effect(effect_id: String) -> bool:
	return _registry.has(effect_id)

func shake_profile(effect_id: String) -> Dictionary:
	return SHAKE_PROFILES.get(effect_id, {"strength": 0.30, "duration": 0.22, "delay": 0.0})

## Instantiates one of the original VFX scripts at a world-space source/target.
func play(effect_id: String, from: Vector2, to: Vector2) -> BaseVfx:
	if fx_layer == null or not _registry.has(effect_id):
		return null
	var entry: Dictionary = _registry[effect_id]
	var script: GDScript = entry.script
	var fx: BaseVfx = script.new()
	fx.from = from
	fx.to = to
	fx_layer.add_child(fx)
	played_history.append(effect_id)
	play_counts[effect_id] = int(play_counts.get(effect_id, 0)) + 1
	effect_started.emit(effect_id)
	return fx

func play_at(effect_id: String, actor_index: int) -> BaseVfx:
	var pos := actor_positions[clampi(actor_index, 0, 1)]
	return play(effect_id, pos, pos)

func play_between(effect_id: String, from_actor: int, to_actor: int) -> BaseVfx:
	return play(effect_id, actor_positions[clampi(from_actor, 0, 1)], actor_positions[clampi(to_actor, 0, 1)])

## Picks and plays the visual for a card that CombatResolver just resolved.
## target_index is always the opponent seat; actor_index 0 is the blue left
## duelist and actor_index 1 is the red right duelist.
func on_card_resolved(card_id: String, actor_index: int, target_index: int, result: Dictionary) -> void:
	var actor_pos := actor_positions[clampi(actor_index, 0, 1)]
	var target_pos := actor_positions[clampi(target_index, 0, 1)]
	match card_id:
		"standard_shot":
			if actor_index == 1:
				play("enemy_fire", actor_pos, target_pos)
			else:
				play("single_shot", actor_pos, target_pos)
		"aimed_shot":
			play("laser_beam", actor_pos, target_pos)
		"burst_fire":
			play("triple_burst", actor_pos, target_pos)
		"surprise_attack":
			play("shotgun", actor_pos, target_pos)
		"execution":
			play("rocket", actor_pos, target_pos)
		"uncertain_shot":
			var variants := ["plasma_bolt", "lightning", "frost_shard"]
			play(variants[_uncertain_variant % variants.size()], actor_pos, target_pos)
			_uncertain_variant += 1
		"bayonet_strike":
			play("slash", actor_pos, target_pos)
		"trench", "smoke_screen":
			play_at("defense_pulse", actor_index)
		"ballistic_shield":
			play_at("shield_hex", actor_index)
		"emergency_shield":
			play_at("shield_energy", actor_index)
		"mark_target":
			play_at("power_up", target_index)
		"spy":
			play("xp_pickup", actor_pos, target_pos)
		"sabotage":
			play_at("poison", target_index)
		"recon":
			play("xp_pickup", actor_pos, target_pos)
		"deception":
			play("lightning", actor_pos, target_pos)
		"steal_card":
			# Health-orb authored path: from = collector, to = source.
			play("health_orb", actor_pos, target_pos)
		"weapon_repair":
			play_at("heal_plus", actor_index)
		"weapon_oil", "morale":
			play_at("power_up", actor_index)
		"reload", "random_reload":
			play_at("speed_boost", actor_index)
		"first_aid":
			if actor_index == 0:
				play_at("heal", actor_index)
			else:
				play_at("medkit", actor_index)
		"supplies":
			play("xp_pickup", actor_pos, actor_pos)
		"armored_support":
			play_at("guardian_circle", actor_index)
	# Secondary feedback, independent from the card silhouette above.
	if int(result.get("shield_absorbed", 0)) > 0:
		play_at("shield_break", target_index)
	if int(result.get("hp_loss", 0)) > 0 and not bool(result.get("miss", false)) and not bool(result.get("jammed", false)):
		play_at("hit_taken", target_index)

func on_reaction(reaction_id: String, responder_index: int, attacker_index: int) -> void:
	match reaction_id:
		"dodge":
			play("deflect", actor_positions[clampi(attacker_index, 0, 1)], actor_positions[clampi(responder_index, 0, 1)])
		"take_cover":
			play_at("shield_ice", responder_index)
		"counterattack":
			play("shockwave", actor_positions[clampi(responder_index, 0, 1)], actor_positions[clampi(attacker_index, 0, 1)])
		"disrupt":
			play_at("shield_break", attacker_index)
		"redirect_target":
			play_at("guardian_circle", responder_index)

func on_round_started(round_number: int) -> void:
	if round_number > 1:
		# Re-entering the arena restores both fighters to full health.
		play_at("revive", 0)
		play_at("revive", 1)

func on_environment_event(event_id: String) -> void:
	if event_id == "environmental_explosion":
		var center := (actor_positions[0] + actor_positions[1]) * 0.5
		play("explosion", center, center)

func on_pressure_damage(player_index: int) -> void:
	play_at("hit_taken", player_index)

func on_defeated(player_index: int) -> void:
	play_at("enemy_death" if player_index == 1 else "player_death", player_index)
