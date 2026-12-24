extends BaseVfx
## 13 - Defensive pulse: a short energy dome bursts outward around the player (at player).

var _c_main := Color(0.45, 0.9, 1.0)
var _sparks: Array = []
var _motes: Array = []
var _max_r := 120.0

func _init_fx() -> void:
	dur = 0.9
	_sparks = make_particles(26, to, Vector2.RIGHT, -1.0, 150.0, 480.0, 0.25, 0.55, 2.5, 5.5, _c_main, C_WHITE, {"drag": 3.0})
	_motes = make_particles(12, to, Vector2.UP, -1.0, 30.0, 110.0, 0.4, 0.7, 2.0, 4.0, C_WHITE, _c_main, {"drag": 2.0, "grav": Vector2(0, -40)})

func paint(_p: float) -> void:
	# dome flash
	if t < 0.28:
		var k := t / 0.28
		var a := 1.0 - k
		var r := 34.0 + 66.0 * _out_cubic(k)
		soft(to, r * 1.25, col(_c_main, 0.35 * a))
		soft(to, r * 0.7, col(C_WHITE, 0.35 * a))
		ring(to, r, 7.0 * a + 1.0, col(_c_main, 0.9 * a))
		ring(to, r, 2.4 * a + 0.4, col(C_WHITE, 0.95 * a))
		ring(to, r * 0.8, 3.0 * a, col(_c_main, 0.5 * a))
	# main ring
	var f := clampf(t / 0.5, 0.0, 1.0)
	if f < 1.0:
		var r2 := 24.0 + _max_r * _out_cubic(f)
		var a2 := 1.0 - _smooth(f)
		ring(to, r2, 16.0 * a2 + 2.0, col(_c_main, 0.3 * a2))
		ring(to, r2, 6.0 * a2 + 1.0, col(_c_main, 0.75 * a2))
		ring(to, r2, 2.0 * a2 + 0.4, col(C_WHITE, 0.9 * a2))
	# echo ring
	if t > 0.1 and t < 0.65:
		var f2 := (t - 0.1) / 0.55
		var a3 := (1.0 - f2) * 0.55
		ring(to, 24.0 + 95.0 * _out_cubic(f2), 5.0 * a3 + 1.0, col(_c_main, 0.7 * a3))
	# radial spokes at burst
	if t < 0.32:
		var k := clampf(t / 0.32, 0.0, 1.0)
		var a := 1.0 - k
		for i in range(10):
			var ang := float(i) * TAU / 10.0 + 0.2
			var r0 := 38.0 + 30.0 * _out_cubic(k)
			streak(to + Vector2.from_angle(ang) * (r0 + 18.0), ang, 56.0 * (1.0 - 0.4 * k), 7.0, col(_c_main, 0.8 * a))
	# core flare
	if t < 0.2:
		var k := t / 0.2
		var a := 1.0 - k
		soft(to, 72.0 * (1.0 - 0.3 * k), col(_c_main, 0.8 * a))
		soft(to, 28.0, col(C_WHITE, a))
		streak(to, 0.0, 150.0 * (1.0 - 0.5 * k), 10.0, col(C_WHITE, 0.85 * a))
		streak(to, PI * 0.5, 150.0 * (1.0 - 0.5 * k), 10.0, col(C_WHITE, 0.85 * a))
	draw_particles(_sparks, t)
	draw_particles(_motes, t)
