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

# ---- Landscape neon "tactical duel" presentation layer ----
var _world_root: Node2D
var _vfx_backdrop: Node2D
var _actors: Array[DuelistActor] = []
var _fx_layer: Node2D
var _vfx := VfxDirector.new()
var _camera_shaker: CameraShaker
var _sfx: SfxDirector
var _visual_ui: Control
var _player_hud: TacticalHud
var _enemy_hud: TacticalHud
var _weapon_panel: WeaponPanel
var _resource_panel: ResourcePanel
var _visual_cards: Array[NeonHandCard] = []
var _vis_round_label: Label
var _vis_phase_label: Label
var _vis_event_title: Label
var _vis_event_text: Label
var _vis_status_label: Label
var _vis_pressure_label: Label
var _vis_center_panel: Panel
var _vis_center_box: VBoxContainer
var _vis_hand_button: Button
var _vis_hand_popup: Control
var _vis_hand_dim: ColorRect
var _vis_hand_panel: Panel
var _vis_popup_title: Label
var _vis_popup_hint: Label
var _vis_popup_energy: Label
var _vis_popup_play_button: Button
var _vis_popup_close_button: Button
var _vis_popup_cards_layer: Control
var _vis_popup_open := false
## Last fully resolved action summary. It survives the AI's own status chatter
## so the human can always read what a shot actually did.
var _last_result_feedback := ""
var _vis_end_turn: Button
var _vis_next_round: Button
var _vis_back: Button
var _vis_surrender: Button
var _selected_visual_index := -1
var _last_console_index := 0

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
	_hide_legacy_layout()
	_build_tactical_view()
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
	_vfx.on_round_started(round_number)
	turn_manager.begin_first_turn()

func _on_turn_started(_player_index: int, turn_number: int) -> void:
	_turn_label.text = "نوبت %s" % UiTheme.fa_number(turn_number)
	var player := turn_manager.active_player()
	if ai != null and _player_index == ai.player_index:
		_set_status("نوبت هوش مصنوعی — در حال تصمیم‌گیری...")
	elif player != null:
		_set_status("نوبت %s — روی دکمهٔ «دست کارت‌ها» بزن و کارتت را انتخاب کن." % player.display_name)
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
	# Death VFX is driven by the actual defeated state, so pressure/poison/time
	# limit deaths get the same payoff as a lethal card hit.
	for i in match_manager.players.size():
		if match_manager.players[i].is_defeated():
			_vfx.on_defeated(i)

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
	_refresh_visual_state()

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
	if _vis_event_title != null:
		_vis_event_title.text = _event_title.text
		_vis_event_text.text = _event_text.text

func _refresh_hand() -> void:
	_refresh_visual_hand()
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
	_close_hand_popup()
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
	_append_counterattack_feedback(info)
	_dispatch_reaction_vfx(info)
	_refresh()
	_schedule_ai_step()

func _process(_delta: float) -> void:
	if not _reaction_overlay_open or not reaction_manager.is_window_open():
		return
	_refresh_reaction_timer()
	if reaction_manager.check_timeout():
		_reaction_overlay_open = false
		_reaction_overlay.visible = false
		if _last_result_feedback != "":
			if _last_result_feedback.contains("\n"):
				_last_result_feedback += " • زمان واکنش تمام شد"
			else:
				_last_result_feedback += "\nزمان واکنش تمام شد؛ حمله بدون واکنش حل شد."
			_show_action_feedback(_last_result_feedback)
		else:
			_set_status("زمان واکنش تمام شد؛ کارت حل شد.")
		_refresh()

func _refresh_reaction_timer() -> void:
	var seconds := int(ceil(float(reaction_manager.time_left_ms()) / 1000.0))
	_reaction_timer.text = "زمان انتخاب: %s ثانیه" % UiTheme.fa_number(seconds)

# ---------------- Result, intel and log ----------------

func _on_card_resolved(result: Dictionary) -> void:
	_refresh()
	_dispatch_vfx_result(result)
	_last_result_feedback = _format_result_feedback(result)
	_show_action_feedback(_last_result_feedback)
	if ai != null and int(result.get("actor", -1)) != GameSession.human_player_index():
		# Intel gained by the AI is the AI's private information, not a human popup.
		return
	var card_id := str(result.get("card_id", ""))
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

func _show_action_feedback(text: String) -> void:
	if text == "":
		return
	_set_status(text)

func _reaction_display_name(reaction_id: String) -> String:
	if reaction_id == "":
		return ""
	var reaction := CardDB.get_by_id(reaction_id)
	return reaction.name if reaction != null else reaction_id

## Human-readable combat receipt. It names the reaction, the damage after
## reductions, shield/HP changes and whether a round was spent, so a zero-damage
## shot never looks like it was ignored by the game.
func _format_result_feedback(result: Dictionary) -> String:
	var card_id := str(result.get("card_id", ""))
	var card := CardDB.get_by_id(card_id)
	if card == null:
		return "نتیجهٔ کارت اعمال شد."
	var is_attack := card.type == CardData.Type.ATTACK and not card.is_reaction()
	if not is_attack:
		var plain := "«%s» اجرا شد." % card.name
		var effects: Array[String] = []
		for status_entry in result.get("statuses_applied", []):
			var status_id := str(status_entry.get("status", ""))
			if status_id != "":
				effects.append("%s (%s نوبت)" % [StatusEffectManager.display_name(status_id), UiTheme.fa_number(int(status_entry.get("turns", 1)))])
		for effect in result.get("effect_results", []):
			var op := str(effect.get("op", ""))
			if op == "heal" and int(effect.get("amount", 0)) > 0:
				effects.append("%s جان بازیابی شد" % UiTheme.fa_number(int(effect.get("amount", 0))))
			elif op == "shield" and int(effect.get("amount", 0)) > 0:
				effects.append("%s سپر گرفته شد" % UiTheme.fa_number(int(effect.get("amount", 0))))
		if int(result.get("drawn", 0)) > 0:
			effects.append("%s کارت کشیده شد" % UiTheme.fa_number(int(result.get("drawn", 0))))
		if int(result.get("reloaded", 0)) > 0:
			effects.append("%s گلوله بارگذاری شد" % UiTheme.fa_number(int(result.get("reloaded", 0))))
		if str(result.get("stolen", "")) != "":
			effects.append("%s کارت سرقت شد" % UiTheme.fa_number(int(result.get("stolen_cards", []).size())))
		if not effects.is_empty():
			plain = "«%s» اجرا شد: %s" % [card.name, "، ".join(effects)]
		if str(result.get("cancel_ability", "")) != "":
			plain += " • قابلیت کارت لغو شد."
		return plain
	var attack: Dictionary = result.get("attack", {})
	var actor_index := int(result.get("actor", -1))
	var target_index := int(result.get("target", 1 - actor_index))
	var target_name := "حریف"
	if target_index >= 0 and target_index < match_manager.players.size():
		target_name = match_manager.players[target_index].display_name
	var ammo_note := ""
	if card.uses_ammo:
		ammo_note = "مهمات مصرف نشد" if bool(result.get("miss", false)) or bool(result.get("jammed", false)) else "مهمات مصرف شد"
	if bool(result.get("miss", false)):
		return "«%s» اجرا شد: خطا رفت — ۰ آسیب به %s • %s" % [card.name, target_name, ammo_note]
	if bool(result.get("jammed", false)):
		return "«%s» اجرا شد: سلاح گیر کرد — ۰ آسیب • %s" % [card.name, ammo_note]
	var reaction_name := _reaction_display_name(str(result.get("reaction_card_id", "")))
	if bool(result.get("cancelled", false)):
		var cause := ""
		if reaction_name != "":
			cause = " با واکنش «%s»" % reaction_name
		return "«%s» اجرا شد: حمله%s خنثی شد — ۰ آسیب • %s" % [card.name, cause, ammo_note]
	if bool(result.get("executed", false)):
		var hp_loss_exec := int(result.get("hp_loss", 0))
		var hp_after_exec := 0
		if target_index >= 0 and target_index < match_manager.players.size():
			hp_after_exec = int(match_manager.players[target_index].hp)
		var hp_before_exec := hp_after_exec + hp_loss_exec
		return "«%s» اجرا شد: هدف حذف شد • جان %s: %s ← %s" % [card.name, target_name, UiTheme.fa_number(hp_before_exec), UiTheme.fa_number(hp_after_exec)]
	var damage := int(result.get("damage", 0))
	var hp_loss := int(result.get("hp_loss", 0))
	var shield_absorbed := int(result.get("shield_absorbed", 0))
	if card.attack_level == CardData.AttackLevel.EXECUTION and damage == 0:
		return "«%s» اجرا شد: شرط حذف برقرار نبود — ۰ آسیب به %s • %s" % [card.name, target_name, ammo_note]
	# First line: final damage and its actual HP effect.
	var first := "«%s» اجرا شد: %s آسیب به %s" % [card.name, UiTheme.fa_number(damage), target_name]
	if damage > 0 and shield_absorbed > 0:
		if hp_loss > 0:
			first += " • %s از سپر جذب شد" % UiTheme.fa_number(shield_absorbed)
		else:
			first += " • همه توسط سپر جذب شد، جان بدون تغییر"
	if hp_loss > 0 and target_index >= 0 and target_index < match_manager.players.size():
		var hp_after := int(match_manager.players[target_index].hp)
		var hp_before := hp_after + hp_loss
		first += " • جان: %s ← %s" % [UiTheme.fa_number(hp_before), UiTheme.fa_number(hp_after)]
	elif damage > 0 and shield_absorbed == 0 and hp_loss == 0:
		first += " • جان بدون تغییر"
	# Second line: exactly why damage was reduced, plus the ammo cost.
	var causes: Array[String] = []
	var reaction_reduction := int(attack.get("reaction_reduction", 0))
	if reaction_reduction > 0:
		var reaction_label := reaction_name if reaction_name != "" else "واکنش حریف"
		causes.append("«%s»: کاهش %s واحد" % [reaction_label, UiTheme.fa_number(reaction_reduction)])
	var covered_reduction := int(attack.get("covered_reduction", 0))
	if covered_reduction > 0:
		causes.append("پوشش هدف: کاهش %s واحد" % UiTheme.fa_number(covered_reduction))
	var equipment_reduction := int(attack.get("equipment_reduction", 0))
	if equipment_reduction > 0:
		causes.append("تجهیزات مدافع: کاهش %s واحد" % UiTheme.fa_number(equipment_reduction))
	var attacker_penalty := int(attack.get("attacker_penalty", 0))
	if attacker_penalty > 0:
		causes.append("ضعف حمله: %s واحد" % UiTheme.fa_number(attacker_penalty))
	var second := " • ".join(causes)
	if ammo_note != "":
		second = (second + " • " + ammo_note) if second != "" else ammo_note
	if str(result.get("cancel_ability", "")) != "":
		second = (second + " • قابلیت کارت لغو شد") if second != "" else "قابلیت کارت لغو شد"
	if second != "":
		return first + "\n" + second
	return first

func _append_counterattack_feedback(info: Dictionary) -> void:
	if _last_result_feedback == "":
		return
	var counter: Dictionary = info.get("counterattack", {})
	var damage := int(counter.get("damage", 0))
	if damage <= 0:
		return
	var responder_index := int(info.get("responder", -1))
	var attacker_index := int(info.get("active_player", -1))
	var attacker_name := "مهاجم"
	if attacker_index >= 0 and attacker_index < match_manager.players.size():
		attacker_name = match_manager.players[attacker_index].display_name
	var reaction_name := _reaction_display_name(str(info.get("reaction_card_id", "")))
	if reaction_name == "":
		reaction_name = "ضدحمله"
	var note := "«%s»: %s آسیب به %s" % [reaction_name, UiTheme.fa_number(damage), attacker_name]
	var hp_loss := int(counter.get("hp_loss", 0))
	var shield_absorbed := int(counter.get("shield_absorbed", 0))
	if shield_absorbed > 0 and hp_loss == 0:
		note += " • همه جذب سپر شد"
	elif hp_loss > 0:
		note += " • جان: %s ← %s" % [UiTheme.fa_number(int(counter.get("hp_before", 0))), UiTheme.fa_number(int(counter.get("hp_after", 0)))]
	if _last_result_feedback.contains("\n"):
		_last_result_feedback += " • " + note
	else:
		_last_result_feedback += "\n" + note
	_show_action_feedback(_last_result_feedback)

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
	if str(entry.get("type", "")) == "pressure":
		var damaged := int(entry.get("data", {}).get("player", -1))
		if damaged >= 0 and damaged <= 1:
			_vfx.on_pressure_damage(damaged)
			_actor_for(damaged).react_hit()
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

func _on_event_started(event: Dictionary) -> void:
	if _fx_layer != null:
		_vfx.on_environment_event(str(event.get("id", "")))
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
		ai.take_reaction()
		_ai_acting = false
		_refresh()
		# Passing is already shown by the detailed result receipt from
		# _on_card_resolved; do not overwrite it with "AI did not react".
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
			_set_status("نوبت تو — یک کارت جدید کشیده شد. دکمهٔ «دست کارت‌ها» را بزن.")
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
	if _camera_shaker != null:
		_camera_shaker.clear()
	if _sfx != null:
		_sfx.stop_all()

# ---------------- Landscape neon tactical view ----------------

func _hide_legacy_layout() -> void:
	# The original portrait layout remains alive as an accessible compatibility
	# layer for the existing gameplay tests, but it is no longer painted.
	var background := get_node_or_null("Background")
	if background != null:
		# Keep an unshaken dark plate behind the world so camera shake never
		# exposes a bright clear-colour seam at the viewport edge.
		background.visible = true
		if background is ColorRect:
			(background as ColorRect).color = Color("050912")
	var safe := get_node_or_null("SafeArea")
	if safe != null:
		safe.visible = false
	for overlay_name in ["ReactionOverlay", "TargetOverlay", "IntelOverlay"]:
		var overlay := get_node_or_null(overlay_name)
		if overlay != null:
			overlay.z_index = 300

func _build_tactical_view() -> void:
	# --- World: original vfx-2d backdrop, characters and effect layer. ---
	_world_root = Node2D.new()
	_world_root.name = "TacticalWorld"
	add_child(_world_root)
	_camera_shaker = CameraShaker.new()
	_camera_shaker.name = "BattleCameraShaker"
	add_child(_camera_shaker)
	_camera_shaker.setup(_world_root)
	_sfx = SfxDirector.new()
	_sfx.name = "BattleSfx"
	add_child(_sfx)
	_vfx.effect_started.connect(_on_vfx_effect_started)
	_vfx_backdrop = (load("res://scripts/vfx/vfx_backdrop.gd") as GDScript).new()
	_vfx_backdrop.name = "ArenaBackdrop"
	_world_root.add_child(_vfx_backdrop)
	for i in 2:
		var actor := DuelistActor.new()
		actor.name = "BlueDuelist" if i == 0 else "RedDuelist"
		actor.setup_duelist(i)
		_world_root.add_child(actor)
		actor.z_index = 3
		_actors.append(actor)
	_fx_layer = Node2D.new()
	_fx_layer.name = "VfxLayer"
	_world_root.add_child(_fx_layer)

	# --- Foreground Control HUD (above the Node2D world, below modal overlays). ---
	_visual_ui = Control.new()
	_visual_ui.name = "TacticalUI"
	_visual_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual_ui.z_index = 100
	_visual_ui.layout_direction = Control.LAYOUT_DIRECTION_RTL
	add_child(_visual_ui)

	_player_hud = TacticalHud.new()
	_player_hud.name = "BluePlayerHud"
	_player_hud.configure(UiTheme.CYAN, 0, 0)
	_visual_ui.add_child(_player_hud)
	_enemy_hud = TacticalHud.new()
	_enemy_hud.name = "RedOpponentHud"
	_enemy_hud.configure(UiTheme.RED, 1, 1)
	_visual_ui.add_child(_enemy_hud)

	# Round / turn / environment tiny tactical readout between the two HUDs.
	_vis_center_panel = Panel.new()
	_vis_center_panel.name = "CenterReadout"
	_vis_center_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center_style := StyleBoxFlat.new()
	center_style.bg_color = Color(0.03, 0.06, 0.10, 0.68)
	center_style.set_corner_radius_all(14)
	center_style.set_border_width_all(1)
	center_style.border_color = Color(0.24, 0.49, 0.68, 0.28)
	_vis_center_panel.add_theme_stylebox_override("panel", center_style)
	_visual_ui.add_child(_vis_center_panel)
	_vis_center_box = VBoxContainer.new()
	_vis_center_box.name = "CenterText"
	_vis_center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vis_center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_vis_center_box.add_theme_constant_override("separation", 0)
	_visual_ui.add_child(_vis_center_box)
	_vis_round_label = _make_visual_label("راند ۱ از ۳  •  نوبت ۱", 20, UiTheme.ENERGY, true)
	_vis_phase_label = _make_visual_label("فاز: —", 16, UiTheme.CYAN, false)
	_vis_event_title = _make_visual_label("رویداد محیطی: —", 15, Color("ffd166"), true)
	_vis_event_text = _make_visual_label("", 17, Color(0.76, 0.88, 0.97, 0.96), false)
	_vis_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vis_event_text.max_lines_visible = 2
	_vis_event_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vis_event_text.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.045, 0.96))
	_vis_event_text.add_theme_constant_override("outline_size", 5)
	_vis_center_box.add_child(_vis_round_label)
	_vis_center_box.add_child(_vis_phase_label)
	_vis_center_box.add_child(_vis_event_title)
	# The long environment description lives on a wide one/two-line ribbon
	# below the headers instead of being squeezed into the narrow round chip.
	_visual_ui.add_child(_vis_event_text)

	# Golden action toast above the bottom action dock.
	_vis_status_label = _make_visual_label("", 18, Color(1.0, 0.89, 0.62, 0.99), true)
	_vis_status_label.name = "ActionToast"
	_vis_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vis_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vis_status_label.max_lines_visible = 2
	_vis_status_label.add_theme_color_override("font_outline_color", Color(0.01, 0.025, 0.045, 0.95))
	_vis_status_label.add_theme_constant_override("outline_size", 6)
	_visual_ui.add_child(_vis_status_label)

	# Bottom-left owner console: weapon/ammo then energy/deck/discard.
	_weapon_panel = WeaponPanel.new()
	_weapon_panel.name = "WeaponConsole"
	_visual_ui.add_child(_weapon_panel)
	_resource_panel = ResourcePanel.new()
	_resource_panel.name = "ResourceConsole"
	_visual_ui.add_child(_resource_panel)

	# Pressure warning: hidden until the environmental pressure really matters.
	_vis_pressure_label = _make_visual_label("", 16, UiTheme.TEXT_MUTED, true)
	_vis_pressure_label.name = "LimitReadout"
	_vis_pressure_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vis_pressure_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vis_pressure_label.add_theme_color_override("font_outline_color", Color(0.04, 0.01, 0.02, 0.95))
	_vis_pressure_label.add_theme_constant_override("outline_size", 5)
	_vis_pressure_label.visible = false
	_visual_ui.add_child(_vis_pressure_label)

	_vis_end_turn = _make_visual_button("پایان نوبت", UiTheme.CYAN, 29, true)
	_vis_end_turn.name = "NeonEndTurn"
	_vis_end_turn.pressed.connect(_on_end_turn_pressed)
	_visual_ui.add_child(_vis_end_turn)
	_vis_next_round = _make_visual_button("راند بعدی  »", UiTheme.ENERGY, 25, true)
	_vis_next_round.name = "NeonNextRound"
	_vis_next_round.pressed.connect(_on_next_round_pressed)
	_vis_next_round.visible = false
	_visual_ui.add_child(_vis_next_round)
	_vis_back = _make_visual_button("منو", UiTheme.TEXT_MUTED, 15, false)
	_vis_back.name = "NeonBack"
	_vis_back.pressed.connect(func() -> void: navigate_requested.emit("menu"))
	_visual_ui.add_child(_vis_back)
	_vis_surrender = _make_visual_button("تسلیم", UiTheme.DANGER, 15, false)
	_vis_surrender.name = "NeonSurrender"
	_vis_surrender.pressed.connect(_on_surrender_pressed)
	_visual_ui.add_child(_vis_surrender)

	# The only hand representation in the arena is one big, obvious dock button.
	_vis_hand_button = _make_visual_button("دست کارت‌ها  •  ۰ کارت", UiTheme.ENERGY, 26, true)
	_vis_hand_button.name = "NeonHandButton"
	_vis_hand_button.pressed.connect(_on_hand_button_pressed)
	_visual_ui.add_child(_vis_hand_button)
	_build_hand_popup()

	resized.connect(_on_visual_resized)
	_layout_tactical_view()

func _build_hand_popup() -> void:
	_vis_hand_popup = Control.new()
	_vis_hand_popup.name = "HandPopup"
	_vis_hand_popup.visible = false
	_vis_hand_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_vis_hand_popup.z_index = 180
	_vis_hand_popup.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_visual_ui.add_child(_vis_hand_popup)

	_vis_hand_dim = ColorRect.new()
	_vis_hand_dim.name = "Dim"
	_vis_hand_dim.color = Color(0.004, 0.012, 0.028, 0.84)
	_vis_hand_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_vis_hand_dim.gui_input.connect(_on_hand_dim_gui_input)
	_vis_hand_popup.add_child(_vis_hand_dim)

	_vis_hand_panel = Panel.new()
	_vis_hand_panel.name = "HandPanel"
	_vis_hand_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.068, 0.118, 0.992)
	panel_style.set_corner_radius_all(24)
	panel_style.set_border_width_all(2)
	panel_style.border_color = Color(0.3, 0.74, 0.94, 0.62)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.58)
	panel_style.shadow_size = 28
	panel_style.shadow_offset = Vector2(0, 8)
	_vis_hand_panel.add_theme_stylebox_override("panel", panel_style)
	_vis_hand_popup.add_child(_vis_hand_panel)

	_vis_popup_title = _make_visual_label("دسته کارت‌ها", 31, UiTheme.TEXT, true)
	_vis_hand_panel.add_child(_vis_popup_title)
	_vis_popup_energy = _make_visual_label("", 19, UiTheme.ENERGY, true)
	_vis_popup_energy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vis_hand_panel.add_child(_vis_popup_energy)
	_vis_popup_close_button = _make_visual_button("بستن", UiTheme.DANGER, 18, false)
	_vis_popup_close_button.pressed.connect(_on_hand_popup_close_pressed)
	_vis_hand_panel.add_child(_vis_popup_close_button)

	_vis_popup_cards_layer = Control.new()
	_vis_popup_cards_layer.name = "PopupCards"
	_vis_popup_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vis_hand_panel.add_child(_vis_popup_cards_layer)

	_vis_popup_hint = _make_visual_label("", 18, UiTheme.TEXT_MUTED, false)
	_vis_popup_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vis_popup_hint.max_lines_visible = 1
	_vis_popup_hint.clip_text = true
	_vis_hand_panel.add_child(_vis_popup_hint)
	_vis_popup_play_button = _make_visual_button("بازی کارت انتخاب‌شده", UiTheme.CYAN, 23, true)
	_vis_popup_play_button.pressed.connect(_on_popup_play_pressed)
	_vis_hand_panel.add_child(_vis_popup_play_button)

func _make_visual_label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_font_override("font", UiTheme.build_font_bold())
	return label

func _make_visual_button(text: String, accent: Color, font_size: int, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", UiTheme.build_font_bold())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", accent)
	button.add_theme_color_override("font_focus_color", Color(0.92, 0.98, 1.0))
	button.add_theme_color_override("font_disabled_color", Color(0.38, 0.48, 0.59))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.12 + 0.025, accent.g * 0.12 + 0.035, accent.b * 0.12 + 0.06, 0.96)
	normal.set_corner_radius_all(14 if primary else 9)
	normal.set_border_width_all(2 if primary else 1)
	normal.border_color = Color(accent.r, accent.g, accent.b, 0.8 if primary else 0.42)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	if primary:
		normal.shadow_color = Color(accent.r, accent.g, accent.b, 0.25)
		normal.shadow_size = 9
		normal.shadow_offset = Vector2(0, 2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(accent.r * 0.22 + 0.03, accent.g * 0.22 + 0.04, accent.b * 0.22 + 0.07, 0.98)
	hover.border_color = accent
	if primary:
		hover.shadow_color = Color(accent.r, accent.g, accent.b, 0.42)
		hover.shadow_size = 13
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent.r * 0.10 + 0.015, accent.g * 0.10 + 0.02, accent.b * 0.10 + 0.035, 1.0)
	pressed.border_color = Color(accent.r, accent.g, accent.b, 0.96)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.035, 0.055, 0.085, 0.88)
	disabled.border_color = Color(0.24, 0.34, 0.43, 0.45)
	disabled.shadow_size = 0
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button

func _on_visual_resized() -> void:
	_layout_tactical_view()

func _layout_tactical_view() -> void:
	if _visual_ui == null:
		return
	var w := maxf(size.x, 960.0)
	var h := maxf(size.y, 540.0)
	_visual_ui.position = Vector2.ZERO
	_visual_ui.size = Vector2(w, h)
	# A tall clear arena sits above one compact bottom dock. The old right-side
	# battle feed and the on-stage hand fan are intentionally gone.
	var dock_top := h - 126.0
	var arena := Rect2(20.0, 114.0, w - 40.0, maxf(240.0, dock_top - 114.0 - 6.0))
	var cy := arena.get_center().y
	var player_pos := Vector2(w * 0.22, cy)
	var enemy_pos := Vector2(w * 0.78, cy)
	_vfx_backdrop.set("arena_rect", arena)
	_vfx_backdrop.set("player_pos", player_pos)
	_vfx_backdrop.set("enemy_pos", enemy_pos)
	_vfx_backdrop.queue_redraw()
	var actor_scale := clampf(h / 720.0, 0.82, 1.25) * 1.20
	_actors[0].position = player_pos
	_actors[1].position = enemy_pos
	_actors[0].scale = Vector2(actor_scale, actor_scale)
	_actors[1].scale = Vector2(actor_scale, actor_scale)
	if _vfx.fx_layer == null:
		_vfx.setup(_fx_layer, player_pos, enemy_pos)
	else:
		_vfx.set_actor_positions(player_pos, enemy_pos)

	# Big readable HUDs: drawn at a 420x90 local design size then scaled up.
	var hud_scale := clampf((w - 32.0 - 236.0) / (2.0 * 420.0), 0.82, 1.18)
	var hud_visual_w := 420.0 * hud_scale
	_player_hud.position = Vector2(16.0, 8.0)
	_player_hud.size = Vector2(420.0, 90.0)
	_player_hud.scale = Vector2(hud_scale, hud_scale)
	_enemy_hud.position = Vector2(w - 16.0 - hud_visual_w, 8.0)
	_enemy_hud.size = Vector2(420.0, 90.0)
	_enemy_hud.scale = Vector2(hud_scale, hud_scale)
	var center_w := clampf(w - 2.0 * (hud_visual_w + 24.0), 190.0, 250.0)
	_vis_center_panel.position = Vector2(w * 0.5 - center_w * 0.5, 6.0)
	_vis_center_panel.size = Vector2(center_w, 108.0)
	_vis_center_box.position = Vector2(w * 0.5 - center_w * 0.5 + 2.0, 8.0)
	_vis_center_box.size = Vector2(center_w - 4.0, 103.0)

	# One toast line above the dock; pressure warning only when active.
	_vis_status_label.position = Vector2(w * 0.5 - 325.0, dock_top - 86.0)
	_vis_status_label.size = Vector2(650.0, 52.0)
	_vis_event_text.position = Vector2(w * 0.5 - 390.0, arena.position.y + 3.0)
	_vis_event_text.size = Vector2(780.0, 42.0)
	_vis_pressure_label.position = Vector2(w * 0.5 - 390.0, arena.position.y + 4.0)
	_vis_pressure_label.size = Vector2(780.0, 42.0)

	# Bottom dock: two large loadout readouts on the left, a single obvious
	# hand-deck button in the middle, and the End Turn action on the right.
	var dock_y := dock_top + 0.0
	_weapon_panel.position = Vector2(20.0, dock_y)
	_weapon_panel.size = Vector2(300.0, 108.0)
	_resource_panel.position = Vector2(328.0, dock_y)
	_resource_panel.size = Vector2(190.0, 108.0)
	var right_w := 268.0
	var right_x := w - 20.0 - right_w
	_vis_end_turn.position = Vector2(right_x, h - 22.0 - 90.0)
	_vis_end_turn.size = Vector2(right_w, 90.0)
	var small_y := _vis_end_turn.position.y - 8.0 - 38.0
	_vis_back.position = Vector2(right_x, small_y)
	_vis_back.size = Vector2(128.0, 38.0)
	_vis_surrender.position = Vector2(right_x + 140.0, small_y)
	_vis_surrender.size = Vector2(128.0, 38.0)
	var left_end := 518.0
	var hand_w := minf(372.0, right_x - left_end - 28.0)
	hand_w = maxf(220.0, hand_w)
	_vis_hand_button.position = Vector2((left_end + right_x) * 0.5 - hand_w * 0.5, dock_y + 4.0)
	_vis_hand_button.size = Vector2(hand_w, 100.0)

	_vis_next_round.position = Vector2(w * 0.5 - 155.0, arena.get_center().y - 32.0)
	_vis_next_round.size = Vector2(310, 64)
	_layout_hand_popup()

func _layout_hand_popup() -> void:
	if _vis_hand_popup == null:
		return
	var w := maxf(size.x, 960.0)
	var h := maxf(size.y, 540.0)
	_vis_hand_popup.position = Vector2.ZERO
	_vis_hand_popup.size = Vector2(w, h)
	_vis_hand_dim.position = Vector2.ZERO
	_vis_hand_dim.size = Vector2(w, h)
	var panel_w := minf(w - 32.0, 1220.0)
	var panel_h := minf(h - 44.0, 568.0)
	_vis_hand_panel.position = Vector2((w - panel_w) * 0.5, (h - panel_h) * 0.5)
	_vis_hand_panel.size = Vector2(panel_w, panel_h)
	_vis_popup_title.position = Vector2(138.0, 15.0)
	_vis_popup_title.size = Vector2(panel_w - 276.0, 44.0)
	_vis_popup_energy.position = Vector2(panel_w - 286.0, 22.0)
	_vis_popup_energy.size = Vector2(262.0, 34.0)
	_vis_popup_close_button.position = Vector2(20.0, 18.0)
	_vis_popup_close_button.size = Vector2(102.0, 46.0)
	var header_h := 96.0
	var button_h := 56.0
	var button_y := panel_h - 18.0 - button_h
	_vis_popup_play_button.position = Vector2(panel_w * 0.5 - 182.0, button_y)
	_vis_popup_play_button.size = Vector2(364.0, button_h)
	var hint_h := 30.0
	var hint_y := button_y - hint_h - 4.0
	_vis_popup_hint.position = Vector2(36.0, hint_y)
	_vis_popup_hint.size = Vector2(panel_w - 72.0, hint_h)
	_vis_popup_cards_layer.position = Vector2(0.0, header_h)
	_vis_popup_cards_layer.size = Vector2(panel_w, maxf(120.0, hint_y - header_h - 6.0))
	_layout_visual_hand()

func _console_player_index() -> int:
	if ai != null:
		return GameSession.human_player_index()
	if turn_manager.active_player_index >= 0:
		return turn_manager.active_player_index
	return _last_console_index

func _refresh_visual_state() -> void:
	if _visual_ui == null or _player_hud == null:
		return
	var active := turn_manager.active_player_index
	if active >= 0:
		_last_console_index = active
	_player_hud.set_view(match_manager.players[0].get_public_view(), active == 0 and match_manager.round_active)
	_enemy_hud.set_view(match_manager.players[1].get_public_view(), active == 1 and match_manager.round_active)

	var console_index := _console_player_index()
	var console_accent := UiTheme.CYAN if console_index == 0 else UiTheme.RED
	var owner_view: Dictionary = match_manager.players[console_index].get_owner_view()
	_weapon_panel.set_view(owner_view, console_accent)
	_resource_panel.set_view(owner_view, console_accent)

	for i in 2:
		var player: PlayerState = match_manager.players[i]
		var actor := _actors[i]
		actor.max_hp = float(player.max_hp)
		if player.hp > 0 and not actor.alive:
			actor.revive()
		actor.hp = float(player.hp)
		if player.hp <= 0 and actor.alive:
			actor.die()
		actor.shield_points = maxi(0, player.shield)
		actor.statuses = player.statuses.duplicate()
		actor.queue_redraw()

	_vis_round_label.text = "راند %s از %s  •  نوبت %s" % [
		UiTheme.fa_number(match_manager.round_number), UiTheme.fa_number(MatchManager.MAX_ROUNDS), UiTheme.fa_number(turn_manager.turn_index),
	]
	_vis_phase_label.text = "فاز: %s" % TurnManager.PHASE_LABELS.get(turn_manager.phase, "بی‌نوبت")
	_vis_pressure_label.text = _pressure_label.text
	var pressure_due := match_manager.sudden_death or match_manager.is_pressure_active_for(0) or match_manager.is_pressure_active_for(1)
	_vis_pressure_label.visible = pressure_due
	_vis_event_text.visible = not pressure_due
	_vis_pressure_label.add_theme_color_override("font_color", Color(1.0, 0.58, 0.60, 0.98) if pressure_due else UiTheme.TEXT_MUTED)
	_vis_end_turn.disabled = _end_turn_button.disabled
	_vis_surrender.disabled = _surrender_button.disabled
	_vis_next_round.visible = _next_round_button.visible
	_refresh_hand_button_state()

func _visual_hand_player_index() -> int:
	if ai != null:
		return GameSession.human_player_index()
	return turn_manager.active_player_index

func _hand_can_user_act(hand_index: int) -> bool:
	if hand_index < 0 or hand_index != _visual_hand_player_index():
		return false
	if turn_manager.phase != TurnManager.TurnPhase.MAIN:
		return false
	if turn_manager.active_player_index != hand_index:
		return false
	if ai != null and hand_index != GameSession.human_player_index():
		return false
	return true

func _clear_visual_cards() -> void:
	for view in _visual_cards:
		var parent := view.get_parent()
		if parent != null:
			parent.remove_child(view)
		view.queue_free()
	_visual_cards.clear()

func _refresh_hand_button_state() -> void:
	if _vis_hand_button == null:
		return
	var hand_index := _visual_hand_player_index()
	var count := 0
	if hand_index >= 0 and hand_index < match_manager.players.size():
		count = match_manager.players[hand_index].hand.size()
	var blocked := reaction_manager.is_window_open() or not match_manager.round_active or count == 0
	if ai != null and _ai_acting:
		blocked = true
	if blocked and _vis_popup_open:
		_close_hand_popup()
	_vis_hand_button.disabled = blocked
	_vis_hand_button.text = ("دست کارت‌ها  •  %s کارت" % UiTheme.fa_number(count)) if count > 0 else "دست کارت‌ها خالی است"

func _on_hand_button_pressed() -> void:
	if _vis_popup_open or _vis_hand_button.disabled:
		return
	var hand_index := _visual_hand_player_index()
	if hand_index < 0 or hand_index >= match_manager.players.size():
		return
	if match_manager.players[hand_index].hand.is_empty():
		return
	_vis_popup_open = true
	_vis_hand_popup.visible = true
	_selected_visual_index = -1
	_refresh_visual_hand()

func _close_hand_popup() -> void:
	_vis_popup_open = false
	if _vis_hand_popup != null:
		_vis_hand_popup.visible = false
	_clear_visual_cards()
	_selected_visual_index = -1

func _on_hand_popup_close_pressed() -> void:
	_close_hand_popup()

func _on_hand_dim_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_hand_popup()
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if _vis_popup_open and event.is_action_pressed("ui_cancel"):
		_close_hand_popup()
		get_viewport().set_input_as_handled()

func _refresh_visual_hand() -> void:
	if _visual_ui == null:
		return
	_refresh_hand_button_state()
	if not _vis_popup_open:
		_clear_visual_cards()
		return
	var hand_index := _visual_hand_player_index()
	if hand_index < 0 or hand_index >= match_manager.players.size() or not match_manager.round_active or reaction_manager.is_window_open() or (ai != null and _ai_acting):
		_close_hand_popup()
		_refresh_hand_button_state()
		return
	var player: PlayerState = match_manager.players[hand_index]
	if player.hand.is_empty():
		_close_hand_popup()
		_refresh_hand_button_state()
		return
	_clear_visual_cards()
	var can_user_act := _hand_can_user_act(hand_index)
	for i in player.hand.size():
		var card: CardData = player.hand[i]
		var view := NeonHandCard.new()
		_vis_popup_cards_layer.add_child(view)
		var check := combat_resolver.can_play(hand_index, card)
		view.present(card, can_user_act and bool(check.get("ok", false)))
		view.activated.connect(_on_visual_card_activated.bind(i))
		_visual_cards.append(view)
	if _selected_visual_index < 0 or _selected_visual_index >= _visual_cards.size():
		_selected_visual_index = -1
	_layout_visual_hand()
	_update_hand_popup_readouts(hand_index)

func _layout_visual_hand() -> void:
	if _vis_popup_cards_layer == null or _visual_cards.is_empty():
		return
	var n := _visual_cards.size()
	var area_w := maxf(120.0, _vis_popup_cards_layer.size.x - 56.0)
	var area_h := maxf(120.0, _vis_popup_cards_layer.size.y)
	var card_size := NeonHandCard.CARD_SIZE
	var gap := 10.0
	var needed_w := float(n) * card_size.x + float(n - 1) * gap
	var fit := minf(1.0, minf(area_w / needed_w, area_h / card_size.y))
	var total_w := needed_w * fit
	var start_x := (_vis_popup_cards_layer.size.x - total_w) * 0.5
	var start_y := (area_h - card_size.y * fit) * 0.5
	for i in n:
		var card := _visual_cards[i]
		card.rotation = 0.0
		card.pivot_offset = card_size * 0.5
		card.scale = Vector2(fit, fit)
		card.position = Vector2(start_x + float(i) * (card_size.x + gap) * fit, start_y)
		card.z_index = 10 + i
		card.set_selected(i == _selected_visual_index)
		card.queue_redraw()

func _on_visual_card_activated(card_id: String, view_index: int = -1) -> void:
	if not _vis_popup_open or reaction_manager.is_window_open() or not match_manager.round_active:
		return
	if view_index < 0:
		for i in _visual_cards.size():
			if _visual_cards[i].card_id == card_id:
				view_index = i
				break
	if view_index < 0 or view_index >= _visual_cards.size():
		return
	_selected_visual_index = view_index
	_layout_visual_hand()
	_update_hand_popup_readouts(_visual_hand_player_index())

func _update_hand_popup_readouts(hand_index: int) -> void:
	if not _vis_popup_open or hand_index < 0 or hand_index >= match_manager.players.size():
		return
	var player: PlayerState = match_manager.players[hand_index]
	_vis_popup_energy.text = "انرژی: %s از %s" % [UiTheme.fa_number(player.energy), UiTheme.fa_number(player.max_energy)]
	var can_act := _hand_can_user_act(hand_index)
	var selected_view: NeonHandCard = null
	if _selected_visual_index >= 0 and _selected_visual_index < _visual_cards.size():
		selected_view = _visual_cards[_selected_visual_index]
	if not can_act:
		_vis_popup_hint.text = "اکنون نوبت حریف است؛ فقط می‌توانی کارت‌ها را ببینی."
		_vis_popup_play_button.disabled = true
	elif selected_view == null:
		_vis_popup_hint.text = "روی یکی از کارت‌ها بزن تا انتخاب شود."
		_vis_popup_play_button.disabled = true
	elif not selected_view.playable:
		_vis_popup_hint.text = "این کارت اکنون قابل بازی نیست؛ کارت دیگری را انتخاب کن."
		_vis_popup_play_button.disabled = true
	else:
		var card := CardDB.get_by_id(selected_view.card_id)
		var card_name := card.name if card != null else "کارت"
		_vis_popup_hint.text = "«%s» انتخاب شد؛ برای اجرا دکمهٔ بازی کارت را بزن." % card_name
		_vis_popup_play_button.disabled = false

func _on_popup_play_pressed() -> void:
	if not _vis_popup_open:
		return
	var hand_index := _visual_hand_player_index()
	if not _hand_can_user_act(hand_index):
		_update_hand_popup_readouts(hand_index)
		return
	var selected_view: NeonHandCard = null
	if _selected_visual_index >= 0 and _selected_visual_index < _visual_cards.size():
		selected_view = _visual_cards[_selected_visual_index]
	if selected_view == null or not selected_view.playable:
		_update_hand_popup_readouts(hand_index)
		return
	var chosen_id := selected_view.card_id
	_close_hand_popup()
	_on_hand_card_clicked(chosen_id)

func _actor_for(index: int) -> DuelistActor:
	if index < 0 or index >= _actors.size():
		return null
	return _actors[index]

func _dispatch_vfx_result(result: Dictionary) -> void:
	if _fx_layer == null or not bool(result.get("ok", false)):
		return
	var actor_index := int(result.get("actor", -1))
	var target_index := int(result.get("target", -1))
	var card_id := str(result.get("card_id", ""))
	if actor_index < 0 or actor_index > 1 or target_index < 0 or target_index > 1:
		return
	var card := CardDB.get_by_id(card_id)
	_vfx.on_card_resolved(card_id, actor_index, target_index, result)
	if card != null and card.type == CardData.Type.ATTACK and not card.is_reaction():
		_actor_for(actor_index).play_action("attack")
	elif card != null:
		_actor_for(actor_index).play_action("guard")
	var hp_loss := int(result.get("hp_loss", 0))
	if hp_loss > 0:
		_actor_for(target_index).react_hit()

func _dispatch_reaction_vfx(info: Dictionary) -> void:
	if _fx_layer == null:
		return
	var reaction_id := str(info.get("reaction_card_id", ""))
	if reaction_id == "":
		return
	var responder := int(info.get("responder", -1))
	var attacker := int(info.get("active_player", -1))
	if responder < 0 or responder > 1 or attacker < 0 or attacker > 1:
		return
	_vfx.on_reaction(reaction_id, responder, attacker)
	_actor_for(responder).play_action("guard")
	var counter: Dictionary = info.get("counterattack", {})
	if int(counter.get("damage", 0)) > 0:
		_actor_for(attacker).react_hit()

func _on_vfx_effect_started(effect_id: String) -> void:
	# Sound and camera both follow the original VFX event. Audio is scheduled
	# from the same impact profile; camera impulses may be delayed until the
	# travelling projectile actually reaches its target.
	if _sfx != null:
		_sfx.play_effect(effect_id)
	if _camera_shaker == null or not is_inside_tree():
		return
	var profile := _vfx.shake_profile(effect_id)
	var delay := float(profile.get("delay", 0.0))
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(_apply_camera_shake.bind(effect_id))
	else:
		_apply_camera_shake(effect_id)

func _apply_camera_shake(effect_id: String) -> void:
	if _camera_shaker == null or not is_inside_tree():
		return
	var profile := _vfx.shake_profile(effect_id)
	var strength := float(profile.get("strength", 0.30))
	var settings_node := get_node_or_null("/root/GameSettings")
	if settings_node != null:
		strength *= clampf(float(settings_node.camera_shake_strength) / 100.0, 0.0, 1.0)
	if strength <= 0.0:
		return
	_camera_shaker.add_shake(strength, float(profile.get("duration", 0.22)))

# ---------------- Helpers ----------------

func _set_status(text: String) -> void:
	_status_label.text = text
	if _vis_status_label != null:
		_vis_status_label.text = text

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
