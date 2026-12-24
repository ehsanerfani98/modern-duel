extends BaseVfx
## 23 - Hex barrier: six golden hexagon panels lock around the player (at player).

var _c_main := Color(1.0, 0.8, 0.32)
var _c_soft := Color(1.0, 0.94, 0.72)
var _motes: Array = []
var _sdur := 2.3
var _r := 54.0

func _init_fx() -> void:
	dur = _sdur
	_motes = make_particles(14, to, Vector2.UP, 0.8, 20.0, 80.0, 0.6, 1.1, 2.0, 3.5, _c_soft, _c_main, {"drag": 1.5, "grav": Vector2(0, -30), "delay_max": 0.4})

func _draw_panel(center: Vector2, pos: Vector2, size: float, rot: float, alpha: float) -> void:
	# panel normal points away from the player, hexagon is flattened a little toward the center
	var pts := place(pos, shape_ngon(6, rot), 0.0, size)
	# soft fill
	draw_colored_polygon(pts, Color(_c_main.r, _c_main.g, _c_main.b, 0.14 * alpha))
	var inner := place(pos, shape_ngon(6, rot), 0.0, size * 0.72)
	draw_colored_polygon(inner, Color(_c_soft.r, _c_soft.g, _c_soft.b, 0.12 * alpha))
	# glow lines
	for j in range(6):
		var p0 := pts[j]
		var p1 := pts[(j + 1) % 6]
		draw_line(p0, p1, col(_c_main, 0.35 * alpha), 5.0, true)
		draw_line(p0, p1, col(_c_soft, 0.95 * alpha), 1.8, true)
		draw_line(inner[j], inner[(j + 1) % 6], col(_c_soft, 0.5 * alpha), 1.2, true)
		# node dots on the corners
		soft(p0, 5.0, col(_c_soft, 0.85 * alpha))
	# center glyph: small diamond
	soft(pos, size * 0.65, col(_c_main, 0.35 * alpha))
	streak(pos, rot, size * 0.9, 3.0, col(_c_soft, 0.8 * alpha))

func paint(_p: float) -> void:
	var out_k := clampf((t - (_sdur - 0.4)) / 0.4, 0.0, 1.0)
	var base_alpha := 1.0 - _smooth(out_k)
	var rot := t * 0.45
	# center core glow
	var in_k := clampf(t / 0.3, 0.0, 1.0)
	soft(to, 70.0, col(_c_main, 0.3 * base_alpha * in_k))
	ring(to, 34.0 + 4.0 * sin(t * 6.0), 3.5, col(_c_main, 0.7 * base_alpha * in_k))
	ring(to, 34.0 + 4.0 * sin(t * 6.0), 1.5, col(_c_soft, 0.9 * base_alpha * in_k))
	# six panels fly in from outside, lock in, then fade
	for i in range(6):
		var ang := rot + float(i) * TAU / 6.0
		var in_p := _out_back(clampf((t - float(i) * 0.045) / 0.28, 0.0, 1.0))
		var dist := _r * in_p + (1.0 - in_p) * 62.0 + 8.0 * _in_quad(out_k)
		var pos := to + Vector2.from_angle(ang) * dist
		# motion streak while flying in
		if in_p < 0.95 and in_p > 0.0:
			streak(pos + Vector2.from_angle(ang) * 18.0, ang, 44.0, 12.0, col(_c_main, 0.55 * (1.0 - in_p)))
		_draw_panel(to, pos, 17.0 * (0.6 + 0.4 * in_p), ang + PI / 6.0, base_alpha * clampf(in_p * 1.4, 0.0, 1.0))
		# link line to the center
		if in_p > 0.7:
			var la := (in_p - 0.7) / 0.3 * 0.6 * base_alpha
			draw_line(to + Vector2.from_angle(ang) * 30.0, pos - Vector2.from_angle(ang) * 14.0, col(_c_main, 0.35 * la), 1.5, true)
	# lock-in shock ring
	if t > 0.2 and t < 0.62:
		var k := (t - 0.2) / 0.42
		var a := (1.0 - _smooth(k)) * 0.9
		ring(to, 36.0 + 44.0 * _out_cubic(k), 5.0 * a + 0.8, col(_c_main, 0.85 * a))
		ring(to, 36.0 + 30.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WHITE, 0.85 * a))
	# gentle pulse while active
	if in_k >= 1.0 and out_k <= 0.0:
		var ph := fposmod(t * 0.9, 1.0)
		ring(to, 30.0 + 40.0 * ph, 3.0 * (1.0 - ph), col(_c_main, 0.4 * (1.0 - ph) * base_alpha))
	# release burst
	if out_k > 0.0 and out_k < 1.0:
		var a2 := sin(out_k * PI) * 0.85
		ring(to, 30.0 + 86.0 * _out_cubic(out_k), 6.0 * (1.0 - out_k) + 1.0, col(_c_main, 0.8 * a2))
		for i in range(6):
			var ang2 := rot + float(i) * TAU / 6.0
			streak(to + Vector2.from_angle(ang2) * (30.0 + 70.0 * _out_cubic(out_k)), ang2, 40.0, 7.0, col(_c_soft, 0.75 * a2))
	draw_particles(_motes, t, base_alpha * 0.8)
