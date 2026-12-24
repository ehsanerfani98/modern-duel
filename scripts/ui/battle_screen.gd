extends Control
## Battle screen (GDD sections 4 and 10): both HUDs, the environment event,
## the public battle log, the active player's hand, target selection, the
## reaction window, hidden information control and status/equipment display.
## Hidden information never reaches the UI: hands are shown only for the active
## player, ammo only for its owner, and only public log entries are displayed.
## In human-versus-AI mode the human is always the bottom HUD/facing player,
## the AI hand is never rendered, and SimpleAI drives its turns/reactions.

signal navigate_requested(screen: String)

const HAND_CARD_SCENE := preload("res://scenes/ui/HandCard.tscn")
const LOG_LIMIT := 60

var match_manager := MatchManager.new()
var turn_manager := TurnManager.new()
var combat_resolver := CombatResolver.new()
var reaction_manager := ReactionManager.new()
var event_manager := RandomEventManager.new()
var ai: SimpleAI = null
## Small pacing delay for visible AI plays (tests may set it to 0 for instant play).
var ai_action_delay := 0.35

var _hand_cards: Array[HandCard] = []
var _log_lines: Array[String] = []
var _pending_card_id := ""
var _reaction_overlay_open := false
var _ai_generation := 0
var _ai_acting := false

@onready var _round_label: Label = %RoundLabel
@onready var _turn_label: Label = %TurnLabel
@onready var _phase_label: Label = %PhaseLabel
@onready var _status_label: Label = %StatusLabel
@onready var _next_round_button: Button = %NextRoundButton
@onready var _end_turn_button: Button = %EndTurnButton
@onready var _back_button: Button = %BackButton
@onready var _surrender_button: Button = %SurrenderButton
@onready var _active_hud: PlayerHud = %ActiveHud
@onready var _opponent_hud: PlayerHud = %OpponentHud
@onready var _pressure_label: Label = %PressureLabel
@onready var _event_title: Label = %EventTitle
@onready var _event_text: Label = %EventText
@onready var _hand_title: Label = %HandTitle
@onready var _hand_row: HBoxContainer = %HandRow
@onready var _hand_scroll: ScrollContainer = %HandScroll
@onready var _log_scroll: ScrollContainer = %LogScroll
@onready var _log_list: VBoxContainer = %LogList
@onready var _reaction_overlay: Control = %ReactionOverlay
@onready var _reaction_title: Label = %ReactionTitle
@onready var _reaction_info: Label = %ReactionInfo
@onready var _reaction_timer: Label = %ReactionTimer
@onready var _reaction_buttons: VBoxContainer = %ReactionButtons
@onready var _pass_reaction_button: Button = %PassReactionButton
@onready var _target_overlay: Control = %TargetOverlay
@onready var _target_info: Label = %TargetInfo
@onready var _target_list: VBoxContainer = %TargetList
@onready var _cancel_target_button: Button = %CancelTargetButton
@onready var _intel_overlay: Control = %IntelOverlay
@onready var _intel_title: Label = %IntelTitle
@onready var _intel_text: Label = %IntelText
@onready var _close_intel_button: Button = %CloseIntelButton

func _ready() -> void:
	_back_button.pressed.connect(func() -> void: navigate_requested.emit("menu"))
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	_surrender_button.pressed.connect(_on_surrender_pressed)
	_next_round_button.pressed.connect(_on_next_round_pressed)
	_pass_reaction_button.pressed.connect(_on_pass_reaction_pressed)
	_cancel_target_button.pressed.connect(_close_target_panel)
	_close_intel_button.pressed.connect(func() -> void: _intel_overlay.visible = false)
	_end_turn_button.disabled = true
	_surrender_button.disabled = true
	GameSession.clear_match_result()
	_setup_log()
	match_manager.setup(GameSession.match_seed)
	if GameSession.is_ai_mode():
		ai = SimpleAI.new(GameSession.ai_player_index)
		match_manager.players[GameSession.ai_player_index].display_name = "هوش مصنوعی"
	if not match_manager.set_decks(_build_decks()):
		push_error("BattleScreen: could not set decks")
		return
	turn_manager.attach(match_manager)
	combat_resolver.attach(match_manager, turn_manager, event_manager)
	reaction_manager.attach(match_manager, turn_manager, combat_resolver)
	event_manager.attach(match_manager)
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.phase_changed.connect(_on_phase_changed)
	match_manager.round_started.connect(_on_round_started)
	match_manager.round_ended.connect(_on_round_ended)
	match_manager.match_ended.connect(_on_match_ended)
	combat_resolver.card_resolved.connect(_on_card_resolved)
	reaction_manager.window_opened.connect(_on_reaction_window_opened)
	reaction_manager.window_closed.connect(_on_reaction_window_closed)
	event_manager.event_started.connect(_on_event_started)
	if ai != null:
		ai.setup(GameSession.ai_player_index, match_manager, turn_manager, combat_resolver, reaction_manager, event_manager)
	match_manager.begin_round()

## Uses the draft result when available; otherwise a simple split of the card pool.
func _build_decks() -> Array:
	if GameSession.has_decks():
		return GameSession.decks
	var pool := DraftManager.default_pool_ids()
	return [pool.slice(0, CardDB.DECK_SIZE), pool.slice(CardDB.DECK_SIZE, CardDB.DECK_SIZE * 2)]

# ---------------- Round, turn and phase ----------------

func _on_round_started(round_number: int, _starting_player: int) -> void:
	_ai_generation += 1
	_round_label.text = "راند %s از %s" % [UiTheme.fa_number(round_number), UiTheme.fa_number(MatchManager.MAX_ROUNDS)]
	_next_round_button.visible = false
	_intel_overlay.visible = false
	_close_target_panel()
	_refresh_event()
	turn_manager.begin_first_turn()

func _on_turn_started(_player_index: int, turn_number: int) -> void:
	_turn_label.text = "نوبت %s" % UiTheme.fa_number(turn_number)
	var player := turn_manager.active_player()
	if ai != null and _player_index == ai.player_index:
		_set_status("نوبت هوش مصنوعی — در حال تصمیم‌گیری...")
	elif player != null:
		_set_status("نوبت %s — یک کارت کشید. روی کارت بزن تا بازی شود." % player.display_name)
	_refresh()

func _on_phase_changed(_phase: TurnManager.TurnPhase) -> void:
	_refresh_phase()
	_refresh_hand()
	_schedule_ai_step()

func _on_round_ended(round_number: int, winner_id: String, reason: MatchManager.RoundEndReason) -> void:
	_ai_generation += 1
	var winner_name := _player_name(winner_id)
	_set_status("راند %s تمام شد: %s برنده شد (%s)" % [
		UiTheme.fa_number(round_number), winner_name, MatchManager.ROUND_END_LABELS.get(reason, ""),
	])
	_end_turn_button.disabled = true
	_next_round_button.visible = round_number < MatchManager.MAX_ROUNDS and match_manager.match_winner_id == ""
	_refresh()

func _on_match_ended(winner_id: String) -> void:
	_ai_generation += 1
	_set_status("برنده مسابقه: %s" % _player_name(winner_id))
	_next_round_button.visible = false
	_end_turn_button.disabled = true
	_surrender_button.disabled = true
	_refresh()
	GameSession.set_match_result(_build_match_result(winner_id))
	call_deferred("_open_result_screen")

func _on_end_turn_pressed() -> void:
	if reaction_manager.is_window_open():
		return
	if ai != null and turn_manager.active_player_index != GameSession.human_player_index():
		return
	if turn_manager.phase == TurnManager.TurnPhase.MAIN:
		turn_manager.end_turn()
		_refresh()

func _on_next_round_pressed() -> void:
	_next_round_button.visible = false
	match_manager.start_next_round()

# ---------------- HUD, hand and event display ----------------

func _refresh() -> void:
	var active := turn_manager.active_player_index
	if ai != null:
		# Fixed human perspective: the bottom HUD is always the human owner.
		var human_index := GameSession.human_player_index()
		_active_hud.update_from_player(match_manager.players[human_index], true)
		_opponent_hud.update_from_player(match_manager.players[GameSession.ai_player_index], false)
	elif active >= 0 and active < match_manager.players.size():
		var opponent := 1 - active
		_active_hud.update_from_player(match_manager.players[active], true)
		_opponent_hud.update_from_player(match_manager.players[opponent], false)
	_refresh_phase()
	_refresh_event()
	_refresh_hand()

func _refresh_phase() -> void:
	_phase_label.text = "فاز: %s" % TurnManager.PHASE_LABELS.get(turn_manager.phase, "بی‌نوبت")
	_end_turn_button.disabled = turn_manager.phase != TurnManager.TurnPhase.MAIN or not match_manager.round_active or not _is_human_decision_turn()
	_refresh_time_limit_status()
	_refresh_surrender_button()

func _refresh_time_limit_status() -> void:
	var count_parts: Array[String] = []
	for i in mini(2, match_manager.players.size()):
		count_parts.append("%s: %s از %s نوبت" % [
			match_manager.players[i].display_name,
			UiTheme.fa_number(int(match_manager.turn_counts[i])),
			UiTheme.fa_number(MatchManager.TURNS_PER_PLAYER_LIMIT),
		])
	var counts_text := "محدودیت زمانی — " + " • ".join(count_parts)
	if match_manager.sudden_death:
		_pressure_label.text = "Sudden Death فعال است — بازیابی جان غیرفعال؛ اولین حذف برنده راند است."
		_pressure_label.add_theme_color_override("font_color", UiTheme.DANGER)
		return
	if match_manager.is_pressure_active_for(0) or match_manager.is_pressure_active_for(1):
		var active_text := "فشار محیطی فعال است"
		var active := turn_manager.active_player_index
		if match_manager.round_active and active >= 0 and turn_manager.phase != TurnManager.TurnPhase.IDLE:
			var completed := int(match_manager.turn_counts[active])
			if completed < MatchManager.TURNS_PER_PLAYER_LIMIT:
				var next_damage := MatchManager.pressure_damage_for(completed + 1)
				if next_damage > 0:
					active_text += " — پایان این نوبت: %s آسیب" % UiTheme.fa_number(next_damage)
		_pressure_label.text = active_text + "\n" + counts_text
		_pressure_label.add_theme_color_override("font_color", UiTheme.DANGER)
	else:
		_pressure_label.text = counts_text + "\nفشار محیطی از نوبت نهم آغاز می‌شود"
		_pressure_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)

func _refresh_surrender_button() -> void:
	_surrender_button.disabled = not match_manager.round_active or turn_manager.phase != TurnManager.TurnPhase.MAIN or reaction_manager.is_window_open() or turn_manager.active_player_index < 0

func _on_surrender_pressed() -> void:
	if not match_manager.round_active or reaction_manager.is_window_open():
		return
	if turn_manager.phase != TurnManager.TurnPhase.MAIN or turn_manager.active_player_index < 0 or _ai_acting:
		return
	# In human-versus-AI mode only the human seat can press Surrender.
	# In local hotseat the player whose turn is active surrenders.
	var quitter := GameSession.human_player_index() if ai != null else turn_manager.active_player_index
	if quitter < 0 or quitter >= match_manager.players.size():
		return
	if not match_manager.surrender(quitter):
		return
	turn_manager.cancel_round()
	_refresh()

func _refresh_event() -> void:
	var view := event_manager.get_active_view()
	var label := str(view.get("label", ""))
	if label == "":
		_event_title.text = "رویداد محیطی: —"
		_event_text.text = "این راند رویداد محیطی ندارد."
	else:
		_event_title.text = "رویداد محیطی: %s" % label
		_event_text.text = str(view.get("text", ""))

func _refresh_hand() -> void:
	for view in _hand_cards:
		_hand_row.remove_child(view)
		view.queue_free()
	_hand_cards.clear()
	var active := turn_manager.active_player_index
	if active < 0 or active >= match_manager.players.size() or not match_manager.round_active:
		_hand_title.text = "دست"
		return
	var player := match_manager.players[active]
	# The responding player must not see the active player's hand.
	if reaction_manager.is_window_open():
		if ai != null:
			if int(reaction_manager.get_window_info().get("responder", -1)) == ai.player_index:
				_hand_title.text = "دست هوش مصنوعی — پنهان"
			else:
				_hand_title.text = "دست تو — پنهان تا پایان پنجره واکنش"
		else:
			_hand_title.text = "دست %s — پنهان تا پایان پنجره واکنش" % player.display_name
		return
	if ai != null and active == ai.player_index:
		# The human never sees the AI's hand cards, only its public hand count.
		_hand_title.text = "دست هوش مصنوعی — پنهان"
		return
	if ai != null:
		_hand_title.text = "دست تو — %s کارت (خصوصی)" % UiTheme.fa_number(player.hand.size())
	else:
		_hand_title.text = "دست %s — %s کارت (خصوصی)" % [player.display_name, UiTheme.fa_number(player.hand.size())]
	for card in player.hand:
		var view: HandCard = HAND_CARD_SCENE.instantiate()
		_hand_row.add_child(view)
		view.present(card.to_view_info())
		var check := combat_resolver.can_play(active, card)
		view.set_playable(bool(check.get("ok", false)))
		view.card_clicked.connect(_on_hand_card_clicked)
		_hand_cards.append(view)
	_hand_scroll.scroll_horizontal = 0

# ---------------- Playing a card, target selection ----------------

func _on_hand_card_clicked(card_id: String) -> void:
	if reaction_manager.is_window_open():
		return
	if ai != null and (turn_manager.active_player_index != GameSession.human_player_index() or _ai_acting):
		return
	var card := CardDB.get_by_id(card_id)
	if card == null:
		return
	var active := turn_manager.active_player_index
	var check := combat_resolver.can_play(active, card)
	if not bool(check.get("ok", false)):
		_set_status(_reason_text(str(check.get("reason", "invalid"))))
		return
	if card.target == CardData.Target.ENEMY:
		_open_target_panel(card)
	else:
		_play_card(card)

func _open_target_panel(card: CardData) -> void:
	_pending_card_id = card.id
	_clear_children(_target_list)
	_target_info.text = "کارت «%s» را روی کدام بازیکن بازی می‌کنی؟" % card.name
	var active := turn_manager.active_player_index
	var opponent := match_manager.players[1 - active]
	var button := Button.new()
	button.text = "%s — %s از %s جان" % [
		opponent.display_name, UiTheme.fa_number(opponent.hp), UiTheme.fa_number(opponent.max_hp),
	]
	button.custom_minimum_size = Vector2(0, 64)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(_confirm_target_pressed)
	_target_list.add_child(button)
	_target_overlay.visible = true

func _confirm_target_pressed() -> void:
	var card := CardDB.get_by_id(_pending_card_id)
	_close_target_panel()
	if card != null:
		_play_card(card)

func _close_target_panel() -> void:
	_pending_card_id = ""
	_target_overlay.visible = false

func _play_card(card: CardData) -> void:
	var active := turn_manager.active_player_index
	var result := combat_resolver.play_card(active, card)
	if not bool(result.get("ok", false)):
		_set_status(_reason_text(str(result.get("reason", "invalid"))))
		return
	if bool(result.get("pending", false)):
		_set_status("منتظر پاسخ حریف...")
	else:
		_set_status("کارت «%s» بازی شد." % card.name)
	_refresh()

# ---------------- Reaction window ----------------

func _on_reaction_window_opened(info: Dictionary) -> void:
	var responder := int(info.get("responder", -1))
	if ai != null and responder == ai.player_index:
		# The AI answers its own reaction window; never show AI controls to the human.
		_reaction_overlay_open = false
		_reaction_overlay.visible = false
		_set_status("هوش مصنوعی در حال تصمیم واکنش...")
		_refresh()
		_schedule_ai_step()
		return
	_reaction_overlay_open = true
	_reaction_overlay.visible = true
	_clear_children(_reaction_buttons)
	var responder_name := ""
	if responder >= 0 and responder < match_manager.players.size():
		responder_name = match_manager.players[responder].display_name
	_reaction_title.text = "پنجره واکنش — %s" % responder_name
	var attacker_index := int(info.get("active_player", -1))
	var attacker_name := ""
	if attacker_index >= 0 and attacker_index < match_manager.players.size():
		attacker_name = match_manager.players[attacker_index].display_name
	_reaction_info.text = "%s می‌خواهد «%s» را بازی کند. واکنش می‌دهی؟" % [
		attacker_name, str(info.get("card_name", "")),
	]
	var options := reaction_manager.available_reactions(responder)
	for card in options:
		var button := Button.new()
		button.text = "%s (رایگان)" % card.name
		button.tooltip_text = card.text
		button.custom_minimum_size = Vector2(0, 58)
		button.add_theme_font_size_override("font_size", 20)
		button.set_meta("card_id", card.id)
		button.pressed.connect(_on_reaction_choice_pressed.bind(card.id))
		_reaction_buttons.add_child(button)
	if options.is_empty():
		var hint := Label.new()
		hint.text = "کارت واکنش معتبری در دست نداری."
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		hint.add_theme_font_size_override("font_size", 16)
		_reaction_buttons.add_child(hint)
	_refresh_reaction_timer()
	_end_turn_button.disabled = true
	_refresh_hand()

func _on_reaction_choice_pressed(card_id: String) -> void:
	var result := reaction_manager.react(card_id)
	if not bool(result.get("ok", false)):
		_reaction_info.text = "%s — یک واکنش دیگر انتخاب کن." % _reason_text(str(result.get("reason", "invalid")))
		return
	_reaction_overlay_open = false
	_reaction_overlay.visible = false
	_refresh()

func _on_pass_reaction_pressed() -> void:
	reaction_manager.pass_reaction()
	_reaction_overlay_open = false
	_reaction_overlay.visible = false
	_refresh()

func _on_reaction_window_closed(info: Dictionary) -> void:
	_reaction_overlay_open = false
	_reaction_overlay.visible = false
	var card := CardDB.get_by_id(str(info.get("reaction_card_id", "")))
	if card != null:
		_set_status("واکنش «%s» بازی شد." % card.name)
	_refresh()
	_schedule_ai_step()

func _process(_delta: float) -> void:
	if not _reaction_overlay_open or not reaction_manager.is_window_open():
		return
	_refresh_reaction_timer()
	if reaction_manager.check_timeout():
		_reaction_overlay_open = false
		_reaction_overlay.visible = false
		_set_status("زمان واکنش تمام شد؛ کارت حل شد.")
		_refresh()

func _refresh_reaction_timer() -> void:
	var seconds := int(ceil(float(reaction_manager.time_left_ms()) / 1000.0))
	_reaction_timer.text = "زمان انتخاب: %s ثانیه" % UiTheme.fa_number(seconds)

# ---------------- Result, intel and log ----------------

func _on_card_resolved(result: Dictionary) -> void:
	_refresh()
	if ai != null and int(result.get("actor", -1)) != GameSession.human_player_index():
		# Intel gained by the AI is the AI's private information, not a human popup.
		return
	var card_id := str(result.get("card_id", ""))
	if str(result.get("cancel_ability", "")) != "":
		_set_status("قابلیت کارت لغو شد.")
	var revealed: Array = result.get("revealed", [])
	if card_id == "spy" and not revealed.is_empty():
		var names: Array[String] = []
		for card_id_value in revealed:
			var card := CardDB.get_by_id(str(card_id_value))
			if card != null:
				names.append(card.name)
		_show_intel("اطلاعات جاسوسی", "کارت‌های دست حریف: %s" % "، ".join(names))
	elif card_id == "recon":
		var estimate := str(result.get("ammo_estimate", ""))
		if estimate != "":
			_show_intel("تخمین مهمات", "مهمات حریف: %s" % _ammo_label(estimate))

func _show_intel(title: String, text: String) -> void:
	_intel_title.text = title
	_intel_text.text = text
	_intel_overlay.visible = true

func _setup_log() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var logger := tree.root.get_node_or_null("BattleLogManager")
	if logger == null:
		return
	for entry in logger.get_public_entries():
		_log_lines.append(str(entry.get("text", "")))
	if not logger.entry_added.is_connected(_on_log_entry_added):
		logger.entry_added.connect(_on_log_entry_added)
	_rebuild_log()

func _on_log_entry_added(entry: Dictionary) -> void:
	_log_lines.append(str(entry.get("text", "")))
	_trim_log()
	_rebuild_log()

func _trim_log() -> void:
	while _log_lines.size() > LOG_LIMIT:
		_log_lines.pop_front()

func _rebuild_log() -> void:
	_clear_children(_log_list)
	for line in _log_lines:
		var label := Label.new()
		label.text = "• %s" % line
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		_log_list.add_child(label)
	call_deferred("_scroll_log_to_end")

func _scroll_log_to_end() -> void:
	if not is_instance_valid(_log_scroll):
		return
	var bar := _log_scroll.get_v_scroll_bar()
	if bar != null:
		_log_scroll.scroll_vertical = int(bar.max_value)

func _on_event_started(_event: Dictionary) -> void:
	_refresh_event()

# ---------------- SimpleAI driver ----------------

func _is_human_decision_turn() -> bool:
	if ai == null:
		return true
	return turn_manager.active_player_index == GameSession.human_player_index()

func _needs_ai_action() -> bool:
	if ai == null or not match_manager.round_active:
		return false
	if reaction_manager.is_window_open():
		var info := reaction_manager.get_window_info()
		return int(info.get("responder", -1)) == ai.player_index
	return turn_manager.phase == TurnManager.TurnPhase.MAIN and turn_manager.active_player_index == ai.player_index

## Schedules one AI step with a small visible delay. A generation token makes
## stale timers harmless after a reaction choice, round end or screen change.
func _schedule_ai_step(delay: float = -1.0) -> void:
	if ai == null or _ai_acting or not is_inside_tree() or not _needs_ai_action():
		return
	_ai_generation += 1
	var generation := _ai_generation
	var wait := ai_action_delay if delay < 0.0 else delay
	if wait <= 0.0:
		call_deferred("_run_ai_step", generation)
	else:
		get_tree().create_timer(wait).timeout.connect(_run_ai_step.bind(generation))

func _run_ai_step(generation: int) -> void:
	if not is_inside_tree() or ai == null or generation != _ai_generation or not _needs_ai_action():
		return
	_ai_acting = true
	if reaction_manager.is_window_open():
		var reaction_result := ai.take_reaction()
		var reaction_id := str(reaction_result.get("card_id", ""))
		_ai_acting = false
		_refresh()
		if reaction_id == "" and match_manager.round_active:
			_set_status("هوش مصنوعی واکنش نداد.")
		# A reaction during the human's turn leaves the human in control; a
		# reaction during the AI's turn lets the AI continue its Main phase.
		_schedule_ai_step()
		return
	var result := ai.take_action()
	_ai_acting = false
	_refresh()
	var action_type := str(result.get("type", ""))
	if action_type == "play":
		var card := CardDB.get_by_id(str(result.get("card_id", "")))
		var card_name := card.name if card != null else str(result.get("card_id", ""))
		if bool(result.get("ok", false)):
			if bool(result.get("pending", false)):
				_set_status("هوش مصنوعی «%s» را بازی کرد — منتظر واکنش تو..." % card_name)
			elif match_manager.round_active:
				_set_status("هوش مصنوعی «%s» را بازی کرد." % card_name)
		elif match_manager.round_active:
			_set_status("هوش مصنوعی نتوانست کارت را بازی کند؛ نوبت را پایان داد.")
	elif action_type == "end_turn" and match_manager.round_active:
		if turn_manager.active_player_index == GameSession.human_player_index():
			_set_status("نوبت تو — یک کارت کشید. روی کارت بزن تا بازی شود.")
		else:
			_set_status("نوبت هوش مصنوعی — در حال تصمیم‌گیری...")
	_schedule_ai_step()

func _build_match_result(winner_id: String) -> Dictionary:
	var names: Array[String] = []
	var rounds_won: Array[int] = []
	var winner_name := winner_id
	var winner_index := -1
	for i in match_manager.players.size():
		var player: PlayerState = match_manager.players[i]
		names.append(player.display_name)
		rounds_won.append(player.rounds_won)
		if player.player_id == winner_id:
			winner_name = player.display_name
			winner_index = i
	return {
		"winner_id": winner_id,
		"winner_name": winner_name,
		"winner_index": winner_index,
		"player_names": names,
		"rounds_won": rounds_won,
		"rounds_played": match_manager.round_number,
		"last_round_reason": int(match_manager.last_round_reason),
		"last_round_reason_label": str(MatchManager.ROUND_END_LABELS.get(match_manager.last_round_reason, "")),
		"mode": "ai" if ai != null else "local",
		"ai_player_index": GameSession.ai_player_index if ai != null else -1,
		"human_player_index": GameSession.human_player_index() if ai != null else -1,
	}

func _open_result_screen() -> void:
	if not is_inside_tree():
		return
	navigate_requested.emit("result")

func _exit_tree() -> void:
	_ai_generation += 1

# ---------------- Helpers ----------------

func _set_status(text: String) -> void:
	_status_label.text = text

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _reason_text(reason: String) -> String:
	var labels := {
		"invalid": "این کارت الان قابل بازی نیست.",
		"not_active_turn": "الان نوبت تو نیست.",
		"wrong_phase": "در این فاز نمی‌توان کارت بازی کرد.",
		"not_in_hand": "این کارت در دست نیست.",
		"reaction_only": "کارت واکنشی از دست بازی نمی‌شود؛ فقط در پنجره واکنش.",
		"trigger_not_met": "شرط بازی این کارت برقرار نیست.",
		"no_ammo": "خشاب خالی است.",
		"no_energy": "انرژی کافی نیست.",
		"no_window": "پنجره واکنش بسته است.",
		"timeout": "زمان واکنش تمام شد.",
		"no_reactions_left": "در این نوبت واکنش دیگری نداری.",
		"stunned": "گیج هستی و نمی‌توانی واکنش بدهی.",
		"not_reaction": "این کارت واکنش نیست.",
		"reaction_to_reaction": "واکنش به واکنش مجاز نیست.",
	}
	return str(labels.get(reason, "این کار الان انجام نمی‌شود."))

func _ammo_label(estimate: String) -> String:
	var labels := {"empty": "خالی (۰)", "low": "کم (۱)", "partial": "نصفه", "full": "پر (۳)"}
	return str(labels.get(estimate, estimate))

func _player_name(player_id: String) -> String:
	for player in match_manager.players:
		if player.player_id == player_id:
			return player.display_name
	return player_id
