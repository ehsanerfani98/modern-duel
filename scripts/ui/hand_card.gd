extends PanelContainer
class_name HandCard
## Compact card in the active player's hand (GDD section 10).
## Shows only public card data; the hand belongs to the active player.

signal card_clicked(card_id: String)

@onready var _title_label: Label = %TitleLabel
@onready var _cost_label: Label = %CostLabel
@onready var _kind_label: Label = %KindLabel
@onready var _damage_label: Label = %DamageLabel
@onready var _effect_label: Label = %EffectLabel

var card_id := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	for child in find_children("*", "Control", true, false):
		var control := child as Control
		if control != null:
			control.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card_clicked.emit(card_id)
		accept_event()

func present(info: Dictionary) -> void:
	card_id = str(info.get("card_id", ""))
	_title_label.text = str(info.get("title", ""))
	_cost_label.text = "هزینه: %s" % UiTheme.fa_number(int(info.get("cost", 0)))
	_kind_label.text = str(info.get("kind_label", ""))
	var damage := str(info.get("damage_text", ""))
	_damage_label.text = damage
	_damage_label.visible = damage != ""
	_effect_label.text = str(info.get("effect_text", ""))
	var kind: int = info.get("kind", CardIcon.Kind.ATTACK)
	var accent := UiTheme.type_color(kind)
	_kind_label.add_theme_color_override("font_color", accent)
	_damage_label.add_theme_color_override("font_color", accent)
	_cost_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	add_theme_stylebox_override("panel", UiTheme.flat_style(UiTheme.PANEL, 14, 2, accent, 0, 0))

## Unplayable cards stay tappable but look faded; the screen explains why.
func set_playable(playable: bool) -> void:
	modulate = Color(1, 1, 1, 1) if playable else Color(0.62, 0.66, 0.75, 0.55)
