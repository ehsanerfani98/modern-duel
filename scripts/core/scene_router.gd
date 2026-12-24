extends Control
class_name SceneRouter
## Root screen switcher: menu -> draft -> battle -> result.

const SCREENS := {
	"menu": preload("res://scenes/ui/MainMenu.tscn"),
	"draft": preload("res://scenes/ui/DraftScreen.tscn"),
	"battle": preload("res://scenes/ui/BattleScreen.tscn"),
	"result": preload("res://scenes/ui/ResultScreen.tscn"),
	"settings": preload("res://scenes/ui/SettingsScreen.tscn"),
}

var _current_screen: Control

func _ready() -> void:
	theme = UiTheme.build()
	goto("menu")

func goto(screen_id: String) -> void:
	if not SCREENS.has(screen_id):
		push_error("SceneRouter: unknown screen '%s'" % screen_id)
		return
	if _current_screen != null:
		_current_screen.queue_free()
		_current_screen = null
	var packed: PackedScene = SCREENS[screen_id]
	var screen: Control = packed.instantiate()
	if screen.has_signal("navigate_requested"):
		screen.navigate_requested.connect(goto)
	_current_screen = screen
	add_child(screen)
