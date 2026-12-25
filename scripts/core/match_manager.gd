class_name MatchManager
extends RefCounted
## Match and round flow (GDD sections 2 and 13).
## Pure logic; TurnManager, RandomEventManager and the UI drive it in later phases.

enum Phase { IDLE, EVENT_SELECT, ROUND_START, BATTLE, ROUND_END, MATCH_END }
enum RoundEndReason { NONE, HP_ZERO, EXECUTION, SURRENDER, TIME_LIMIT }

const PLAYER_COUNT := 2
const MAX_ROUNDS := 3
const ROUNDS_TO_WIN := 2
const TURNS_PER_PLAYER_LIMIT := 12
## Pressure starts after the 8th turn of a player; damage begins from turn 9.
const PRESSURE_AFTER_TURN := 8
## In Sudden Death, exhaustion starts after this many completed turns
## (two full turns per player) so a stalled round can never continue forever.
const SUDDEN_DEATH_GRACE_TURNS := 4

const ROUND_END_LABELS := {
	RoundEndReason.NONE: "",
	RoundEndReason.HP_ZERO: "جان به صفر رسید",
	RoundEndReason.EXECUTION: "حمله مرگبار",
	RoundEndReason.SURRENDER: "تسلیم",
	RoundEndReason.TIME_LIMIT: "پایان محدودیت زمانی",
}

signal phase_changed(phase: Phase)
signal round_started(round_number: int, starting_player: int)
signal round_ended(round_number: int, winner_id: String, reason: RoundEndReason)
signal match_ended(winner_id: String)

var players: Array[PlayerState] = []
## Single randomness source of the match (GDD section 11).
var random_resolver: RandomResolver = RandomResolver.new()
## Shared RNG stream; the same stream as random_resolver.rng.
var rng: RandomNumberGenerator:
	get:
		return random_resolver.rng
var phase: Phase = Phase.IDLE
var round_number := 0
var first_starter := 0
var starting_player_index := 0
## Fixed deck of each player for the whole match.
var master_decks: Array = []
var round_active := false
var sudden_death := false
var sudden_death_turns := 0
var turn_counts: Array[int] = [0, 0]
var last_round_winner_id := ""
var last_round_reason: RoundEndReason = RoundEndReason.NONE
var match_winner_id := ""

func setup(seed_value: int = -1, player_names: Array = ["بازیکن ۱", "بازیکن ۲"]) -> void:
	random_resolver.reseed(seed_value)
	players.clear()
	for i in PLAYER_COUNT:
		var name_text := "بازیکن %d" % (i + 1)
		if i < player_names.size():
			name_text = str(player_names[i])
		players.append(PlayerState.new("player_%d" % i, name_text))
	round_number = 0
	first_starter = 0
	starting_player_index = 0
	master_decks = []
	round_active = false
	sudden_death = false
	sudden_death_turns = 0
	turn_counts = [0, 0]
	last_round_winner_id = ""
	last_round_reason = RoundEndReason.NONE
	match_winner_id = ""
	_set_phase(Phase.IDLE)

## Sets both fixed 30-card decks after the draft. Phase becomes EVENT_SELECT.
func set_decks(deck_ids_per_player: Array) -> bool:
	if deck_ids_per_player.size() != PLAYER_COUNT:
		push_error("MatchManager: expected %d decks, got %d" % [PLAYER_COUNT, deck_ids_per_player.size()])
		return false
	var decks: Array = []
	for i in PLAYER_COUNT:
		var ids: Array = deck_ids_per_player[i]
		if ids.size() != CardDB.DECK_SIZE:
			push_error("MatchManager: deck %d has %d cards, expected %d" % [i, ids.size(), CardDB.DECK_SIZE])
			return false
		var deck := DeckManager.build_master_deck(ids)
		if deck.size() != CardDB.DECK_SIZE:
			return false
		decks.append(deck)
	master_decks = decks
	_set_phase(Phase.EVENT_SELECT)
	return true

func set_first_starter(index: int) -> void:
	first_starter = clampi(index, 0, PLAYER_COUNT - 1)

func roll_first_starter() -> int:
	first_starter = rng.randi_range(0, PLAYER_COUNT - 1)
	return first_starter

## Starting order alternates every round (GDD section 2).
func starting_player_for_round(round_num: int) -> int:
	return (first_starter + round_num - 1) % PLAYER_COUNT

func can_start_next_round() -> bool:
	return phase == Phase.ROUND_END and round_number < MAX_ROUNDS

## Starts the next round: resets HP, hand and piles, keeps the fixed decks.
func begin_round() -> bool:
	if master_decks.size() != PLAYER_COUNT:
		push_error("MatchManager: decks are not set")
		return false
	if phase != Phase.EVENT_SELECT and phase != Phase.ROUND_END:
		return false
	if round_number >= MAX_ROUNDS:
		return false
	round_number += 1
	starting_player_index = starting_player_for_round(round_number)
	turn_counts = [0, 0]
	sudden_death = false
	sudden_death_turns = 0
	round_active = true
	last_round_winner_id = ""
	last_round_reason = RoundEndReason.NONE
	for i in PLAYER_COUNT:
		DeckManager.start_round(players[i], master_decks[i], rng)
	_set_phase(Phase.ROUND_START)
	var logger := _get_logger()
	if logger != null:
		logger.begin_round(round_number)
	_log(
		"turn_order",
		"%s راند %d را شروع می‌کند" % [players[starting_player_index].display_name, round_number],
		players[starting_player_index].player_id,
		false,
		{"starting_player": starting_player_index}
	)
	_set_phase(Phase.BATTLE)
	round_started.emit(round_number, starting_player_index)
	return true

func start_next_round() -> bool:
	if not can_start_next_round():
		return false
	return begin_round()

## Called by TurnManager at Turn End for the player who just finished their turn.
## Applies pressure damage and checks the turn limit.
## Returns true when the round ended or Sudden Death started.
func complete_turn(player_index: int) -> bool:
	if not round_active or phase != Phase.BATTLE:
		return false
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return false
	turn_counts[player_index] += 1
	var completed := turn_counts[player_index]
	if sudden_death:
		sudden_death_turns += 1
		var exhaustion := sudden_death_damage_for(sudden_death_turns)
		if exhaustion > 0:
			var sd_loss := players[player_index].take_damage(exhaustion)
			_log(
				"pressure",
				"فرسایش مرحله ناگهانی: %s %d آسیب گرفت" % [players[player_index].display_name, sd_loss],
				"system",
				false,
				{"player": player_index, "damage": sd_loss, "sudden_death": true}
			)
			if _finish_if_defeated(RoundEndReason.HP_ZERO):
				return true
		return false
	if completed > PRESSURE_AFTER_TURN:
		var damage := pressure_damage_for(completed)
		var loss := players[player_index].take_damage(damage)
		_log(
			"pressure",
			"فشار محیطی: %s %d آسیب گرفت" % [players[player_index].display_name, loss],
			"system",
			false,
			{"player": player_index, "damage": loss}
		)
		if _finish_if_defeated(RoundEndReason.HP_ZERO):
			return true
	if _both_reached_turn_limit():
		_resolve_time_limit()
		return true
	return false

static func pressure_damage_for(turn_number: int) -> int:
	return maxi(0, turn_number - PRESSURE_AFTER_TURN)

static func sudden_death_damage_for(turn_number: int) -> int:
	return maxi(0, turn_number - SUDDEN_DEATH_GRACE_TURNS)

func is_pressure_active_for(player_index: int) -> bool:
	return turn_counts[player_index] >= PRESSURE_AFTER_TURN

func is_sudden_death() -> bool:
	return sudden_death

## Ends the round when a player's HP reached zero. Returns true when the round ended.
func check_round_end() -> bool:
	if not round_active:
		return false
	var p0_down := players[0].is_defeated()
	var p1_down := players[1].is_defeated()
	if not p0_down and not p1_down:
		return false
	if p0_down and p1_down:
		# Double KO: the round goes to the player who did not start it.
		finish_round(1 - starting_player_index, RoundEndReason.HP_ZERO)
	else:
		finish_round(1 if p0_down else 0, RoundEndReason.HP_ZERO)
	return true

## Successful conditional execution (GDD section 6). Ends the round.
func on_execution(executor_index: int) -> bool:
	if not round_active or phase != Phase.BATTLE:
		return false
	if executor_index < 0 or executor_index >= PLAYER_COUNT:
		return false
	var target_index := 1 - executor_index
	if not players[target_index].is_vulnerable():
		return false
	players[target_index].hp = 0
	return finish_round(executor_index, RoundEndReason.EXECUTION)

func surrender(player_index: int) -> bool:
	if not round_active or player_index < 0 or player_index >= PLAYER_COUNT:
		return false
	return finish_round(1 - player_index, RoundEndReason.SURRENDER)

## Ends the current round and updates rounds won. Declares the match winner at 2 wins.
func finish_round(winner_index: int, reason: RoundEndReason) -> bool:
	if not round_active or winner_index < 0 or winner_index >= PLAYER_COUNT:
		return false
	round_active = false
	var winner := players[winner_index]
	winner.rounds_won += 1
	last_round_winner_id = winner.player_id
	last_round_reason = reason
	_log(
		"round_end",
		"راند %d: %s برنده شد (%s)" % [round_number, winner.display_name, ROUND_END_LABELS.get(reason, "")],
		winner.player_id,
		false,
		{"winner": winner.player_id, "reason": reason}
	)
	round_ended.emit(round_number, winner.player_id, reason)
	if winner.rounds_won >= ROUNDS_TO_WIN:
		match_winner_id = winner.player_id
		_set_phase(Phase.MATCH_END)
		_log("match_end", "برنده مسابقه: %s" % winner.display_name, winner.player_id, false, {"winner": winner.player_id})
		match_ended.emit(match_winner_id)
	else:
		_set_phase(Phase.ROUND_END)
	return true

func _finish_if_defeated(reason: RoundEndReason) -> bool:
	if not round_active:
		return false
	return check_round_end()

func _both_reached_turn_limit() -> bool:
	return turn_counts[0] >= TURNS_PER_PLAYER_LIMIT and turn_counts[1] >= TURNS_PER_PLAYER_LIMIT

func _resolve_time_limit() -> void:
	var hp0 := players[0].hp
	var hp1 := players[1].hp
	if hp0 == hp1:
		_enter_sudden_death()
	elif hp0 > hp1:
		finish_round(0, RoundEndReason.TIME_LIMIT)
	else:
		finish_round(1, RoundEndReason.TIME_LIMIT)

func _enter_sudden_death() -> void:
	sudden_death = true
	sudden_death_turns = 0
	for player in players:
		player.healing_enabled = false
	_log("sudden_death", "تساوی! مرحله Sudden Death شروع شد؛ بازیابی جان غیرفعال است.", "system")

func _get_logger() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("BattleLogManager")

func _log(event_type: String, text: String, actor: String = "system", hidden: bool = false, data: Dictionary = {}) -> void:
	var logger := _get_logger()
	if logger != null:
		logger.log_event(event_type, text, actor, hidden, data)

func _set_phase(new_phase: Phase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	phase_changed.emit(phase)
