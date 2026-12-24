extends PanelContainer
class_name CardView
## Visual card widget. CardData maps onto present() through to_view_info().

signal card_clicked(card_id: String)

@onready var _cost_label: Label = %CostLabel
@onready var _title_label: Label = %TitleLabel
@onready var _kind_label: Label = %KindLabel
@onready var _icon: CardIcon = %Icon
@onready var _damage_label: Label = %DamageLabel
@onready var _effect_label: Label = %EffectLabel

var card_id := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Child controls must not consume clicks that belong to the card.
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
	var kind: int = info.get("kind", CardIcon.Kind.ATTACK)
	var accent := UiTheme.type_color(kind)
	_icon.kind = kind as CardIcon.Kind
	_cost_label.text = str(info.get("cost", 0))
	_title_label.text = str(info.get("title", ""))
	_kind_label.text = str(info.get("kind_label", ""))
	_kind_label.add_theme_color_override("font_color", accent)
	_damage_label.text = str(info.get("damage_text", ""))
	_damage_label.visible = _damage_label.text != ""
	_damage_label.add_theme_color_override("font_color", accent)
	_effect_label.text = str(info.get("effect_text", ""))
	add_theme_stylebox_override("panel", UiTheme.card_style(accent))
