class_name DeckManager
extends RefCounted
## Draw pile, hand and discard pile handling (GDD sections 2, 3, 4).

## Builds the fixed match deck from card ids. Unknown ids are skipped with an error.
static func build_master_deck(card_ids: Array) -> Array[CardData]:
	var deck: Array[CardData] = []
	for raw_id in card_ids:
		var card := CardDB.get_by_id(str(raw_id))
		if card == null:
			push_error("DeckManager: unknown card id '%s'" % str(raw_id))
			continue
		deck.append(card)
	return deck

static func shuffle_pile(pile: Array[CardData], rng: RandomNumberGenerator) -> void:
	for i in range(pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp: CardData = pile[i]
		pile[i] = pile[j]
		pile[j] = temp

## Resets a player for a new round, shuffles the fixed deck and draws the opening hand.
static func start_round(player: PlayerState, master_deck: Array[CardData], rng: RandomNumberGenerator, opening_hand: int = PlayerState.OPENING_HAND) -> void:
	player.reset_for_round()
	player.deck_pile.assign(master_deck)
	shuffle_pile(player.deck_pile, rng)
	draw_cards(player, opening_hand, rng)

## Draws one card. Returns null when the hand is full or no card is available.
static func draw_card(player: PlayerState, rng: RandomNumberGenerator) -> CardData:
	if player.is_hand_full():
		return null
	if player.deck_pile.is_empty():
		if player.discard_pile.is_empty():
			return null
		_reshuffle_discard(player, rng)
	var card: CardData = player.deck_pile.pop_front()
	if card == null:
		return null
	if not player.add_to_hand(card):
		player.deck_pile.push_front(card)
		return null
	return card

static func draw_cards(player: PlayerState, count: int, rng: RandomNumberGenerator) -> Array[CardData]:
	var drawn: Array[CardData] = []
	for i in count:
		var card := draw_card(player, rng)
		if card == null:
			break
		drawn.append(card)
	return drawn

## Moves a card from hand to the discard pile (played or discarded).
static func discard_from_hand(player: PlayerState, card: CardData) -> bool:
	if not player.remove_from_hand(card):
		return false
	player.discard_pile.append(card)
	return true

## Discards one random card from hand. Returns it, or null when the hand is empty.
static func discard_random(player: PlayerState, rng: RandomNumberGenerator) -> CardData:
	if player.hand.is_empty():
		return null
	var index := rng.randi_range(0, player.hand.size() - 1)
	var card: CardData = player.hand[index]
	player.hand.remove_at(index)
	player.discard_pile.append(card)
	return card

static func _reshuffle_discard(player: PlayerState, rng: RandomNumberGenerator) -> void:
	player.deck_pile.assign(player.discard_pile)
	player.discard_pile.clear()
	shuffle_pile(player.deck_pile, rng)
