class_name RandomResolver
extends RefCounted
## Single source of randomness (GDD section 11).
## One seeded RandomNumberGenerator stream serves the whole match, so tests with a
## fixed seed are repeatable. Every chance value comes from card or settings data,
## and every random result is written to the battle log.

const EVENT_RANDOM := "random"

var rng := RandomNumberGenerator.new()
## Seed given to set_seed(); -1 means a random start.
var seed_value: int = -1

func _init(initial_seed: int = -1) -> void:
	reseed(initial_seed)

## Sets a fixed seed for repeatable tests.
func set_seed(new_seed: int) -> void:
	seed_value = new_seed
	rng.seed = new_seed

## Reseed with a fixed seed, or with a random one when the value is negative.
func reseed(new_seed: int = -1) -> void:
	if new_seed >= 0:
		set_seed(new_seed)
	else:
		seed_value = -1
		rng.randomize()

## Returns true with the given probability (0..1). 0% and 100% never roll the RNG.
func roll_chance(chance: float) -> bool:
	var p := clampf(chance, 0.0, 1.0)
	if p <= 0.0:
		return false
	if p >= 1.0:
		return true
	return rng.randf() < p

func roll_int(min_value: int, max_value: int) -> int:
	if max_value <= min_value:
		return min_value
	return rng.randi_range(min_value, max_value)

## Returns an index in [0, size), or -1 when size is not positive.
func pick_index(size: int) -> int:
	if size <= 0:
		return -1
	return rng.randi_range(0, size - 1)

## Rolls the accuracy of a random card (randomness.hit_chance) and logs the result.
## Returns {"hit", "chance", "roll", "card_id", "skipped"}.
func roll_hit(card: CardData, actor_label: String = "", actor_id: String = "system", player_index: int = -1) -> Dictionary:
	var result := {"hit": true, "chance": 1.0, "roll": 0.0, "card_id": card.id if card != null else "", "skipped": true}
	if card == null or not card.randomness.has("hit_chance"):
		return result
	var chance := float(card.randomness["hit_chance"])
	var roll := rng.randf()
	var hit := roll < chance
	result["hit"] = hit
	result["chance"] = chance
	result["roll"] = roll
	result["skipped"] = false
	var source := actor_label if actor_label != "" else "سیستم"
	_log(EVENT_RANDOM, "%s: نتیجه شانس «%s» — %s" % [source, card.name, "اصابت" if hit else "خطا"], actor_id, false, {
		"player": player_index, "card": card.id, "chance": chance, "roll": snappedf(roll, 0.001), "success": hit,
	})
	return result

## Rolls the reload amount of a reload card (randomness: reload_min, reload_max, bonus_chance).
## The amount itself is secret; WeaponManager logs it in a hidden entry.
func roll_reload(randomness: Dictionary) -> int:
	var low := maxi(0, int(randomness.get("reload_min", WeaponSettings.RELOAD_MIN)))
	var high := maxi(low, int(randomness.get("reload_max", WeaponSettings.RELOAD_MAX)))
	var rolled := rng.randi_range(low, high)
	var bonus := float(randomness.get("bonus_chance", 0.0))
	if bonus > 0.0 and roll_chance(bonus):
		rolled += 1
	return rolled

## Rolls how many cards a steal effect takes (randomness.steal_count) and logs it.
func roll_steal_count(randomness: Dictionary, actor_label: String = "", actor_id: String = "system", player_index: int = -1) -> int:
	var count := maxi(1, int(randomness.get("steal_count", 1)))
	var source := actor_label if actor_label != "" else "سیستم"
	_log(EVENT_RANDOM, "%s: نتیجه شانس «سرقت کارت» — %d کارت" % [source, count], actor_id, false, {
		"player": player_index, "kind": "steal_count", "count": count, "success": true,
	})
	return count

## Picks one environmental event id with equal chance.
func roll_event_id() -> String:
	if RandomSettings.EVENT_IDS.is_empty():
		return ""
	return str(RandomSettings.EVENT_IDS[pick_index(RandomSettings.EVENT_IDS.size())])

## Chance for an unexpected environmental event. Returns the event id or "".
func roll_unexpected_event(chance: float = -1.0) -> String:
	var p := chance if chance >= 0.0 else RandomSettings.UNEXPECTED_EVENT_CHANCE
	var hit := roll_chance(p)
	var event_id := ""
	if hit:
		event_id = roll_event_id()
	_log(EVENT_RANDOM, "رویداد غیرمنتظره: %s" % ("رویداد محیطی تصادفی انتخاب شد" if hit else "رویدادی رخ نداد"), "system", false, {
		"kind": "unexpected_event", "chance": p, "success": hit, "event": event_id,
	})
	return event_id

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)
