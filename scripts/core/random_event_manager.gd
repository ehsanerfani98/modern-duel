class_name RandomEventManager
extends RefCounted
## Random environmental events at round start (GDD section 11).
## One of four events is chosen with the match's RandomResolver stream.
## Its effect lasts for the whole round and is written to the public log.

signal event_started(event: Dictionary)

var match_manager: MatchManager
var active_event_id := ""
var last_event_id := ""

func attach(manager: MatchManager) -> void:
	match_manager = manager
	active_event_id = ""
	last_event_id = ""
	if manager != null and not manager.round_started.is_connected(_on_round_started):
		manager.round_started.connect(_on_round_started)

func _on_round_started(_round_number: int, _starting_player: int) -> void:
	select_event()

func active_event() -> Dictionary:
	return RandomSettings.EVENT_DEFS.get(active_event_id, {})

func active_label() -> String:
	return str(active_event().get("label", ""))

func has_active_event() -> bool:
	return active_event_id != ""

## Public view for the UI and the log: id, label, text and round number.
func get_active_view() -> Dictionary:
	if active_event_id == "":
		return {"id": "", "label": "", "text": "", "round": 0}
	var def := active_event()
	var round_number := 0
	if match_manager != null:
		round_number = match_manager.round_number
	return {
		"id": active_event_id,
		"label": str(def.get("label", "")),
		"text": str(def.get("text", "")),
		"round": round_number,
	}

## Chooses the event for the current round and applies its effects.
## forced_id picks a specific event (for tests); an unknown id falls back to random.
## Returns the public view of the started event.
func select_event(forced_id: String = "") -> Dictionary:
	var event_id := forced_id
	if event_id == "" or not RandomSettings.EVENT_DEFS.has(event_id):
		event_id = _roll_event_id()
	if event_id == "":
		return {}
	active_event_id = event_id
	last_event_id = event_id
	var def := active_event()
	var view := get_active_view()
	_log("random_event", "رویداد محیطی: %s — %s" % [view["label"], view["text"]], "system", false, {
		"event": event_id, "round": view["round"], "label": view["label"],
	})
	_apply_event(event_id, def)
	event_started.emit(view.duplicate(true))
	return view

func _roll_event_id() -> String:
	if match_manager == null or match_manager.random_resolver == null:
		return ""
	return match_manager.random_resolver.roll_event_id()

func _apply_event(event_id: String, def: Dictionary) -> void:
	if match_manager == null:
		return
	var damage := int(def.get("damage", 0))
	if damage > 0:
		for i in MatchManager.PLAYER_COUNT:
			var player := match_manager.players[i]
			var shield_before := player.shield
			var loss := player.take_damage(damage)
			_log("random_event_effect", "%s: %s %d آسیب گرفت" % [def.get("label", ""), player.display_name, loss], "system", false, {
				"event": event_id, "player": i, "damage": loss, "shield_absorbed": shield_before - player.shield,
			})
		if match_manager.round_active:
			match_manager.check_round_end()
	var jam_delta := float(def.get("jam_delta", 0.0))
	if jam_delta > 0.0:
		var turns := int(def.get("jam_turns", 99))
		for i in MatchManager.PLAYER_COUNT:
			var player := match_manager.players[i]
			WeaponManager.add_jam_modifier(player, jam_delta, turns, "event_" + event_id)
			_log("random_event_effect", "%s: احتمال گیرکردن سلاح %s افزایش یافت" % [def.get("label", ""), player.display_name], "system", false, {
				"event": event_id, "player": i, "jam_chance": WeaponManager.jam_chance(player),
			})

## Extra energy cost a card pays because of the active event (0 when the card is not limited).
func extra_cost_for(card: CardData) -> int:
	if card == null:
		return 0
	var def := active_event()
	if def.is_empty():
		return 0
	var extra := int(def.get("extra_cost", 0))
	if extra <= 0:
		return 0
	for tag in def.get("extra_cost_tags", []):
		if str(tag) in card.tags:
			return extra
	var types: Array = def.get("extra_cost_types", [])
	if card.type in types:
		return extra
	return 0

## Energy cost of a card after the active event.
func get_card_cost(_player_index: int, card: CardData) -> int:
	if card == null:
		return 0
	return maxi(0, card.cost + extra_cost_for(card))

## True when the active event limits this card (extra cost or blocked tag).
func is_card_limited(card: CardData) -> bool:
	return extra_cost_for(card) > 0

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)
