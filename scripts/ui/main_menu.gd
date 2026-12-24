extends Control
## Main menu screen.

signal navigate_requested(screen: String)

@onready var _preview_card: CardView = %PreviewCard
@onready var _start_button: Button = %StartButton
@onready var _vs_ai_button: Button = %VsAiButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton

func _ready() -> void:
	_preview_card.present(CardDB.get_by_id("aimed_shot").to_view_info())
	_start_button.pressed.connect(_on_local_pressed)
	_vs_ai_button.pressed.connect(_on_vs_ai_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit_button.pressed.connect(func() -> void: get_tree().quit())

func _on_local_pressed() -> void:
	GameSession.set_ai_mode(false)
	navigate_requested.emit("draft")

func _on_vs_ai_pressed() -> void:
	GameSession.set_ai_mode(true, 1)
	navigate_requested.emit("draft")

func _on_settings_pressed() -> void:
	navigate_requested.emit("settings")
