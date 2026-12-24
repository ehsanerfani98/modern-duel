extends Node
## Central battle log (autoload: BattleLogManager).
## Public entries can be shown in the UI.
## Hidden entries hold secret data and must never be shown in the UI.
## Only public entries are emitted through entry_added.

signal entry_added(entry: Dictionary)

var _entries: Array[Dictionary] = []
var _round := 0
var _turn := 0

func clear() -> void:
	_entries.clear()
	_round = 0
	_turn = 0

func begin_round(round_number: int) -> void:
	_round = round_number
	_turn = 0
	log_event("round_start", "شروع راند %d" % round_number)

func begin_turn(turn_number: int) -> void:
	_turn = turn_number

func log_event(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> Dictionary:
	var entry := {
		"round": _round,
		"turn": _turn,
		"actor": actor,
		"type": event_type,
		"text": text,
		"hidden": hidden,
		"data": data.duplicate(true),
	}
	_entries.append(entry)
	if not hidden:
		entry_added.emit(entry.duplicate(true))
	return entry

func get_entries(include_hidden: bool = false) -> Array[Dictionary]:
	if include_hidden:
		return _entries.duplicate(true)
	var result: Array[Dictionary] = []
	for entry in _entries:
		if not entry["hidden"]:
			result.append(entry.duplicate(true))
	return result

func get_public_entries() -> Array[Dictionary]:
	return get_entries(false)
