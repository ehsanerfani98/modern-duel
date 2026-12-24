extends Control
## Temporary placeholder screen used until later phases fill it in.

signal navigate_requested(screen: String)

@export var heading := ""
@export var body := ""
@export var back_target := "menu"
@export var next_target := ""
@export var next_label := "ادامه (موقت)"

@onready var _heading_label: Label = %HeadingLabel
@onready var _body_label: Label = %BodyLabel
@onready var _back_button: Button = %BackButton

func _ready() -> void:
	_heading_label.text = heading
	_body_label.text = body
	_back_button.pressed.connect(func() -> void: navigate_requested.emit(back_target))
	var next_button := get_node_or_null("%NextButton") as Button
	if next_button != null:
		if next_target == "":
			next_button.queue_free()
		else:
			next_button.text = next_label
			next_button.pressed.connect(func() -> void: navigate_requested.emit(next_target))
