class_name PlayerState
extends RefCounted
## State of one player (GDD sections 5, 7, 8, 12).
## Secret data (hand cards, ammo, draw pile order) is kept out of the public view.

const MAX_HP := 20
const BASE_ENERGY := 3
const HAND_LIMIT := 8
const OPENING_HAND := 5
const MAGAZINE_CAPACITY := 3

enum WeaponState { HEALTHY, DAMAGED, TAMPERED }

var player_id := ""
var display_name := ""
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var energy: int = 0
var max_energy: int = BASE_ENERGY
var hand: Array[CardData] = []
var deck_pile: Array[CardData] = []
var discard_pile: Array[CardData] = []
## Ammo is hidden information: only the weapon owner can see it.
var ammo: int = MAGAZINE_CAPACITY
var magazine_capacity: int = MAGAZINE_CAPACITY
var weapon_state: WeaponState = WeaponState.HEALTHY
## Active jam-chance modifiers: {"delta": float, "turns": int}.
var jam_modifiers: Array[Dictionary] = []
## Number of weapon jams in the current round.
var jam_count: int = 0
## Damage removed from this player's next attack (e.g. by Deception).
var next_attack_penalty: int = 0
## Active status effects: status_id -> remaining turns.
var statuses: Dictionary = {}
## Visible installed equipment names.
var equipment: Array[String] = []
var shield: int = 0
var reactions_left_this_turn: int = 1
var healing_enabled := true
var rounds_won: int = 0

func _init(id: String = "", name_text: String = "") -> void:
	player_id = id
	display_name = name_text

func reset_for_round() -> void:
	hp = max_hp
	energy = 0
	hand.clear()
	deck_pile.clear()
	discard_pile.clear()
	ammo = magazine_capacity
	weapon_state = WeaponState.HEALTHY
	jam_modifiers.clear()
	jam_count = 0
	next_attack_penalty = 0
	statuses.clear()
	equipment.clear()
	shield = 0
	reactions_left_this_turn = 1
	healing_enabled = true

func can_afford(cost: int) -> bool:
	return cost >= 0 and energy >= cost

func spend_energy(amount: int) -> bool:
	if amount < 0 or energy < amount:
		return false
	energy -= amount
	return true

## Turn Start: energy goes back to the base value. Stored energy does not carry over.
func refill_energy() -> void:
	energy = max_energy

func gain_energy(amount: int) -> void:
	if amount > 0:
		energy += amount

func is_hand_full() -> bool:
	return hand.size() >= HAND_LIMIT

func add_to_hand(card: CardData) -> bool:
	if card == null or is_hand_full():
		return false
	hand.append(card)
	return true

func has_card_in_hand(card: CardData) -> bool:
	return hand.has(card)

func remove_from_hand(card: CardData) -> bool:
	var index := hand.find(card)
	if index == -1:
		return false
	hand.remove_at(index)
	return true

## Returns the health actually lost. Shield absorbs damage first.
func take_damage(amount: int) -> int:
	if amount <= 0:
		return 0
	var remaining := amount
	if shield > 0:
		var absorbed: int = mini(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
	var loss: int = mini(hp, remaining)
	hp -= loss
	return loss

## Returns the health actually restored. Disabled in Sudden Death.
func heal(amount: int) -> int:
	if not healing_enabled or amount <= 0:
		return 0
	var before := hp
	hp = mini(max_hp, hp + amount)
	return hp - before

func is_defeated() -> bool:
	return hp <= 0

## Stores the longest remaining duration when the status is applied again.
func add_status(status_id: String, turns: int) -> void:
	if turns <= 0:
		return
	statuses[status_id] = maxi(int(statuses.get(status_id, 0)), turns)

func has_status(status_id: String) -> bool:
	return statuses.has(status_id)

func status_turns(status_id: String) -> int:
	return int(statuses.get(status_id, 0))

func remove_status(status_id: String) -> void:
	statuses.erase(status_id)

## A vulnerable target can be hit by the conditional execution attack.
func is_vulnerable() -> bool:
	return has_status("marked") or has_status("exposed")

func reset_reactions() -> void:
	reactions_left_this_turn = 1

func can_react() -> bool:
	return reactions_left_this_turn > 0 and not has_status("stunned")

## Data visible to the opponent and the UI. No hand cards and no ammo.
func get_public_view() -> Dictionary:
	return {
		"player_id": player_id,
		"display_name": display_name,
		"hp": hp,
		"max_hp": max_hp,
		"energy": energy,
		"max_energy": max_energy,
		"hand_count": hand.size(),
		"deck_count": deck_pile.size(),
		"discard_count": discard_pile.size(),
		"shield": shield,
		"weapon_state": weapon_state,
		"statuses": statuses.duplicate(),
		"equipment": equipment.duplicate(),
		"rounds_won": rounds_won,
	}

## Full data for the owner's UI only.
func get_owner_view() -> Dictionary:
	var view := get_public_view()
	view["ammo"] = ammo
	view["hand"] = hand.map(func(card: CardData) -> String: return card.id)
	return view
