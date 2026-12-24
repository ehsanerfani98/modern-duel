class_name ArenaMarker
extends Node2D
## Top-down unit marker (player / enemy) with HP bar, aim arrow and shield ring.

var team_color := Color(0.3, 0.85, 1.0)
var max_hp := 100.0
var hp := 100.0
var alive := true
var facing := 0.0
var shield_time := 0.0
var shield_max := 2.0
var radius := 26.0

var _hp_shown := 100.0
var _flash := 0.0
var _time := 0.0

func _ready() -> void:
	z_index = 2
	_hp_shown = hp

func _process(delta: float) -> void:
	_time += delta
	if absf(_hp_shown - hp) > 0.05:
		_hp_shown = lerpf(_hp_shown, hp, 1.0 - exp(-10.0 * delta))
		if absf(_hp_shown - hp) < 0.08:
			_hp_shown = hp
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
	if shield_time > 0.0:
		shield_time = maxf(0.0, shield_time - delta)
	queue_redraw()

func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - amount)
	_flash = 1.0

func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)

func set_shield(seconds: float) -> void:
	shield_time = seconds
	shield_max = maxf(seconds, 0.01)

func clear_shield() -> void:
	shield_time = 0.0

func die() -> void:
	alive = false
	hp = 0.0
	shield_time = 0.0
	_flash = 0.0

func revive() -> void:
	alive = true
	hp = max_hp
	_hp_shown = 0.0
	_flash = 0.6

func _draw() -> void:
	var body := team_color
	var dim: float = 1.0 if alive else 0.25
	var tex := BaseVfx.soft_tex()
	# ground aura + shadow
	draw_texture_rect(tex, Rect2(-64, -64, 128, 128), false, Color(body.r, body.g, body.b, 0.24 * dim))
	draw_circle(Vector2(0, 9), radius + 5.0, Color(0.0, 0.0, 0.0, 0.4 * dim))
	# base ring (team colored, with a darker inner band)
	if alive:
		draw_circle(Vector2.ZERO, 34.0, Color(0.05, 0.065, 0.11, 0.95))
		draw_arc(Vector2.ZERO, 33.0, 0.0, TAU, 56, col(body, 0.95), 3.0, true)
		draw_arc(Vector2.ZERO, 38.0, _time * 0.8, _time * 0.8 + 1.9, 20, col(body, 0.55), 2.0, true)
		draw_arc(Vector2.ZERO, 38.0, _time * 0.8 + PI, _time * 0.8 + PI + 1.9, 20, col(body, 0.55), 2.0, true)
		# inner disc
		draw_circle(Vector2.ZERO, 24.0, Color(body.r * 0.22, body.g * 0.22, body.b * 0.26, 1.0))
		draw_circle(Vector2.ZERO, 19.0, Color(body.r * 0.45, body.g * 0.45, body.b * 0.5, 0.85))
		draw_circle(Vector2.ZERO, 12.0, col(body, 1.0))
		draw_circle(Vector2(-4.5, -5.0), 4.5, Color(1.0, 1.0, 1.0, 0.85))
		# aim arrow
		var d := Vector2.from_angle(facing)
		var side := d.orthogonal()
		var base := d * 40.0
		var tip := d * 54.0
		var arrow := PackedVector2Array([tip, base + side * 9.0, base - side * 9.0])
		draw_colored_polygon(arrow, col(body.lerp(Color.WHITE, 0.55), 0.95))
		draw_texture_rect(tex, Rect2(tip.x - 24, tip.y - 24, 48, 48), false, col(body, 0.35))
	else:
		draw_arc(Vector2.ZERO, 33.0, 0.0, TAU, 56, col(body, 0.25), 2.5, true)
		draw_circle(Vector2.ZERO, 16.0, Color(0.1, 0.12, 0.18, 0.7))
	# hit flash
	if _flash > 0.001:
		draw_circle(Vector2.ZERO, radius + 4.0, Color(1.0, 1.0, 1.0, _flash * 0.8))
	# shield bubble
	if shield_time > 0.0 and alive:
		var a_in := clampf((shield_max - shield_time) / 0.12, 0.0, 1.0)
		var a_out := clampf(shield_time / 0.35, 0.0, 1.0)
		var sa := a_in * a_out
		var pulse := 0.85 + 0.15 * sin(_time * 6.0)
		var shield_col := Color(0.55, 0.9, 1.0)
		draw_texture_rect(tex, Rect2(-52, -52, 104, 104), false, Color(shield_col.r, shield_col.g, shield_col.b, 0.20 * sa))
		draw_arc(Vector2.ZERO, 44.0, 0.0, TAU, 64, Color(shield_col.r, shield_col.g, shield_col.b, 0.55 * sa), 6.0, true)
		draw_arc(Vector2.ZERO, 44.0, 0.0, TAU, 64, Color(0.9, 0.98, 1.0, 0.95 * sa * pulse), 2.2, true)
		for i in range(3):
			var a0 := _time * 1.6 + float(i) * TAU / 3.0
			draw_arc(Vector2.ZERO, 48.0, a0, a0 + 0.55, 12, Color(shield_col.r, shield_col.g, shield_col.b, 0.7 * sa), 2.0, true)
	# HP bar
	var bw := 64.0
	var bh := 8.0
	var by := -58.0
	var frac := clampf(_hp_shown / max_hp, 0.0, 1.0)
	draw_rect(Rect2(-bw * 0.5 - 2.0, by - 2.0, bw + 4.0, bh + 4.0), Color(0.02, 0.03, 0.06, 0.8))
	draw_rect(Rect2(-bw * 0.5, by, bw, bh), Color(0.16, 0.18, 0.24, 0.95))
	if frac > 0.0:
		var fill_col := body
		if frac < 0.3:
			fill_col = fill_col.lerp(Color(1.0, 0.3, 0.25), 0.5 + 0.3 * sin(_time * 10.0))
		draw_rect(Rect2(-bw * 0.5, by, bw * frac, bh), fill_col)
		draw_rect(Rect2(-bw * 0.5, by, bw * frac, bh * 0.4), Color(1.0, 1.0, 1.0, 0.22))
	draw_rect(Rect2(-bw * 0.5 - 2.0, by - 2.0, bw + 4.0, bh + 4.0), Color(1.0, 1.0, 1.0, 0.28), false, 1.0)
	# shield timer pips under the bar
	if shield_time > 0.0 and alive:
		var pip_w := bw * clampf(shield_time / shield_max, 0.0, 1.0)
		draw_rect(Rect2(-bw * 0.5, by + bh + 4.0, pip_w, 2.5), Color(0.55, 0.9, 1.0, 0.9))

func col(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(c.a * a, 0.0, 1.0))
