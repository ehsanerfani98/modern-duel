class_name ResourcePanel
extends Control
## Large energy / deck / discard readout for the owner's bottom dock.
## Only a gentle ring pulse is animated (10 Hz throttle).

var accent := Color("2ed8ff")
var view: Dictionary = {}
var _time := 0.0
var _anim_accum := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func set_view(new_view: Dictionary, panel_accent: Color) -> void:
	view = new_view.duplicate(true)
	accent = panel_accent
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	if not visible:
		return
	_anim_accum += delta
	if _anim_accum >= 0.1:
		_anim_accum = fmod(_anim_accum, 0.1)
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 20.0 or h < 20.0:
		return
	var normal := get_theme_default_font()
	var bold := UiTheme.build_font_bold()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.03, 0.06, 0.10, 0.95)
	plate.set_corner_radius_all(16)
	plate.set_border_width_all(1)
	plate.border_color = Color(accent.r, accent.g, accent.b, 0.38)
	plate.shadow_color = Color(accent.r, accent.g, accent.b, 0.12)
	plate.shadow_size = 8
	draw_style_box(plate, Rect2(Vector2.ZERO, Vector2(w, h)))

	# Energy globe.
	var energy := int(view.get("energy", 0))
	var max_energy := maxi(1, int(view.get("max_energy", 3)))
	var center := Vector2(42, 49)
	var radius := 29.0
	draw_texture_rect(BaseVfx.soft_tex(), Rect2(center.x - radius * 2.0, center.y - radius * 2.0, radius * 4.0, radius * 4.0), false, Color(accent.r, accent.g, accent.b, 0.20))
	draw_circle(center, radius, Color(0.025, 0.065, 0.105, 1.0))
	draw_arc(center, radius, 0.0, TAU, 44, Color(0.26, 0.42, 0.56, 0.62), 3.4, true)
	var fraction := clampf(float(energy) / float(max_energy), 0.0, 1.0)
	if fraction > 0.0:
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * fraction, 44, accent, 4.2, true)
		draw_arc(center, radius + 4.0 + 1.2 * sin(_time * 3.0), -PI * 0.5, -PI * 0.5 + TAU * fraction, 44, Color(accent.r, accent.g, accent.b, 0.24), 2.0, true)
	_draw_bolt(center + Vector2(0, 1), radius * 0.55, UiTheme.ENERGY)

	# Big energy number and caption.
	draw_string(bold, Vector2(83, 41), "%s از %s" % [UiTheme.fa_number(energy), UiTheme.fa_number(max_energy)], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("ffe09a"))
	draw_string(normal, Vector2(84, 62), "انرژی این نوبت", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.67, 0.82, 0.94, 0.92))

	# Deck and discard row, large enough to read on a phone.
	var deck := int(view.get("deck_count", 0))
	var discard := int(view.get("discard_count", 0))
	var pile_text := "دسته %s   •   دورریز %s" % [UiTheme.fa_number(deck), UiTheme.fa_number(discard)]
	var ph := normal.get_string_size(pile_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(normal, Vector2(maxf(14.0, (w - ph) * 0.5), 96), pile_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.68, 0.84, 0.96, 0.96))

func _draw_bolt(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.18, -0.95) * radius,
		center + Vector2(-0.55, 0.10) * radius,
		center + Vector2(-0.05, 0.10) * radius,
		center + Vector2(-0.22, 0.95) * radius,
		center + Vector2(0.58, -0.18) * radius,
		center + Vector2(0.08, -0.18) * radius,
	]), color)
