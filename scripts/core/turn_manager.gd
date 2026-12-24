class_name TurnManager
extends RefCounted
## Turn flow and the five turn phases (GDD section 4).
## Turn Start -> Main -> Reaction Window -> Resolution -> Turn End.
## The reaction window and resolution run around each played card.

enum TurnPhase { IDLE, TURN_START, MAIN, REACTION_WINDOW, RESOLUTION, TURN_END }

const PHASE_LABELS := {
	TurnPhase.IDLE: "بی‌نوبت",
	TurnPhase.TURN_START: "شروع نوبت",
	TurnPhase.MAIN: "فاز اصلی",
	TurnPhase.REACTION_WINDOW: "پنجره واکنش",
	TurnPhase.RESOLUTION: "حل اثر",
	TurnPhase.TURN_END: "پایان نوبت",
}

## Poisoned deals 1 damage at Turn Start (GDD section 12; phase 8 expands statuses).
const POISON_DAMAGE := 1

signal phase_changed(phase: TurnPhase)
signal turn_started(player_index: int, turn_index: int)
signal turn_ended(player_index: int)
signal reaction_window_opened(active_player: int, responder_index: int, context: Dictionary)
signal resolution_started(context: Dictionary)

var match_manager: MatchManager
var phase: TurnPhase = TurnPhase.IDLE
var active_player_index := -1
var turn_index := 0
var current_context: Dictionary = {}
var phase_history: Array[TurnPhase] = []

func attach(manager: MatchManager) -> void:
	match_manager = manager
	phase = TurnPhase.IDLE
	active_player_index = -1
	turn_index = 0
	current_context = {}
	phase_history.clear()
	if match_manager != null and not match_manager.round_started.is_connected(_on_match_round_started):
		match_manager.round_started.connect(_on_match_round_started)

func is_turn_active() -> bool:
	return active_player_index >= 0 and phase != TurnPhase.IDLE

func active_player() -> PlayerState:
	if match_manager == null or active_player_index < 0:
		return null
	return match_manager.players[active_player_index]

func opponent_index() -> int:
	if active_player_index < 0:
		return -1
	return 1 - active_player_index

## Starts the first turn of the current round with the round's starting player.
func begin_first_turn() -> bool:
	if match_manager == null or not match_manager.round_active:
		return false
	return begin_turn(match_manager.starting_player_index)

func begin_turn(player_index: int) -> bool:
	if match_manager == null or not match_manager.round_active:
		return false
	if player_index < 0 or player_index >= MatchManager.PLAYER_COUNT:
		return false
	if phase != TurnPhase.IDLE:
		return false
	active_player_index = player_index
	turn_index += 1
	current_context = {}
	var player := match_manager.players[active_player_index]
	for other in match_manager.players:
		other.reset_reactions()
	_set_phase(TurnPhase.TURN_START)
	var logger := _get_logger()
	if logger != null:
		logger.begin_turn(turn_index)

	# Turn Start: energy goes back to base, one card is drawn, start effects run.
	player.refill_energy()
	var drawn := DeckManager.draw_card(player, match_manager.rng)
	_apply_start_of_turn_effects(player)
	_log("turn_start", "%s نوبت %d را شروع کرد" % [player.display_name, turn_index], player.player_id, false, {
		"player": player_index, "turn": turn_index, "drawn": drawn != null,
	})
	turn_started.emit(active_player_index, turn_index)
	if player.is_defeated() or not match_manager.round_active:
		if match_manager.round_active:
			match_manager.check_round_end()
		_set_phase(TurnPhase.IDLE)
		return true
	_set_phase(TurnPhase.MAIN)
	return true

## Pays the energy cost of a card. Rejected when it is not this player's Main phase
## or when there is not enough energy.
func try_pay_for_card(player_index: int, card: CardData, cost_override: int = -1) -> bool:
	if card == null or not _can_act(player_index):
		return false
	var player := match_manager.players[player_index]
	var cost: int = maxi(0, cost_override) if cost_override >= 0 else card.cost
	if not player.spend_energy(cost):
		return false
	_log("energy", "%s انرژی کارت «%s» را پرداخت کرد (%d)" % [player.display_name, card.name, cost], player.player_id, false, {
		"card": card.id, "cost": cost,
	})
	return true

## Opens the Reaction Window for the opponent (card with reaction_window).
func open_reaction_window(context: Dictionary = {}) -> bool:
	if match_manager == null or not match_manager.round_active or active_player_index < 0:
		return false
	if phase != TurnPhase.MAIN:
		return false
	current_context = context.duplicate(true)
	_set_phase(TurnPhase.REACTION_WINDOW)
	reaction_window_opened.emit(active_player_index, opponent_index(), current_context.duplicate(true))
	return true

## Closes the Reaction Window and moves to Resolution.
func close_reaction_window() -> bool:
	if phase != TurnPhase.REACTION_WINDOW:
		return false
	_set_phase(TurnPhase.RESOLUTION)
	resolution_started.emit(current_context.duplicate(true))
	return true

## Moves straight to Resolution (card without a reaction window).
func begin_resolution(context: Dictionary = {}) -> bool:
	if phase != TurnPhase.MAIN or match_manager == null or not match_manager.round_active:
		return false
	current_context = context.duplicate(true)
	_set_phase(TurnPhase.RESOLUTION)
	resolution_started.emit(current_context.duplicate(true))
	return true

## After all effects are applied the turn returns to Main, or stops when the round ended.
func finish_resolution() -> bool:
	if phase != TurnPhase.RESOLUTION:
		return false
	current_context = {}
	if match_manager != null and match_manager.round_active and active_player_index >= 0:
		_set_phase(TurnPhase.MAIN)
	else:
		_set_phase(TurnPhase.IDLE)
	return true

## Closes the active turn when the round ends outside combat resolution
## (for example a UI surrender). Unlike end_turn(), this runs no end-of-turn
## effects and does not count another completed turn or trigger pressure.
func cancel_round() -> void:
	if match_manager == null or match_manager.round_active:
		return
	current_context = {}
	active_player_index = -1
	_set_phase(TurnPhase.IDLE)

## Turn End: end effects run, statuses tick, MatchManager counts the turn and
## the next player's turn starts automatically when the round is still active.
func end_turn() -> bool:
	if match_manager == null or active_player_index < 0 or not match_manager.round_active:
		return false
	if phase != TurnPhase.MAIN and phase != TurnPhase.REACTION_WINDOW:
		return false
	var finishing_player := active_player_index
	var player := match_manager.players[finishing_player]
	_set_phase(TurnPhase.TURN_END)
	current_context = {}
	_apply_end_of_turn_effects(player)
	_log("turn_end", "پایان نوبت %s" % player.display_name, player.player_id, false, {
		"player": finishing_player, "turn": turn_index,
	})
	active_player_index = -1
	_set_phase(TurnPhase.IDLE)
	turn_ended.emit(finishing_player)
	match_manager.complete_turn(finishing_player)
	if match_manager.round_active:
		begin_turn((finishing_player + 1) % MatchManager.PLAYER_COUNT)
	return match_manager.round_active and phase != TurnPhase.IDLE

func _can_act(player_index: int) -> bool:
	if match_manager == null or not match_manager.round_active:
		return false
	if phase != TurnPhase.MAIN or player_index != active_player_index:
		return false
	if player_index < 0 or player_index >= MatchManager.PLAYER_COUNT:
		return false
	return true

func _apply_start_of_turn_effects(player: PlayerState) -> void:
	StatusEffectManager.tick_turn_start(player, active_player_index)

func _apply_end_of_turn_effects(player: PlayerState) -> void:
	# Statuses tick at the owner's turn end; timed weapon modifiers also lose one turn.
	StatusEffectManager.tick_turn_end(player, active_player_index)
	for i in range(player.jam_modifiers.size() - 1, -1, -1):
		var modifier: Dictionary = player.jam_modifiers[i]
		var turns := int(modifier.get("turns", 0)) - 1
		if turns <= 0:
			player.jam_modifiers.remove_at(i)
		else:
			modifier["turns"] = turns
			player.jam_modifiers[i] = modifier

func _on_match_round_started(_round_number: int, _starting_player: int) -> void:
	turn_index = 0
	active_player_index = -1
	current_context = {}
	phase = TurnPhase.IDLE
	phase_history.clear()

func _set_phase(new_phase: TurnPhase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	phase_history.append(phase)
	phase_changed.emit(phase)

func _get_logger() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("BattleLogManager")

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var logger := _get_logger()
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)
