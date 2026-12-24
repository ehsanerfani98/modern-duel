class_name WeaponPanel
extends Control
## Bottom-left owner-only weapon/ammo/equipment console of the battle HUD.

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
	var normal := get_theme_default_font()
	var bold := UiTheme.build_font_bold()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.10, 0.92)
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(1)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.34)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.12)
	sb.shadow_size = 9
	draw_style_box(sb, Rect2(0, 0, w, h))

	# Section title.
	draw_string(normal, Vector2(14, 20), "تجهیزات عملیاتی", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.56, 0.73, 0.87, 0.9))
	draw_line(Vector2(14, 27), Vector2(w - 14, 27), Color(accent.r, accent.g, accent.b, 0.16), 1.0)

	# Stylised sidearm illustration.
	var gun_center := Vector2(57, 58)
	var gun_col := Color(accent.r, accent.g, accent.b, 0.92)
	draw_texture_rect(BaseVfx.soft_tex(), Rect2(gun_center.x - 55, gun_center.y - 45, 110, 90), false, Color(accent.r, accent.g, accent.b, 0.15))
	var slide := PackedVector2Array([
		gun_center + Vector2(-35, -17), gun_center + Vector2(24, -17), gun_center + Vector2(37, -9),
		gun_center + Vector2(37, -2), gun_center + Vector2(-35, -2),
	])
	draw_colored_polygon(slide, Color(accent.r * 0.23 + 0.03, accent.g * 0.23 + 0.04, accent.b * 0.23 + 0.06, 0.97))
	draw_polyline(_closed(slide), Color(accent.r, accent.g, accent.b, 0.4), 6.0, true)
	draw_polyline(_closed(slide), gun_col, 1.8, true)
	var grip := PackedVector2Array([
		gun_center + Vector2(-23, -2), gun_center + Vector2(-1, -2), gun_center + Vector2(-8, 27), gun_center + Vector2(-30, 27),
	])
	draw_colored_polygon(grip, Color(accent.r * 0.18 + 0.03, accent.g * 0.18 + 0.03, accent.b * 0.18 + 0.05, 0.97))
	draw_polyline(_closed(grip), gun_col, 1.8, true)
	draw_polyline(PackedVector2Array([gun_center + Vector2(0, -3), gun_center + Vector2(3, 7), gun_center + Vector2(12, 7), gun_center + Vector2(15, -3)]), Color(accent.r, accent.g, accent.b, 0.7), 1.8, true)
	draw_line(gun_center + Vector2(-27, -10), gun_center + Vector2(23, -10), Color(0.75, 0.95, 1.0, 0.55), 1.5, true)
	draw_line(gun_center + Vector2(37, -6), gun_center + Vector2(47, -6), Color(accent.r, accent.g, accent.b, 0.9), 2.2, true)

	# Magazine pips.
	var ammo := int(view.get("ammo", 0))
	var capacity := int(view.get("magazine_capacity", 3))
	var pip_x := 118.0
	var pip_y := 46.0
	for i in capacity:
		var loaded := i < ammo
		var c := Color("ffd166") if loaded else Color(0.36, 0.46, 0.57, 0.45)
		if loaded:
			draw_texture_rect(BaseVfx.soft_tex(), Rect2(pip_x + float(i) * 19.0 - 8, pip_y - 10, 28, 34), false, Color(1.0, 0.8, 0.32, 0.17))
		draw_rect(Rect2(pip_x + float(i) * 19.0, pip_y, 9, 22), c, true)
		draw_circle(Vector2(pip_x + float(i) * 19.0 + 4.5, pip_y), 4.5, c)
	draw_string(bold, Vector2(117, 83), "%s / %s" % [UiTheme.fa_number(ammo), UiTheme.fa_number(capacity)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffe09a"))
	draw_string(normal, Vector2(158, 82), "مهمات", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.58, 0.73, 0.86, 0.82))

	# Weapon condition and visible equipment.
	var state := int(view.get("weapon_state", 0))
	var state_labels := {0: "سالم", 1: "آسیب‌دیده", 2: "دستکاری‌شده"}
	var state_colors := {0: Color("58f0b0"), 1: Color("ffd166"), 2: Color("ff607a")}
	var state_color: Color = state_colors.get(state, Color.WHITE)
	draw_circle(Vector2(18, 94), 3.2, state_color)
	draw_string(normal, Vector2(27, 98), "سلاح: %s" % str(state_labels.get(state, "سالم")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, state_color)

	var equipment: Array = view.get("equipment", [])
	var equipment_text := "تجهیزات: —"
	if not equipment.is_empty():
		var names: Array[String] = []
		for item in equipment:
			names.append(StatusEffectManager.equipment_display_name(str(item)))
		equipment_text = "تجهیزات: %s" % "، ".join(names)
	draw_string(normal, Vector2(14, h - 7), equipment_text, HORIZONTAL_ALIGNMENT_LEFT, w - 28, 11, Color(0.58, 0.73, 0.86, 0.86))

func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	if result.size() > 0:
		result.append(result[0])
	return result
