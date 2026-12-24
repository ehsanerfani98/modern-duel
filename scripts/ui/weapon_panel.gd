class_name WeaponPanel
extends Control
## Large, legible owner-only weapon / ammo / equipment readout.
## Painted on demand (set_view) so the idle dock costs no CPU redraws.

var accent := Color("2ed8ff")
var view: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_view(new_view: Dictionary, panel_accent: Color) -> void:
	view = new_view.duplicate(true)
	accent = panel_accent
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
	plate.shadow_color = Color(accent.r, accent.g, accent.b, 0.14)
	plate.shadow_size = 8
	draw_style_box(plate, Rect2(Vector2.ZERO, Vector2(w, h)))

	# Title on the left, weapon condition on the right.
	draw_string(normal, Vector2(16, 25), "تجهیزات عملیاتی", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.66, 0.82, 0.94, 0.95))
	var state := int(view.get("weapon_state", 0))
	var state_labels := {0: "سالم", 1: "آسیب‌دیده", 2: "دستکاری‌شده"}
	var state_colors := {0: Color("58f0b0"), 1: Color("ffd166"), 2: Color("ff607a")}
	var state_color: Color = state_colors.get(state, Color.WHITE)
	var state_text := "سلاح: %s" % str(state_labels.get(state, "سالم"))
	var state_w := normal.get_string_size(state_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(normal, Vector2(w - 16.0 - state_w, 25), state_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, state_color)
	draw_circle(Vector2(w - 16.0 - state_w - 12.0, 20.0), 3.8, state_color)
	draw_line(Vector2(16, 33), Vector2(w - 16, 33), Color(accent.r, accent.g, accent.b, 0.16), 1.0, true)

	# Big magazine pips.
	var ammo := int(view.get("ammo", 0))
	var capacity := clampi(int(view.get("magazine_capacity", 3)), 1, 6)
	var pip_x := 18.0
	var pip_y := 43.0
	for i in capacity:
		var loaded := i < ammo
		var c := Color("ffd166") if loaded else Color(0.36, 0.46, 0.57, 0.45)
		if loaded:
			draw_texture_rect(BaseVfx.soft_tex(), Rect2(pip_x + float(i) * 24.0 - 9.0, pip_y - 8.0, 32.0, 45.0), false, Color(1.0, 0.8, 0.32, 0.19))
		draw_rect(Rect2(pip_x + float(i) * 24.0, pip_y, 12.0, 29.0), c, true)
		draw_circle(Vector2(pip_x + float(i) * 24.0 + 6.0, pip_y), 6.0, c)
		draw_rect(Rect2(pip_x + float(i) * 24.0 + 2.0, pip_y + 2.0, 2.5, 24.0), Color(1, 1, 1, 0.24), true)

	# Ammo readout (left half) and visible equipment (right half).
	var ammo_text := "%s / %s" % [UiTheme.fa_number(ammo), UiTheme.fa_number(capacity)]
	draw_string(bold, Vector2(18, 96), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("ffe09a"))
	var ammo_w := bold.get_string_size(ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	draw_string(normal, Vector2(18.0 + ammo_w + 10.0, 93), "مهمات", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.66, 0.80, 0.92, 0.92))
	var equipment: Array = view.get("equipment", [])
	var equipment_text := "تجهیزات: —"
	if not equipment.is_empty():
		var names: Array[String] = []
		for item in equipment:
			names.append(StatusEffectManager.equipment_display_name(str(item)))
		equipment_text = "تجهیزات: %s" % "، ".join(names)
	equipment_text = _fit_text(equipment_text, normal, 14, maxf(80.0, w - 194.0))
	draw_string(normal, Vector2(176, 93), equipment_text, HORIZONTAL_ALIGNMENT_LEFT, w - 192, 14, Color(0.66, 0.82, 0.94, 0.94))

func _fit_text(text: String, font: Font, font_size: int, max_width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var result := text
	while result.length() > 2 and font.get_string_size(result + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
		result = result.left(result.length() - 1)
	return result + "…"
