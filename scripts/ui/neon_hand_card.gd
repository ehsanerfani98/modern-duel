class_name NeonHandCard
extends Control
## Large glowing operative-tool card used by the landscape battle hand fan.
## It is purely presentational; BattleScreen remains the single input authority.

signal hovered(card_id: String)
signal activated(card_id: String)

const CARD_SIZE := Vector2(176, 244)

var card_id := ""
var accent := Color("2ed8ff")
var kind := 0
var playable := true
var selected := false
var _info := {}
var _text := ""
var _target := 0
var _damage_text := ""

func _ready() -> void:
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	pivot_offset = CARD_SIZE * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: hovered.emit(card_id))
	queue_redraw()

func present(card: CardData, is_playable: bool) -> void:
	card_id = card.id
	kind = card.type
	accent = UiTheme.type_color(card.type)
	_info = card.to_view_info()
	_text = card.text
	_target = card.target
	_damage_text = card.damage_text()
	playable = is_playable
	queue_redraw()

func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		activated.emit(card_id)
		accept_event()

func _draw() -> void:
	var w := CARD_SIZE.x
	var h := CARD_SIZE.y
	var alpha := 1.0 if playable else 0.55
	var bold := UiTheme.build_font_bold()
	var normal := get_theme_default_font()
	var dim_accent := Color(accent.r, accent.g, accent.b, alpha)
	var aura_alpha := (0.42 if selected else 0.25) * alpha

	# Outer bloom halo.
	draw_texture_rect(BaseVfx.soft_tex(), Rect2(-25, -20, w + 50, h + 44), false, Color(accent.r, accent.g, accent.b, 0.10 * alpha + (0.10 if selected else 0.0)))

	# Dark glass card plate with a type-coloured neon rail.
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.028, 0.05, 0.09, 0.985)
	plate.set_corner_radius_all(18)
	plate.set_border_width_all(3 if selected else 2)
	plate.border_color = Color(accent.r, accent.g, accent.b, alpha)
	plate.shadow_color = Color(accent.r, accent.g, accent.b, aura_alpha)
	plate.shadow_size = 22 if selected else 12
	plate.shadow_offset = Vector2(0, 3)
	draw_style_box(plate, Rect2(0, 0, w, h))

	# Inner luminous frame line and type gradient.
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(accent.r * 0.10, accent.g * 0.10, accent.b * 0.10, 0.38 * alpha)
	inner.set_corner_radius_all(14)
	inner.set_border_width_all(1)
	inner.border_color = Color(accent.r, accent.g, accent.b, 0.18 * alpha)
	draw_style_box(inner, Rect2(5, 5, w - 10, h - 10))
	_draw_clipped_corner_glow(w, h, accent, alpha)
	draw_line(Vector2(18, 137), Vector2(w - 18, 137), Color(accent.r, accent.g, accent.b, 0.34 * alpha), 1.0)

	# Cost badge.
	var cost := int(_info.get("cost", 0))
	var badge_center := Vector2(28, 28)
	draw_circle(badge_center, 20.0, Color(0.025, 0.045, 0.075, 0.98))
	draw_arc(badge_center, 20.0, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.94 * alpha), 2.4, true)
	draw_arc(badge_center, 23.5, -0.9, 0.15, 12, Color(accent.r, accent.g, accent.b, 0.35 * alpha), 1.2, true)
	var cost_text := UiTheme.fa_number(cost)
	var cw := bold.get_string_size(cost_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(bold, Vector2(badge_center.x - cw * 0.5, badge_center.y + 8.0), cost_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.91, 0.60, alpha))

	# Target cue in the opposite corner.
	var target_text := "حریف" if _target == CardData.Target.ENEMY else ("خود" if _target == CardData.Target.SELF else "")
	if target_text != "":
		var tw := normal.get_string_size(target_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(normal, Vector2(w - 17 - tw, 25), target_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.70, 0.85, 0.97, 0.92 * alpha))

	# Holographic class glyph with soft bloom.
	var glyph_center := Vector2(w * 0.5, 81.0)
	draw_texture_rect(BaseVfx.soft_tex(), Rect2(glyph_center.x - 58, glyph_center.y - 58, 116, 116), false, Color(accent.r, accent.g, accent.b, 0.18 * alpha))
	draw_arc(glyph_center, 36.0, 0.0, TAU, 40, Color(accent.r, accent.g, accent.b, 0.18 * alpha), 1.4, true)
	_draw_glyph(glyph_center, 29.0, Color(accent.r, accent.g, accent.b, 0.96 * alpha), Color(0.03, 0.055, 0.09, 0.98))

	# Kind label.
	var kind_text := str(_info.get("kind_label", ""))
	var kw := normal.get_string_size(kind_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(normal, Vector2((w - kw) * 0.5, 128.0), kind_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(accent.r, accent.g, accent.b, 0.98 * alpha))

	# Card name, fitted to width.
	var title_text := str(_info.get("title", ""))
	var title_size := 22
	while title_size > 15 and bold.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > w - 22:
		title_size -= 1
	var title_w := bold.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	draw_string(bold, Vector2((w - title_w) * 0.5, 162.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, Color(0.94, 0.98, 1.0, alpha))

	# Damage / role stripe.
	var stripe_text := _damage_text
	var stripe_color := Color(1.0, 0.84, 0.45, alpha)
	if stripe_text == "":
		stripe_text = "ابزار عملیاتی" if kind != CardData.Type.SUPPORT else "پشتیبانی میدانی"
		stripe_color = Color(accent.r, accent.g, accent.b, 0.95 * alpha)
	var sw := bold.get_string_size(stripe_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(bold, Vector2((w - sw) * 0.5, 187.0), stripe_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, stripe_color)

	# Larger, readable description lines (three lines fit the taller card).
	var lines := _wrap_text(_text, normal, 13, w - 22.0, 3)
	var ly := 205.0
	for line in lines:
		var lw := normal.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(normal, Vector2((w - lw) * 0.5, ly), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.73, 0.85, 0.96, 0.94 * alpha))
		ly += 14.5

	# Selection top highlight.
	if selected:
		draw_arc(Vector2(w * 0.5, 0), w * 0.38, PI * 0.28, PI * 0.72, 24, Color(accent.r, accent.g, accent.b, 0.95), 2.6, true)

func _draw_clipped_corner_glow(w: float, h: float, color: Color, alpha: float) -> void:
	# Small tech corner ticks.
	var c := Color(color.r, color.g, color.b, 0.8 * alpha)
	var l := 12.0
	draw_line(Vector2(4, 22), Vector2(4, 4), Color(c.r, c.g, c.b, c.a * 0.6), 1.6, true)
	draw_line(Vector2(4, 4), Vector2(22, 4), Color(c.r, c.g, c.b, c.a * 0.6), 1.6, true)
	draw_line(Vector2(w - 22, h - 4), Vector2(w - 4, h - 4), Color(c.r, c.g, c.b, c.a * 0.5), 1.6, true)
	draw_line(Vector2(w - 4, h - 4), Vector2(w - 4, h - 22), Color(c.r, c.g, c.b, c.a * 0.5), 1.6, true)

func _draw_glyph(c: Vector2, r: float, color: Color, ink: Color) -> void:
	match kind:
		CardData.Type.ATTACK:
			# Sharp energy blade.
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-r * 0.80, r * 0.65), c + Vector2(-r * 0.20, -r * 0.90),
				c + Vector2(r * 0.08, -r * 0.22), c + Vector2(r * 0.52, -r * 0.56),
				c + Vector2(r * 0.20, r * 0.10), c + Vector2(r * 0.88, -r * 0.02),
				c + Vector2(-r * 0.10, r * 0.58),
			]), color)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.28, r * 0.38), c + Vector2(-r * 0.02, -r * 0.20), c + Vector2(r * 0.14, r * 0.28)]), ink)
		CardData.Type.DEFENSE:
			var shield := PackedVector2Array([
				c + Vector2(-r * 0.82, -r * 0.78), c + Vector2(r * 0.82, -r * 0.78),
				c + Vector2(r * 0.72, r * 0.08), c + Vector2(0, r * 0.98), c + Vector2(-r * 0.72, r * 0.08),
			])
			draw_colored_polygon(shield, color)
			var inner := PackedVector2Array()
			for p in shield:
				inner.append(c + (p - c) * 0.58)
			draw_colored_polygon(inner, ink)
			draw_line(c + Vector2(0, -r * 0.42), c + Vector2(0, r * 0.42), Color(color.r, color.g, color.b, 0.8), 2.0, true)
		CardData.Type.TACTICAL:
			draw_arc(c, r * 0.67, 0.0, TAU, 30, color, 3.4, true)
			draw_arc(c, r * 0.30, 0.0, TAU, 20, color, 2.0, true)
			draw_circle(c, r * 0.12, color)
			for i in 4:
				var dir := Vector2.RIGHT.rotated(TAU * float(i) / 4.0)
				draw_line(c + dir * r * 0.40, c + dir * r * 1.05, color, 3.0, true)
		CardData.Type.TRICK:
			var diamond := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.78, 0), c + Vector2(0, r), c + Vector2(-r * 0.78, 0)])
			draw_colored_polygon(diamond, color)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.48), c + Vector2(r * 0.38, 0), c + Vector2(0, r * 0.48), c + Vector2(-r * 0.38, 0)]), ink)
			draw_circle(c, r * 0.2, color)
		CardData.Type.EQUIPMENT:
			var hex := PackedVector2Array()
			for i in 6:
				hex.append(c + Vector2.from_angle(PI / 6.0 + float(i) * TAU / 6.0) * r)
			draw_colored_polygon(hex, color)
			draw_circle(c, r * 0.35, ink)
			draw_circle(c, r * 0.15, color)
		CardData.Type.SUPPORT:
			draw_circle(c, r * 0.95, color)
			draw_rect(Rect2(c - Vector2(r * 0.62, r * 0.2), Vector2(r * 1.24, r * 0.4)), ink)
			draw_rect(Rect2(c - Vector2(r * 0.2, r * 0.62), Vector2(r * 0.4, r * 1.24)), ink)

func _wrap_text(text: String, font: Font, font_size: int, max_width: float, max_lines: int) -> Array[String]:
	var lines: Array[String] = []
	if text.strip_edges() == "":
		return lines
	# Prefer explicit sentence segments, then word-wrap.
	var current := ""
	for raw_word in text.replace("\n", " ").split(" ", false):
		var word := str(raw_word)
		var candidate := word if current == "" else current + " " + word
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
			current = candidate
		else:
			if current != "":
				lines.append(current)
			if lines.size() >= max_lines:
				break
			current = word
			# Hard-split a single overlong word.
			while font.get_string_size(current, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width and current.length() > 1:
				var cut := current.length() - 1
				while cut > 1 and font.get_string_size(current.substr(0, cut), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
					cut -= 1
				lines.append(current.substr(0, cut))
				current = current.substr(cut)
				if lines.size() >= max_lines:
					break
	if current != "" and lines.size() < max_lines:
		lines.append(current)
	elif current != "" and not lines.is_empty():
		lines[-1] = lines[-1] + "…"
	return lines
