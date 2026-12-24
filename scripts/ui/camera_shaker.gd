class_name CameraShaker
extends Node
## Lightweight trauma camera solver for the battle world.
## BattleScreen feeds it short impulses from VfxDirector; it offsets the whole
## world (backdrop, duelists and VFX) while the tactical HUD stays rock-steady.

var target: Node2D
var resting_position := Vector2.ZERO
var max_offset := Vector2(18.0, 12.0)
var enabled := true
var impulses: Array[Dictionary] = []
var shake_events := 0
var last_strength := 0.0
var last_duration := 0.0
var intensity := 0.0
var last_applied_offset := Vector2.ZERO
var peak_offset := 0.0
var _clock := 0.0

func setup(world_node: Node2D) -> void:
	target = world_node
	resting_position = Vector2.ZERO
	if target != null:
		target.position = resting_position
		target.rotation = 0.0
	set_process(false)

## Adds a decaying shake impulse. Strength is 0..1; duration is in seconds.
## Multiple overlapping effects stack their current envelopes (clamped to 1).
func add_shake(strength: float, duration: float) -> void:
	if not enabled or target == null or strength <= 0.0 or duration <= 0.0:
		return
	var clamped_strength := clampf(strength, 0.0, 1.0)
	impulses.append({"strength": clamped_strength, "duration": maxf(duration, 0.02), "age": 0.0})
	if impulses.size() > 16:
		impulses.pop_front()
	last_strength = clamped_strength
	last_duration = duration
	shake_events += 1
	set_process(true)

func clear() -> void:
	impulses.clear()
	intensity = 0.0
	last_applied_offset = Vector2.ZERO
	if target != null:
		target.position = resting_position
		target.rotation = 0.0
	set_process(false)

func _process(delta: float) -> void:
	if not enabled or target == null:
		return
	_clock += delta
	if impulses.is_empty():
		target.position = resting_position
		target.rotation = 0.0
		intensity = 0.0
		last_applied_offset = Vector2.ZERO
		set_process(false)
		return
	var energy := 0.0
	for i in range(impulses.size() - 1, -1, -1):
		var impulse: Dictionary = impulses[i]
		impulse["age"] = float(impulse.get("age", 0.0)) + delta
		var remaining := 1.0 - float(impulse["age"]) / float(impulse["duration"])
		if remaining <= 0.0:
			impulses.remove_at(i)
		else:
			energy += float(impulse["strength"]) * pow(remaining, 1.65)
	intensity = clampf(energy, 0.0, 1.0)
	if intensity <= 0.0001:
		target.position = resting_position
		target.rotation = 0.0
		last_applied_offset = Vector2.ZERO
		return
	# Layered sine noise gives a snappy, slightly directional camera jolt
	# without depending on gameplay RNG or frame-rate-specific randomness.
	var t := _clock
	var nx := (sin(t * 73.0 + 1.3) + 0.55 * sin(t * 119.0 + 0.4) + 0.3 * sin(t * 193.0 + 2.1)) / 1.85
	var ny := (sin(t * 89.0 + 2.4) + 0.55 * sin(t * 137.0 + 1.2) + 0.3 * sin(t * 211.0 + 0.7)) / 1.85
	var amplitude := pow(intensity, 1.35)
	last_applied_offset = Vector2(nx * max_offset.x, ny * max_offset.y) * amplitude
	peak_offset = maxf(peak_offset, last_applied_offset.length())
	target.position = resting_position + last_applied_offset
	# A tiny roll sells the camera bump. The pivot sits at the top-left, so keep
	# this extremely small to avoid visible gaps around the battle plate.
	target.rotation = 0.0018 * amplitude * sin(t * 57.0 + 0.8)
