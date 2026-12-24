extends Control
## Draft screen (GDD section 3): two local players build 30-card decks in turn,
## or a human picks against a SimpleAI that drafts its own deck automatically.

signal navigate_requested(screen: String)

const CARD_VIEW_SCENE := preload("res://scenes/ui/CardView.tscn")

var draft := DraftManager.new()
var _ai: SimpleAI = null
## Short pause so the human can see the AI's pick before the next offer appears.
var ai_pick_delay := 0.22
var _ai_pick_token := 0
var _offer_views: Array[CardView] = []

@onready var _turn_label: Label = %TurnLabel
@onready var _progress_bar: ProgressBar = %ProgressBar
@onready var _progress_label: Label = %ProgressLabel
@onready var _counts_label: Label = %CountsLabel
@onready var _offer_grid: GridContainer = %OfferGrid
@onready var _hint_label: Label = %HintLabel
@onready var _next_button: Button = %NextButton
@onready var _back_button: Button = %BackButton

func _ready() -> void:
	_back_button.pressed.connect(func() -> void: navigate_requested.emit("menu"))
	_next_button.pressed.connect(func() -> void: navigate_requested.emit("battle"))
	if GameSession.is_ai_mode():
		_ai = SimpleAI.new(GameSession.ai_player_index)
	draft.offer_ready.connect(_on_offer_ready)
	draft.card_picked.connect(_on_card_picked)
	draft.draft_finished.connect(_on_draft_finished)
	draft.start(GameSession.draft_seed)

func _on_offer_ready(player_index: int, offer: Array[CardData]) -> void:
	_ai_pick_token += 1
	_clear_offer()
	for card in offer:
		var view: CardView = CARD_VIEW_SCENE.instantiate()
		_offer_grid.add_child(view)
		view.present(card.to_view_info())
		view.card_clicked.connect(_on_card_clicked)
		_offer_views.append(view)
	_refresh_status(player_index)
	_next_button.visible = false
	if _is_ai_turn(player_index):
		_offer_grid.modulate = Color(1, 1, 1, 0.55)
		_hint_label.text = "هوش مصنوعی در حال انتخاب کارت است..."
		_schedule_ai_pick()
	else:
		_offer_grid.modulate = Color.WHITE
		_hint_label.text = "روی یک کارت بزن تا وارد دسته شود."

func _on_card_clicked(card_id: String) -> void:
	if _is_ai_turn(draft.active_player):
		return
	draft.pick(card_id)

func _on_card_picked(player_index: int, card_id: String, _deck_size: int) -> void:
	var card := CardDB.get_by_id(card_id)
	if card != null:
		_log("draft_pick", "Draft: %s کارت «%s» را انتخاب کرد" % [_player_name(player_index), card.name], "player_%d" % player_index, {"card": card_id})

func _on_draft_finished(decks: Array) -> void:
	_ai_pick_token += 1
	GameSession.set_decks_from_draft(decks)
	_clear_offer()
	_turn_label.text = "Draft تمام شد!"
	_progress_bar.value = DraftManager.DECK_SIZE
	_progress_label.text = "%s از %s" % [UiTheme.fa_number(DraftManager.DECK_SIZE), UiTheme.fa_number(DraftManager.DECK_SIZE)]
	_counts_label.text = "دسته بازیکن ۱: %s کارت  •  دسته بازیکن ۲: %s کارت" % [UiTheme.fa_number(draft.deck_size(0)), UiTheme.fa_number(draft.deck_size(1))]
	if GameSession.is_ai_mode():
		_counts_label.text = "دسته تو: %s کارت  •  دسته هوش مصنوعی: %s کارت" % [UiTheme.fa_number(draft.deck_size(GameSession.human_player_index())), UiTheme.fa_number(draft.deck_size(GameSession.ai_player_index))]
	_offer_grid.modulate = Color.WHITE
	_hint_label.text = "هر دو دسته ۳۰ کارتی آماده است."
	_next_button.visible = true

func _refresh_status(player_index: int) -> void:
	var count := draft.deck_size(player_index)
	_turn_label.text = "نوبت %s — انتخاب کارت" % _player_name(player_index)
	_progress_bar.max_value = DraftManager.DECK_SIZE
	_progress_bar.value = count
	_progress_label.text = "%s از %s" % [UiTheme.fa_number(count), UiTheme.fa_number(DraftManager.DECK_SIZE)]
	if GameSession.is_ai_mode():
		_counts_label.text = "تو: %s کارت  •  هوش مصنوعی: %s کارت" % [UiTheme.fa_number(draft.deck_size(GameSession.human_player_index())), UiTheme.fa_number(draft.deck_size(GameSession.ai_player_index))]
	else:
		_counts_label.text = "بازیکن ۱: %s کارت  •  بازیکن ۲: %s کارت" % [UiTheme.fa_number(draft.deck_size(0)), UiTheme.fa_number(draft.deck_size(1))]

func _is_ai_turn(player_index: int) -> bool:
	return _ai != null and GameSession.is_ai_player(player_index)

func _player_name(player_index: int) -> String:
	if _is_ai_turn(player_index):
		return "هوش مصنوعی"
	return "بازیکن %s" % UiTheme.fa_number(player_index + 1)

func _schedule_ai_pick() -> void:
	if _ai == null or draft.finished or not _is_ai_turn(draft.active_player):
		return
	_ai_pick_token += 1
	var token := _ai_pick_token
	var expected_pick := draft.pick_number
	if ai_pick_delay <= 0.0:
		_auto_pick_ai(token, expected_pick)
		return
	get_tree().create_timer(ai_pick_delay).timeout.connect(_auto_pick_ai.bind(token, expected_pick))

func _auto_pick_ai(token: int, expected_pick: int) -> void:
	if not is_inside_tree() or token != _ai_pick_token or draft.finished:
		return
	if draft.pick_number != expected_pick or not _is_ai_turn(draft.active_player):
		return
	if not _ai.auto_pick_draft(draft):
		# Never deadlock the draft if the AI somehow declines an offer.
		for card in draft.get_offer():
			if draft.pick(card.id):
				break

func _clear_offer() -> void:
	for view in _offer_views:
		_offer_grid.remove_child(view)
		view.queue_free()
	_offer_views.clear()

func _log(event_type: String, text: String, actor: String, data: Dictionary = {}) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger != null:
		logger.log_event(event_type, text, actor, false, data)
