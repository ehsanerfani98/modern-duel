extends Control
## Final result screen (GDD section 13 / task 12.2).
## Announces the match winner and offers "مسابقه جدید" which returns to a
## fresh draft in the same local / versus-AI mode.

signal navigate_requested(screen: String)

@onready var _title_label: Label = %TitleLabel
@onready var _winner_label: Label = %WinnerLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _reason_label: Label = %ReasonLabel
@onready var _mode_label: Label = %ModeLabel
@onready var _new_match_button: Button = %NewMatchButton
@onready var _menu_button: Button = %MenuButton

func _ready() -> void:
	_new_match_button.pressed.connect(_on_new_match_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)
	_refresh_result()

func _refresh_result() -> void:
	var result := GameSession.match_result
	if result.is_empty():
		_title_label.text = "پایان مسابقه"
		_winner_label.text = "—"
		_score_label.text = "نتیجه‌ای برای نمایش ثبت نشده است."
		_reason_label.text = ""
		_mode_label.text = ""
		return
	var winner_name := str(result.get("winner_name", ""))
	if winner_name == "":
		winner_name = str(result.get("winner_id", ""))
	_title_label.text = "برنده مسابقه"
	_winner_label.text = winner_name
	var names: Array = result.get("player_names", [])
	var rounds_won: Array = result.get("rounds_won", [])
	var lines: Array[String] = []
	for i in mini(names.size(), rounds_won.size()):
		lines.append("%s — %s برد راند" % [str(names[i]), UiTheme.fa_number(int(rounds_won[i]))])
	if lines.is_empty():
		_score_label.text = ""
	else:
		_score_label.text = "\n".join(lines)
	var rounds_played := int(result.get("rounds_played", 0))
	var reason_text := str(result.get("last_round_reason_label", ""))
	if rounds_played > 0:
		var ending := "مسابقه در راند %s پایان یافت" % UiTheme.fa_number(rounds_played)
		if reason_text != "":
			ending += " — %s" % reason_text
		_reason_label.text = ending
	else:
		_reason_label.text = reason_text
	var mode_text := str(result.get("mode", "ai" if GameSession.is_ai_mode() else "local"))
	if mode_text == "ai":
		_mode_label.text = "حالت: انسان در برابر هوش مصنوعی"
	else:
		_mode_label.text = "حالت: دو بازیکن محلی"

func _on_new_match_pressed() -> void:
	GameSession.reset_for_new_match()
	navigate_requested.emit("draft")

func _on_menu_pressed() -> void:
	GameSession.reset_for_new_match()
	navigate_requested.emit("menu")
