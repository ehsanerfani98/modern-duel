extends SceneTree
## Phase 3 check: DraftManager and DraftScreen.
## Run: godot --headless --path . --script tests/test_phase3_draft.gd

var _failures := 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	_test_pool_and_start()
	_test_copy_limit_guard()
	_test_full_draft()
	_test_determinism_and_validation()
	await _test_ui_smoke()
	print("PHASE3 CHECK: ", "PASS" if _failures == 0 else "FAIL(%d)" % _failures)
	quit(0 if _failures == 0 else 1)

func _test_pool_and_start() -> void:
	var ids := DraftManager.default_pool_ids()
	_check(ids.size() == 60, "default pool should have 60 cards, got %d" % ids.size())
	var counts := {}
	for id in ids:
		counts[id] = int(counts.get(id, 0)) + 1
	for card in CardDB.all():
		_check(int(counts.get(card.id, 0)) == card.max_copies, "pool copies of %s should be %d" % [card.id, card.max_copies])

	var dm := DraftManager.new()
	var offers: Array = []
	dm.offer_ready.connect(func(player: int, offer: Array[CardData]) -> void: offers.append([player, offer]))
	dm.start(10, 0)
	_check(dm.active_player == 0, "first picker is player 0")
	_check(dm.pool_remaining() == 60, "pool starts with 60 cards")
	_check(dm.remaining_picks() == 60, "60 picks expected")
	_check(dm.get_offer().size() == DraftManager.DEFAULT_OFFER_SIZE, "first offer shows 4 cards")
	_check(offers.size() == 1 and offers[0][0] == 0, "offer_ready emitted for player 0")
	_check(dm.get_deck_ids(0).is_empty() and dm.get_deck_ids(1).is_empty(), "decks start empty")
	_check(not dm.can_pick("no_such_card"), "unknown card cannot be picked")
	var seen := {}
	for card in dm.get_offer():
		_test_unique(seen, card.id)
		_check(CardDB.has_id(card.id), "offer card exists in CardDB")

	var dm1 := DraftManager.new()
	dm1.start(10, 1)
	_check(dm1.active_player == 1, "first picker can be player 1")

func _test_unique(seen: Dictionary, card_id: String) -> void:
	_check(not seen.has(card_id), "offer should not repeat card id: %s" % card_id)
	seen[card_id] = true

func _test_copy_limit_guard() -> void:
	var dm := DraftManager.new()
	dm.start(5)
	var player := dm.active_player
	dm.decks[player] = ["execution"] # max_copies is 1
	dm.pool["execution"] = 1
	dm.current_offer.assign([CardDB.get_by_id("execution")])
	_check(not dm.can_pick("execution"), "can_pick respects max copies")
	_check(not dm.pick("execution"), "pick rejects a card beyond max copies")
	_check(dm.deck_size(player) == 1 and int(dm.pool["execution"]) == 1, "rejected pick changes nothing")

	dm.pool["standard_shot"] = 0
	dm.current_offer.assign([CardDB.get_by_id("standard_shot")])
	_check(not dm.can_pick("standard_shot"), "can_pick rejects an empty pool entry")
	dm.pool["standard_shot"] = 1
	dm.current_offer.assign([CardDB.get_by_id("standard_shot")])
	_check(dm.pick("standard_shot"), "valid injected pick is accepted")
	_check(dm.deck_size(player) == 2 and int(dm.pool["standard_shot"]) == 0, "pick updates deck and pool")

func _test_full_draft() -> void:
	var dm := DraftManager.new()
	var offers: Array = []
	var picked_events: Array = []
	var finished_events: Array = []
	dm.offer_ready.connect(func(player: int, offer: Array[CardData]) -> void:
		offers.append([player, offer.size(), offer.map(func(c: CardData) -> String: return c.id)]))
	dm.card_picked.connect(func(player: int, card_id: String, size: int) -> void:
		picked_events.append([player, card_id, size]))
	dm.draft_finished.connect(func(decks: Array) -> void: finished_events.append(decks.size()))
	dm.start(123, 0)

	# Cards outside the offer are rejected.
	var outside_id := ""
	for card in CardDB.all():
		if not dm.is_in_offer(card.id):
			outside_id = card.id
			break
	_check(outside_id != "" and not dm.pick(outside_id), "card outside the offer is rejected")
	_check(dm.pick_number == 0 and dm.deck_size(0) == 0, "rejected pick changes nothing")

	var guard := 0
	while not dm.finished and guard < 100:
		guard += 1
		var player := dm.active_player
		var offer := dm.get_offer()
		_check(offer.size() >= 1 and offer.size() <= DraftManager.DEFAULT_OFFER_SIZE, "offer size in range")
		_check(dm.deck_size(player) < DraftManager.DECK_SIZE, "no pick is offered to a full deck")
		var seen := {}
		for card in offer:
			_test_unique(seen, card.id)
			_check(int(dm.pool.get(card.id, 0)) > 0, "offered card is still in the pool")
		_check(dm.pick(offer[0].id), "valid pick accepted at pick %d" % dm.pick_number)

	_check(dm.finished, "draft finishes")
	_check(dm.pick_number == 60, "60 picks total, got %d" % dm.pick_number)
	_check(dm.deck_size(0) == 30 and dm.deck_size(1) == 30, "each deck has 30 cards")
	_check(dm.pool_remaining() == 0, "pool is empty at the end")
	_check(dm.validate_result().is_empty(), "draft result is valid: %s" % str(dm.validate_result()))
	_check(finished_events == [2], "draft_finished emitted once")
	_check(picked_events.size() == 60, "card_picked emitted 60 times")
	_check(offers.size() == 60, "one offer per pick")
	_check(offers[0][1] == 4, "first offer has 4 cards")
	_check(offers[offers.size() - 1][1] == 1, "last offer has 1 card")
	_check(dm.get_offer().is_empty(), "no offer after the draft ends")

	var alternate_ok := true
	for i in picked_events.size():
		if picked_events[i][0] != i % 2:
			alternate_ok = false
		if picked_events[i][2] != (i / 2) + 1:
			alternate_ok = false
	_check(alternate_ok, "picks alternate players and deck sizes grow 1..30")

	for player_index in 2:
		var counts := {}
		for id in dm.get_deck_ids(player_index):
			var card := CardDB.get_by_id(str(id))
			_check(card != null, "deck card exists")
			if card != null:
				counts[id] = int(counts.get(id, 0)) + 1
				_check(int(counts[id]) <= card.max_copies, "%s copy limit respected for player %d" % [str(id), player_index])
	_check(not dm.pick("standard_shot"), "no picks after the draft ends")

func _test_determinism_and_validation() -> void:
	var a := DraftManager.new()
	var b := DraftManager.new()
	a.start(77, 1)
	b.start(77, 1)
	_check(a.active_player == 1, "first picker is player 1")
	_check(a.get_offer().map(func(c: CardData) -> String: return c.id) == b.get_offer().map(func(c: CardData) -> String: return c.id), "same seed gives the same first offer")
	for i in 60:
		if a.finished:
			break
		a.pick(a.get_offer()[0].id)
		b.pick(b.get_offer()[0].id)
	_check(a.finished and b.finished, "both drafts finish")
	_check(a.get_deck_ids(0) == b.get_deck_ids(0) and a.get_deck_ids(1) == b.get_deck_ids(1), "same seed gives the same decks")

	var bad := DraftManager.new()
	bad.start(1)
	_check(not bad.validate_result().is_empty(), "unfinished draft is invalid")
	bad.finished = true
	_check(not bad.validate_result().is_empty(), "empty decks are invalid")

	var bad_decks: Array = a.decks.duplicate(true)
	bad_decks[0].pop_back()
	bad.decks = bad_decks
	_check(not bad.validate_result().is_empty(), "deck with 29 cards is invalid")

	bad_decks = a.decks.duplicate(true)
	for i in 4:
		bad_decks[0].append("standard_shot")
	bad.decks = bad_decks
	var errors := bad.validate_result()
	_check(errors.size() > 0, "too many copies is invalid")

func _test_ui_smoke() -> void:
	var packed: PackedScene = load("res://scenes/ui/DraftScreen.tscn")
	_check(packed != null, "DraftScreen.tscn should load")
	if packed == null:
		return
	var screen: Control = packed.instantiate()
	screen.theme = UiTheme.build()
	root.add_child(screen)
	await process_frame
	var grid = screen.get_node_or_null("%OfferGrid")
	_check(grid != null, "offer grid exists")
	if grid == null:
		screen.queue_free()
		return
	var draft: DraftManager = screen.draft
	_check(draft != null and draft.get_offer().size() == 4, "screen starts a draft with 4 cards")
	_check(grid.get_child_count() == 4, "grid shows 4 card views")
	var first = grid.get_child(0)
	_check(first is CardView and first.card_id == draft.get_offer()[0].id, "card view shows the offered card")
	var turn_label: Label = screen.get_node("%TurnLabel")
	_check("بازیکن ۱" in turn_label.text, "turn label shows player 1")
	first.card_clicked.emit(first.card_id)
	await process_frame
	_check(draft.pick_number == 1 and draft.deck_size(0) == 1, "clicking a card view picks the card")
	_check(grid.get_child_count() == draft.get_offer().size(), "grid refreshes to the new offer")
	var progress: ProgressBar = screen.get_node("%ProgressBar")
	_check(int(progress.value) == draft.deck_size(draft.active_player), "progress bar follows the active deck size")
	_check("بازیکن ۲" in turn_label.text, "turn label switches to player 2")
	grid.get_child(0).card_clicked.emit(grid.get_child(0).card_id)
	await process_frame
	_check(draft.deck_size(1) == 1 and int(progress.value) == 1, "player 2 pick updates the progress bar")
	_check("بازیکن ۱" in turn_label.text, "turn label switches back to player 1")
	screen.queue_free()
	await process_frame
