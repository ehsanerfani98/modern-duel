extends BaseVfx
## 17 - Medkit: a medkit box pops in, opens in a green cross burst and heals (at player).

var _c_main := Color(0.35, 1.0, 0.52)
var _c_red := Color(1.0, 0.3, 0.28)
var _c_white := Color(0.95, 0.96, 1.0)
var _sparks: Array = []
var _crosses: Array = []
var _open_t := 0.42
var _box_pos := Vector2.ZERO

func _init_fx() -> void:
	dur = 1.45
	_box_pos = to + Vector2(0, 4)
	_sparks = make_particles(22, to, Vector2.UP, -1.0, 50.0, 200.0, 0.4, 0.85, 2.5, 5.5, _c_main, C_WHITE, {"drag": 2.0, "grav": Vector2(0, -70), "jitter": 12.0, "delay_max": 0.08})
	for i in range(9):
		var ang := rng.randf_range(-PI, 0.0)
		_crosses.append({"v": Vector2.from_angle(ang) * rng.randf_range(50.0, 130.0), "size": rng.randf_range(4.0, 7.5), "rot": rng.randf_range(-0.5, 0.5), "life": rng.randf_range(0.45, 0.8), "spin": rng.randf_range(-2.0, 2.0)})

func _draw_cross(pos: Vector2, size: float, a: float) -> void:
	streak(pos, 0.0, size * 2.0, size * 0.72, col(_c_main, 0.4 * a))
	streak(pos, PI * 0.5, size * 2.0, size * 0.72, col(_c_main, 0.4 * a))
	streak(pos, 0.0, size * 2.0, size * 0.42, col(C_WHITE, 0.95 * a))
	streak(pos, PI * 0.5, size * 2.0, size * 0.42, col(C_WHITE, 0.95 * a))

func _draw_box(pos: Vector2, scale_f: float, alpha: float, open_k: float) -> void:
	if scale_f <= 0.01 or alpha <= 0.01:
		return
	var w := 34.0 * scale_f
	var h := 28.0 * scale_f
	# glow under box
	soft(pos + Vector2(0, 10.0 * scale_f), 44.0 * scale_f, col(_c_main, 0.35 * alpha))
	# shadow
	draw_rect(Rect2(pos.x - w * 0.5 + 2.0, pos.y - h * 0.5 + 5.0, w, h), Color(0.0, 0.0, 0.0, 0.35 * alpha))
	# body
	draw_rect(Rect2(pos.x - w * 0.5, pos.y - h * 0.5, w, h), Color(_c_white.r, _c_white.g, _c_white.b, alpha))
	draw_rect(Rect2(pos.x - w * 0.5, pos.y - h * 0.5, w, h * 0.28), Color(1.0, 1.0, 1.0, alpha))
	draw_rect(Rect2(pos.x - w * 0.5, pos.y + h * 0.34, w, h * 0.16), Color(0.72, 0.76, 0.86, alpha))
	draw_rect(Rect2(pos.x - w * 0.5, pos.y - h * 0.5, w, h), Color(0.15, 0.2, 0.3, 0.8 * alpha), false, 1.6)
	# handle
	draw_rect(Rect2(pos.x - w * 0.2, pos.y - h * 0.5 - 6.0 * scale_f, w * 0.4, 6.0 * scale_f), Color(0.8, 0.84, 0.92, alpha))
	# red cross
	var cs := 8.0 * scale_f * (1.0 - 0.25 * open_k)
	draw_rect(Rect2(pos.x - cs * 0.36, pos.y - cs, cs * 0.72, cs * 2.0), Color(_c_red.r, _c_red.g, _c_red.b, alpha))
	draw_rect(Rect2(pos.x - cs, pos.y - cs * 0.36, cs * 2.0, cs * 0.72), Color(_c_red.r, _c_red.g, _c_red.b, alpha))
	# opening glow seam
	if open_k > 0.0:
		streak(pos, 0.0, w * 1.3, 7.0 * scale_f, col(_c_main, 0.8 * open_k * alpha))
		streak(pos, 0.0, w * 1.0, 2.5 * scale_f, col(C_WHITE, open_k * alpha))

func paint(_p: float) -> void:
	# 1) box pops in, floats, then sinks into the player and fades
	var appear := _out_back(clampf(t / 0.22, 0.0, 1.0))
	var sink := _in_quad(clampf((t - 0.55) / 0.35, 0.0, 1.0))
	var box_alpha := 1.0 - clampf((t - 0.62) / 0.25, 0.0, 1.0)
	var open_k := clampf((t - _open_t) / 0.14, 0.0, 1.0)
	var pos := _box_pos + Vector2(0, -14.0 * sin(t * 9.0) * (1.0 - open_k) - 16.0 * open_k + 22.0 * sink)
	_draw_box(pos, appear * (1.0 - 0.35 * sink), box_alpha, open_k)
	# 2) opening burst
	if t >= _open_t:
		var lt := t - _open_t
		var k := clampf(lt / 0.32, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 66.0 * (1.0 - 0.35 * k), col(_c_main, 0.8 * a))
		soft(to, 24.0, col(C_WHITE, 0.85 * a))
		ring(to, 14.0 + 72.0 * _out_cubic(k), 8.0 * a + 1.0, col(_c_main, 0.4 * a))
		ring(to, 14.0 + 72.0 * _out_cubic(k), 3.5 * a + 0.6, col(_c_main, 0.85 * a))
		ring(to, 8.0 + 42.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WHITE, 0.8 * a))
		for i in range(8):
			var ang := float(i) * TAU / 8.0 + 0.25
			streak(to + Vector2.from_angle(ang) * (26.0 + 34.0 * _out_cubic(k)), ang, 44.0 * (1.0 - 0.4 * k), 6.0, col(_c_main, 0.8 * a))
		# small green crosses flying up
		for q in _crosses:
			var age: float = lt
			var life: float = q.life
			if age >= life:
				continue
			var kk: float = age / life
			var p := to + (q.v as Vector2) * age + Vector2(0, 30.0) * age * age
			var cz: float = float(q.size) * (1.0 - 0.35 * kk)
			var ang: float = float(q.rot) + float(q.spin) * age
			streak(p, ang, cz * 2.0, cz * 0.7, col(_c_main, 0.85 * (1.0 - kk)))
			streak(p, ang + PI * 0.5, cz * 2.0, cz * 0.7, col(_c_main, 0.85 * (1.0 - kk)))
			streak(p, ang, cz * 2.0, cz * 0.34, col(C_WHITE, 0.95 * (1.0 - kk)))
			streak(p, ang + PI * 0.5, cz * 2.0, cz * 0.34, col(C_WHITE, 0.95 * (1.0 - kk)))
		draw_particles(_sparks, lt)
	# 3) lingering glow around the player
	var pa := pulse(t / dur, 0.25)
	soft(to, 46.0, col(_c_main, 0.22 * pa))
