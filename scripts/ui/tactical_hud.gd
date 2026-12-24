class_name TacticalHud
extends Control
## Neon combatant header for the landscape battle screen. Pure vector drawing:
## hex portrait, name, health bar, energy, deck count and status pills.

const STATUS_COLORS := {
	"marked": Color("ffb84a"),
	"wounded": Color("ff667d"),
	"stunned": Color("c18bff"),
	"covered": Color("4fbcff"),
	"poisoned": Color("69ee98"),
	"exposed": Color("ff8b4a"),
}

var accent := Color("2ed8ff")
var side := 0
## 0 = blue/cyan duelist, 1 = red/pink duelist (also selects the portrait style).
var portrait_style := 0
var view: Dictionary = {}
var is_active := false
var _time := 0.0
var _hp_shown := 20.0
var _anim_accum := 0.0

func configure(hud_accent: Color, hud_side: int, style: int) -> void:
	accent = hud_accent
	side = hud_side
	portrait_style = style
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func set_view(new_view: Dictionary, active: bool) -> void:
	view = new_view.duplicate(true)
	is_active = active
	var hp := float(view.get("hp", 0))
	if absf(hp - _hp_shown) > 6.0:
		_hp_shown = hp
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	var hp_target := float(view.get("hp", 0))
	if absf(_hp_shown - hp_target) >= 0.03:
		_hp_shown = lerpf(_hp_shown, hp_target, 1.0 - exp(-9.0 * delta))
		if absf(_hp_shown - hp_target) < 0.03:
			_hp_shown = hp_target
		_anim_accum = 0.0
		queue_redraw()
		return
	_hp_shown = hp_target
	# Only the active team frame (and a critical-health pulse) needs animation.
	# Idle HUDs are static and avoid a full vector repaint every display frame.
	var frac := hp_target / maxf(1.0, float(view.get("max_hp", 20)))
	if is_active or frac < 0.3:
		_anim_accum += delta
		if _anim_accum >= 0.05:
			_anim_accum = fmod(_anim_accum, 0.05)
			queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var normal_font := get_theme_default_font()
	var bold_font := UiTheme.build_font_bold()
	var right := side == 1
	var pulse := 0.82 + 0.18 * sin(_time * 2.4 + float(side) * 1.7)
	var active_mul := 1.0 if is_active else 0.72
	var rect := Rect2(Vector2.ZERO, Vector2(w, h))

	# --- Glass plate with a soft neon rim ---
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.035, 0.065, 0.115, 0.93)
	plate.set_corner_radius_all(16)
	plate.set_border_width_all(1)
	plate.border_color = Color(accent.r, accent.g, accent.b, 0.42 * active_mul + 0.1)
	plate.shadow_color = Color(accent.r, accent.g, accent.b, (0.18 + (0.1 * pulse if is_active else 0.0)) * active_mul)
	plate.shadow_size = 12
	draw_style_box(plate, rect)

	# Angular corner cuts / accent rails.
	var rail_color := Color(accent.r, accent.g, accent.b, 0.8 * active_mul)
	var corner := 20.0
	if right:
		draw_line(Vector2(w - corner - 28, h - 1), Vector2(w - 5, h - 1), rail_color, 2.0, true)
		draw_line(Vector2(w - 80, 1), Vector2(w - 14, 1), Color(accent.r, accent.g, accent.b, 0.45), 1.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(w - 164, 0), Vector2(w - 130, 0), Vector2(w - 162, h), Vector2(w - 196, h)]), Color(accent.r, accent.g, accent.b, 0.035))
	else:
		draw_line(Vector2(5, h - 1), Vector2(corner + 28, h - 1), rail_color, 2.0, true)
		draw_line(Vector2(14, 1), Vector2(80, 1), Color(accent.r, accent.g, accent.b, 0.45), 1.5, true)
		draw_colored_polygon(PackedVector2Array([Vector2(130, 0), Vector2(164, 0), Vector2(196, h), Vector2(162, h)]), Color(accent.r, accent.g, accent.b, 0.035))

	# --- Hex portrait ---
	var portrait_center := Vector2(w - 48.0 if right else 48.0, h * 0.5)
	_draw_hex_portrait(portrait_center, 38.0)

	# Content region between portrait and opposite edge.
	var content_left := 16.0 if right else 102.0
	var content_right := w - 102.0 if right else w - 18.0
	var content_w := content_right - content_left
	var name_text := str(view.get("display_name", ""))
	var name_size := 23
	var name_color := Color(0.94, 0.98, 1.0, 1.0) if is_active else Color(0.82, 0.89, 0.97, 0.9)
	draw_string(bold_font, Vector2(content_left if not right else content_left, 25.0) if not right else Vector2(content_right - bold_font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x, 25.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, name_color)

	# --- Energy and deck chips on the name row (mirrored) ---
	var energy := int(view.get("energy", 0))
	var max_energy := int(view.get("max_energy", 3))
	var deck_count := int(view.get("deck_count", 0))
	var chip_y := 19.0
	if right:
		_draw_bolt(Vector2(content_left + 8, chip_y), 10.0, UiTheme.ENERGY)
		draw_string(bold_font, Vector2(content_left + 21, chip_y + 6), "%s/%s" % [UiTheme.fa_number(energy), UiTheme.fa_number(max_energy)], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.ENERGY)
		_draw_deck_icon(Vector2(content_left + 83, chip_y + 1), 0.82, Color("8fc8f5"))
		draw_string(bold_font, Vector2(content_left + 100, chip_y + 6), UiTheme.fa_number(deck_count), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("a9d8fb"))
	else:
		var energy_text := "%s/%s" % [UiTheme.fa_number(energy), UiTheme.fa_number(max_energy)]
		var e_tw := bold_font.get_string_size(energy_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(bold_font, Vector2(content_right - e_tw, 25.0), energy_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.ENERGY)
		_draw_bolt(Vector2(content_right - e_tw - 13, chip_y), 10.0, UiTheme.ENERGY)
		var d_text := UiTheme.fa_number(deck_count)
		var d_tw := bold_font.get_string_size(d_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(bold_font, Vector2(content_right - e_tw - 36 - d_tw, 25.0), d_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("a9d8fb"))
		_draw_deck_icon(Vector2(content_right - e_tw - 57, chip_y + 1), 0.82, Color("8fc8f5"))

	# --- HP bar (slanted end caps, cyan left / red right are mirrored) ---
	var bar_y := 34.0
	var bar_h := 11.0
	var bar_rect := Rect2(content_left, bar_y, content_w, bar_h)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.035, 0.075, 0.12, 0.98)
	track.set_corner_radius_all(5)
	track.set_border_width_all(1)
	track.border_color = Color(0.42, 0.56, 0.75, 0.35)
	draw_style_box(track, bar_rect)
	var max_hp := maxf(1.0, float(view.get("max_hp", 20)))
	var frac := clampf(_hp_shown / max_hp, 0.0, 1.0)
	if frac > 0.0:
		var fill_w := (content_w - 2.0) * frac
		var fill_rect := Rect2(content_left + 1.0, bar_y + 1.0, fill_w, bar_h - 2.0)
		if right:
			fill_rect.position.x = content_right - 1.0 - fill_w
		var fill_color := accent
		if frac < 0.3:
			fill_color = fill_color.lerp(Color("ff4766"), 0.35 + 0.2 * sin(_time * 9.0))
		# Soft bloom behind the bar.
		draw_rect(fill_rect.grow_individual(3.0, 4.0, 3.0, 4.0), Color(fill_color.r, fill_color.g, fill_color.b, 0.10), true)
		var fill_box := StyleBoxFlat.new()
		fill_box.bg_color = fill_color
		fill_box.set_corner_radius_all(4)
		draw_style_box(fill_box, fill_rect)
		draw_rect(Rect2(fill_rect.position + Vector2(2.0, 1.0), Vector2(maxf(0.0, fill_rect.size.x - 4.0), 3.0)), Color(1, 1, 1, 0.24), true)

	# HP numbers.
	var hp_num := "%s / %s" % [UiTheme.fa_number(int(round(_hp_shown))), UiTheme.fa_number(int(max_hp))]
	var hp_size := 17
	var hp_w := bold_font.get_string_size(hp_num, HORIZONTAL_ALIGNMENT_LEFT, -1, hp_size).x
	var hp_color := Color(0.90, 0.97, 1.0, 0.96)
	var hp_pos_x := content_left if not right else content_right - hp_w
	draw_string(bold_font, Vector2(hp_pos_x, 62.0), hp_num, HORIZONTAL_ALIGNMENT_LEFT, -1, hp_size, hp_color)
	var rounds := int(view.get("rounds_won", 0))
	if rounds > 0:
		var round_text := "%s برد راند" % UiTheme.fa_number(rounds)
		var rw := normal_font.get_string_size(round_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var rx := hp_pos_x + hp_w + 12.0 if not right else hp_pos_x - rw - 12.0
		draw_string(normal_font, Vector2(rx, 60.0), round_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.82, 0.44, 0.9))

	# Status pills (and shield) along the lower row.
	var statuses: Dictionary = view.get("statuses", {})
	var status_x := content_right if right else content_left
	var pill_y := 68.0
	var shield := int(view.get("shield", 0))
	if shield > 0:
		var shield_w := _draw_pill(status_x, pill_y, "سپر %s" % UiTheme.fa_number(shield), Color("5fd6ff"), normal_font, true)
		status_x += (-shield_w - 6.0) if right else (shield_w + 6.0)
	var pill_count := 0
	for status_id in CardData.STATUS_IDS:
		if not statuses.has(status_id):
			continue
		if pill_count >= 3:
			break
		var turns := int(statuses[status_id])
		var label := "%s %s" % [StatusEffectManager.display_name(status_id), UiTheme.fa_number(turns)]
		var col: Color = STATUS_COLORS.get(status_id, accent)
		var pill_w := _draw_pill(status_x, pill_y, label, col, normal_font, true)
		status_x += (-pill_w - 6.0) if right else (pill_w + 6.0)
		pill_count += 1
	# Empty status rows stay deliberately quiet so the portrait and health bar lead.

func _draw_pill(anchor_x: float, y: float, text: String, color: Color, font: Font, align_right: bool) -> float:
	var fs := 14
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pill_w := tw + 20.0
	var x := anchor_x
	if align_right:
		x = anchor_x - pill_w
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r, color.g, color.b, 0.12)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(1)
	sb.border_color = Color(color.r, color.g, color.b, 0.65)
	draw_style_box(sb, Rect2(x, y, pill_w, 22.0))
	draw_string(font, Vector2(x + 10.0, y + 16.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(color.r, color.g, color.b, 0.98))
	return pill_w

func _draw_bolt(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.18, -0.95) * radius,
		center + Vector2(-0.55, 0.10) * radius,
		center + Vector2(-0.05, 0.10) * radius,
		center + Vector2(-0.22, 0.95) * radius,
		center + Vector2(0.58, -0.18) * radius,
		center + Vector2(0.08, -0.18) * radius,
	])
	draw_colored_polygon(pts, color)

func _draw_deck_icon(center: Vector2, scale_factor: float, color: Color) -> void:
	var w := 18.0 * scale_factor
	var h := 22.0 * scale_factor
	var back := PackedVector2Array([
		center + Vector2(-w * 0.5 + 3, -h * 0.5),
		center + Vector2(w * 0.5 + 3, -h * 0.5),
		center + Vector2(w * 0.5 + 3, h * 0.5 - 3),
		center + Vector2(-w * 0.5 + 3, h * 0.5 - 3),
	])
	var front := PackedVector2Array([
		center + Vector2(-w * 0.5, -h * 0.5 + 2),
		center + Vector2(w * 0.5, -h * 0.5 + 2),
		center + Vector2(w * 0.5, h * 0.5),
		center + Vector2(-w * 0.5, h * 0.5),
	])
	draw_polyline(_closed_poly(back), Color(color.r, color.g, color.b, 0.38), 1.4, true)
	draw_colored_polygon(front, Color(color.r, color.g, color.b, 0.16))
	draw_polyline(_closed_poly(front), color, 1.7, true)
	draw_line(center + Vector2(-w * 0.22, -h * 0.16), center + Vector2(w * 0.22, -h * 0.16), Color(color.r, color.g, color.b, 0.8), 1.4, true)

func _closed_poly(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	if result.size() > 0:
		result.append(result[0])
	return result

func _draw_hex_portrait(center: Vector2, radius: float) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(center + Vector2.from_angle(-PI * 0.5 + float(i) * TAU / 6.0) * radius)
	draw_colored_polygon(pts, Color(0.035, 0.07, 0.12, 1.0))
	draw_polyline(_closed_poly(pts), Color(accent.r, accent.g, accent.b, 0.22), 8.0, true)
	draw_polyline(_closed_poly(pts), Color(accent.r, accent.g, accent.b, 0.95), 2.0, true)
	# Inner portrait border.
	var inner := PackedVector2Array()
	for i in 6:
		inner.append(center + Vector2.from_angle(-PI * 0.5 + float(i) * TAU / 6.0) * (radius - 6.0))
	draw_polyline(_closed_poly(inner), Color(accent.r, accent.g, accent.b, 0.3), 1.0, true)

	# Shoulders / bust.
	if portrait_style == 0:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-29, 30), center + Vector2(-25, 14), center + Vector2(-11, 4),
			center + Vector2(11, 4), center + Vector2(25, 14), center + Vector2(29, 30),
		]), Color("102b44"))
		draw_polyline(PackedVector2Array([center + Vector2(-29, 29), center + Vector2(-25, 14), center + Vector2(-11, 4), center + Vector2(11, 4), center + Vector2(25, 14), center + Vector2(29, 29)]), Color(accent.r, accent.g, accent.b, 0.72), 1.5, true)
		# Collar V.
		draw_polyline(PackedVector2Array([center + Vector2(-10, 5), center + Vector2(0, 18), center + Vector2(10, 5)]), Color(accent.r, accent.g, accent.b, 0.85), 1.8, true)
		# Neck and face.
		draw_rect(Rect2(center + Vector2(-5, -3), Vector2(10, 10)), Color("1b465c"))
		draw_circle(center + Vector2(0, -16), 13.0, Color("28566d"))
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-15, -18), center + Vector2(-12, -30), center + Vector2(-3, -35),
			center + Vector2(8, -34), center + Vector2(15, -25), center + Vector2(13, -19),
			center + Vector2(8, -25), center + Vector2(-1, -27), center + Vector2(-8, -22),
		]), Color("071423"))
		draw_line(center + Vector2(-7, -25), center + Vector2(2, -30), Color(accent.r, accent.g, accent.b, 0.8), 1.6, true)
		# Glowing eye visor.
		draw_line(center + Vector2(-4, -16), center + Vector2(9, -17), Color("c6f6ff"), 2.2, true)
	else:
		# Hooded Wraith silhouette.
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-30, 31), center + Vector2(-25, 15), center + Vector2(-19, -8),
			center + Vector2(-14, -28), center + Vector2(-4, -39), center + Vector2(11, -36),
			center + Vector2(24, -23), center + Vector2(27, 1), center + Vector2(25, 15), center + Vector2(30, 31),
		]), Color("32101f"))
		draw_polyline(PackedVector2Array([center + Vector2(-30, 30), center + Vector2(-25, 15), center + Vector2(-19, -8), center + Vector2(-14, -28), center + Vector2(-4, -39), center + Vector2(11, -36), center + Vector2(24, -23), center + Vector2(27, 1), center + Vector2(25, 15), center + Vector2(30, 30)]), Color(accent.r, accent.g, accent.b, 0.9), 1.8, true)
		# Mask opening.
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-13, -24), center + Vector2(-2, -30), center + Vector2(12, -24),
			center + Vector2(15, -10), center + Vector2(8, 5), center + Vector2(-3, 9), center + Vector2(-13, 0),
		]), Color("100810"))
		draw_polyline(PackedVector2Array([center + Vector2(-13, -24), center + Vector2(-2, -30), center + Vector2(12, -24), center + Vector2(15, -10), center + Vector2(8, 5), center + Vector2(-3, 9), center + Vector2(-13, 0), center + Vector2(-13, -24)]), Color(accent.r, accent.g, accent.b, 0.55), 1.2, true)
		# Twin red visor eyes.
		draw_line(center + Vector2(-9, -15), center + Vector2(-1, -11), Color("ff6a7e"), 3.0, true)
		draw_line(center + Vector2(4, -11), center + Vector2(12, -16), Color("ff6a7e"), 3.0, true)
		draw_circle(center + Vector2(-5, -13), 1.5, Color("ffe8e8"))
		draw_circle(center + Vector2(8, -13), 1.5, Color("ffe8e8"))
		# Armor plates on shoulders.
		draw_line(center + Vector2(-24, 19), center + Vector2(-8, 9), Color(accent.r, accent.g, accent.b, 0.65), 2.0, true)
		draw_line(center + Vector2(24, 19), center + Vector2(8, 9), Color(accent.r, accent.g, accent.b, 0.65), 2.0, true)
