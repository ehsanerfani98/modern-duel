class_name DraftManager
extends RefCounted
## Shared-pool draft (GDD section 3).
## Two players pick cards in turn from one shared pool until both have 30 cards.
## Each pick shows an offer of several cards; the copy limit is enforced per card.

const PLAYER_COUNT := 2
const DECK_SIZE := CardDB.DECK_SIZE
const DEFAULT_OFFER_SIZE := 4

signal offer_ready(player_index: int, offer: Array[CardData])
signal card_picked(player_index: int, card_id: String, deck_size: int)
signal draft_finished(decks: Array)

var rng := RandomNumberGenerator.new()
## Shared pool: card_id -> remaining copies.
var pool: Dictionary = {}
## decks[player_index] = Array of card ids in pick order.
var decks: Array = [[], []]
var current_offer: Array[CardData] = []
var active_player := 0
var first_picker := 0
var offer_size := DEFAULT_OFFER_SIZE
var pick_number := 0
var total_picks := DECK_SIZE * PLAYER_COUNT
var finished := false

static func default_pool_ids() -> Array:
	var ids: Array = []
	for card in CardDB.all():
		for i in card.max_copies:
			ids.append(card.id)
	return ids

func start(seed_value: int = -1, first_picker_index: int = 0, pool_ids: Array = []) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	pool.clear()
	var ids: Array = pool_ids if not pool_ids.is_empty() else default_pool_ids()
	for raw_id in ids:
		var card_id := str(raw_id)
		if not CardDB.has_id(card_id):
			push_error("DraftManager: unknown card id '%s'" % card_id)
			continue
		pool[card_id] = int(pool.get(card_id, 0)) + 1
	decks = [[], []]
	current_offer.clear()
	active_player = clampi(first_picker_index, 0, PLAYER_COUNT - 1)
	first_picker = active_player
	pick_number = 0
	total_picks = mini(pool_remaining(), DECK_SIZE * PLAYER_COUNT)
	finished = false
	_make_offer()

func get_offer() -> Array[CardData]:
	var copy: Array[CardData] = []
	copy.assign(current_offer)
	return copy

func get_deck_ids(player_index: int) -> Array:
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return []
	return decks[player_index].duplicate()

func deck_size(player_index: int) -> int:
	if player_index < 0 or player_index >= PLAYER_COUNT:
		return 0
	return decks[player_index].size()

func pool_remaining() -> int:
	var total := 0
	for card_id in pool:
		total += int(pool[card_id])
	return total

func remaining_picks() -> int:
	return maxi(0, total_picks - pick_number)

func is_in_offer(card_id: String) -> bool:
	for card in current_offer:
		if card.id == card_id:
			return true
	return false

## A card can be picked when it is in the pool, in the offer of the turn,
## and the active player has not reached the copy limit for it.
func can_pick(card_id: String) -> bool:
	if finished:
		return false
	if int(pool.get(card_id, 0)) <= 0:
		return false
	if deck_size(active_player) >= DECK_SIZE:
		return false
	var card := CardDB.get_by_id(card_id)
	if card == null:
		return false
	return _count_in_deck(active_player, card_id) < card.max_copies

## Picks one card from the current offer for the active player.
func pick(card_id: String) -> bool:
	if not is_in_offer(card_id) or not can_pick(card_id):
		return false
	decks[active_player].append(card_id)
	pool[card_id] = int(pool[card_id]) - 1
	pick_number += 1
	var size: int = decks[active_player].size()
	card_picked.emit(active_player, card_id, size)
	if _is_complete():
		finished = true
		current_offer.clear()
		draft_finished.emit(decks.duplicate(true))
		return true
	active_player = (active_player + 1) % PLAYER_COUNT
	_make_offer()
	return true

## Checks the final decks: 30 cards each, known cards, copy limits obeyed.
func validate_result() -> PackedStringArray:
	var errors := PackedStringArray()
	if not finished:
		errors.append("draft is not finished")
	for player_index in PLAYER_COUNT:
		var ids: Array = decks[player_index]
		if ids.size() != DECK_SIZE:
			errors.append("player %d has %d cards, expected %d" % [player_index, ids.size(), DECK_SIZE])
		var counts := {}
		for raw_id in ids:
			var card_id := str(raw_id)
			var card := CardDB.get_by_id(card_id)
			if card == null:
				errors.append("player %d has unknown card '%s'" % [player_index, card_id])
				continue
			counts[card_id] = int(counts.get(card_id, 0)) + 1
			if int(counts[card_id]) > card.max_copies:
				errors.append("player %d has %d copies of '%s' (max %d)" % [player_index, counts[card_id], card_id, card.max_copies])
	return errors

func _count_in_deck(player_index: int, card_id: String) -> int:
	var count := 0
	for id in decks[player_index]:
		if str(id) == card_id:
			count += 1
	return count

func _is_complete() -> bool:
	if pick_number >= total_picks:
		return true
	for player_index in PLAYER_COUNT:
		if deck_size(player_index) < DECK_SIZE:
			return false
	return true

func _make_offer() -> void:
	current_offer.clear()
	var candidates: Array = []
	for card_id in pool:
		if int(pool[card_id]) > 0 and can_pick(str(card_id)):
			candidates.append(str(card_id))
	candidates.sort()
	_shuffle_candidates(candidates)
	var count: int = mini(offer_size, candidates.size())
	for i in count:
		current_offer.append(CardDB.get_by_id(candidates[i]))
	offer_ready.emit(active_player, get_offer())

func _shuffle_candidates(candidates: Array) -> void:
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = temp
