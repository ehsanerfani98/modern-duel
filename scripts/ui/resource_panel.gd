class_name ResourcePanel
extends Control
## Bottom-left energy orb + deck/discard counters for the controlling player.

var accent := Color("2ed8ff")
var view: Dictionary = {}
var _time := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func set_view(new_view: Dictionary, panel_accent: Color) -> void:
	view = new_view.duplicate(true)
	accent = panel_accent
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	if visible:
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var normal := get_theme_default_font()
	var bold := UiTheme.build_font_bold()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.10, 0.92)
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(1)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.34)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.10)
	sb.shadow_size = 8
	draw_style_box(sb, Rect2(0, 0, w, h))

	# Energy globe.
	var energy := int(view.get("energy", 0))
	var max_energy := maxi(1, int(view.get("max_energy", 3)))
	var center := Vector2(35, h * 0.5)
	var radius := minf(26.0, h * 0.5 - 7.0)
	draw_texture_rect(BaseVfx.soft_tex(), Rect2(center.x - radius * 2.0, center.y - radius * 2.0, radius * 4.0, radius * 4.0), false, Color(accent.r, accent.g, accent.b, 0.20))
	draw_circle(center, radius, Color(0.025, 0.065, 0.105, 1.0))
	draw_arc(center, radius, 0.0, TAU, 44, Color(0.26, 0.42, 0.56, 0.55), 3.0, true)
	var fraction := clampf(float(energy) / float(max_energy), 0.0, 1.0)
	if fraction > 0.0:
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * fraction, 44, accent, 3.8, true)
		draw_arc(center, radius + 4.0 + 1.2 * sin(_time * 3.0), -PI * 0.5, -PI * 0.5 + TAU * fraction, 44, Color(accent.r, accent.g, accent.b, 0.22), 2.0, true)
	_draw_bolt(center + Vector2(0, 1), radius * 0.55, UiTheme.ENERGY)
	draw_string(bold, Vector2(72, 26), "%s از %s" % [UiTheme.fa_number(energy), UiTheme.fa_number(max_energy)], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("ffe09a"))
	draw_string(normal, Vector2(73, 42), "انرژی این نوبت", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.58, 0.73, 0.86, 0.84))

	# Deck and discard counters.
	var deck := int(view.get("deck_count", 0))
	var discard := int(view.get("discard_count", 0))
	_draw_stack_icon(Vector2(82, 55), Color("8fc8f5"))
	draw_string(normal, Vector2(95, h - 8), "%s دسته" % UiTheme.fa_number(deck), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a9d8fb"))
	_draw_stack_icon(Vector2(153, 55), Color("ff9dbf"))
	draw_string(normal, Vector2(166, h - 8), "%s دورریز" % UiTheme.fa_number(discard), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("efb8cc"))

func _draw_stack_icon(center: Vector2, color: Color) -> void:
	for i in 3:
		var off := Vector2(float(i) * 2.0, -float(i) * 2.0)
		var pts := PackedVector2Array([
			center + off + Vector2(-6, -7), center + off + Vector2(6, -7),
			center + off + Vector2(6, 7), center + off + Vector2(-6, 7),
		])
		draw_colored_polygon(pts, Color(color.r, color.g, color.b, 0.10 + (0.11 if i == 2 else 0.0)))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(color.r, color.g, color.b, 0.78), 1.25, true)

func _draw_bolt(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.18, -0.95) * radius, center + Vector2(-0.55, 0.10) * radius,
		center + Vector2(-0.05, 0.10) * radius, center + Vector2(-0.22, 0.95) * radius,
		center + Vector2(0.58, -0.18) * radius, center + Vector2(0.08, -0.18) * radius,
	])
	draw_colored_polygon(pts, color)
