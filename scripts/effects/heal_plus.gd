extends BaseVfx
## 16 - Heal: green rings, rising plus signs and sparkles around the player (at player).

var _c_main := Color(0.35, 1.0, 0.52)
var _c_soft := Color(0.55, 1.0, 0.85)
var _sparkles: Array = []
var _motes: Array = []
var _pluses: Array = []

func _init_fx() -> void:
	dur = 1.35
	_sparkles = make_particles(20, to, Vector2.UP, -1.0, 40.0, 150.0, 0.5, 0.95, 2.5, 5.5, _c_main, C_WHITE, {"drag": 1.6, "grav": Vector2(0, -60), "jitter": 26.0})
	_motes = make_particles(10, to, Vector2.UP, 0.5, 30.0, 90.0, 0.5, 0.9, 3.0, 6.0, _c_soft, _c_main, {"drag": 2.0, "grav": Vector2(0, -40), "jitter": 18.0})
	for i in range(6):
		_pluses.append({"x": rng.randf_range(-26.0, 26.0), "y": rng.randf_range(-10.0, 14.0), "delay": rng.randf_range(0.05, 0.35), "speed": rng.randf_range(46.0, 78.0), "size": rng.randf_range(5.0, 8.5), "life": rng.randf_range(0.55, 0.8)})

func _draw_plus(pos: Vector2, size: float, color: Color, rot: float = 0.0) -> void:
	streak(pos, rot, size * 2.2, size * 0.72, color)
	streak(pos, rot + PI * 0.5, size * 2.2, size * 0.72, color)

func paint(_p: float) -> void:
	# ground ring rising
	var f := clampf(t / 0.55, 0.0, 1.0)
	if f < 1.0:
		var a := 1.0 - _smooth(f)
		var r := 22.0 + 62.0 * _out_cubic(f)
		ring(to, r, 12.0 * a + 1.5, col(_c_main, 0.3 * a))
		ring(to, r, 5.0 * a + 0.8, col(_c_main, 0.85 * a))
		ring(to, r, 2.0 * a + 0.4, col(C_WHITE, 0.85 * a))
	if t > 0.12 and t < 0.75:
		var f2 := (t - 0.12) / 0.63
		var a2 := (1.0 - _smooth(f2)) * 0.6
		ring(to, 16.0 + 46.0 * _out_cubic(f2), 4.0 * a2 + 0.6, col(_c_soft, 0.8 * a2))
	# soft green pillar of light
	var pa := pulse(t / dur, 0.18)
	soft(to + Vector2(0, -12), 74.0, col(_c_main, 0.3 * pa))
	streak(to + Vector2(0, -20), -PI * 0.5, 120.0, 42.0, col(_c_main, 0.28 * pa))
	streak(to + Vector2(0, -18), -PI * 0.5, 100.0, 16.0, col(C_WHITE, 0.3 * pa))
	# floating plus signs
	for q in _pluses:
		var age: float = t - float(q.delay)
		var life: float = q.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var a3 := sin(k * PI) * 0.95
		var pos := to + Vector2(float(q.x), float(q.y) - float(q.speed) * age)
		var sz: float = float(q.size) * (0.7 + 0.5 * _out_back(minf(k * 3.0, 1.0)))
		_draw_plus(pos, sz, col(_c_main, 0.35 * a3))
		_draw_plus(pos, sz * 0.62, col(C_WHITE, 0.95 * a3))
	if t < 0.35:
		var k := t / 0.35
		var a4 := 1.0 - k
		soft(to, 58.0 * (1.0 - 0.3 * k), col(_c_main, 0.7 * a4))
		soft(to, 22.0, col(C_WHITE, 0.75 * a4))
		for i in range(8):
			var ang := float(i) * TAU / 8.0 + 0.2
			streak(to + Vector2.from_angle(ang) * (30.0 + 18.0 * _out_cubic(k)), ang, 34.0, 5.0, col(_c_main, 0.75 * a4))
	draw_particles(_sparkles, t)
	draw_particles(_motes, t)
