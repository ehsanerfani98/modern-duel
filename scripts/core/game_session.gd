class_name GameSession
extends RefCounted
## Small hand-off store between screens (mode + draft result -> battle screen).

enum Mode { LOCAL, VS_AI }

static var decks: Array = []
static var mode: Mode = Mode.LOCAL
static var ai_player_index: int = 1
## Final screen hand-off, filled by BattleScreen when a match ends.
static var match_result: Dictionary = {}
## Optional deterministic seeds for tests/replays (-1 = random).
static var match_seed: int = -1
static var draft_seed: int = -1

static func set_decks_from_draft(deck_ids_per_player: Array) -> void:
	decks = deck_ids_per_player.duplicate(true)

static func has_decks() -> bool:
	if decks.size() != 2:
		return false
	return decks[0].size() == CardDB.DECK_SIZE and decks[1].size() == CardDB.DECK_SIZE

## Chooses local two-player mode or one human against a SimpleAI opponent.
static func set_ai_mode(enabled: bool, ai_index: int = 1) -> void:
	mode = Mode.VS_AI if enabled else Mode.LOCAL
	ai_player_index = clampi(ai_index, 0, MatchManager.PLAYER_COUNT - 1)

static func is_ai_mode() -> bool:
	return mode == Mode.VS_AI

static func is_vs_ai() -> bool:
	return is_ai_mode()

## The human is the non-AI seat (seat 0 by default).
static func human_player_index() -> int:
	if not is_ai_mode():
		return 0
	return 1 - ai_player_index

static func is_ai_player(player_index: int) -> bool:
	return is_ai_mode() and player_index == ai_player_index

static func set_match_result(result: Dictionary) -> void:
	match_result = result.duplicate(true)

static func has_match_result() -> bool:
	return not match_result.is_empty()

static func clear_match_result() -> void:
	match_result = {}

## Starts a fresh match while keeping the chosen local / versus-AI mode.
## The next draft builds new decks and the end screen state is discarded.
static func reset_for_new_match() -> void:
	decks = []
	match_result = {}
	match_seed = -1
	draft_seed = -1

static func clear() -> void:
	reset_for_new_match()
	mode = Mode.LOCAL
	ai_player_index = 1
