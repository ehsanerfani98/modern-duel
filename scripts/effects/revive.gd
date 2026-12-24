extends BaseVfx
## 19 - Revive: golden pillar of light, rotating rays, rings and rising feathers (at player).

var _c_main := Color(1.0, 0.82, 0.35)
var _c_soft := Color(1.0, 0.94, 0.7)
var _feathers: Array = []
var _motes: Array = []
var _pillar_t := 0.5

func _init_fx() -> void:
	dur = 1.85
	_feathers = make_particles(24, to, Vector2.UP, 0.9, 60.0, 200.0, 0.7, 1.3, 3.0, 6.5, _c_main, C_WHITE, {"drag": 1.3, "grav": Vector2(0, -50), "jitter": 20.0})
	_motes = make_particles(16, to, Vector2.UP, -1.0, 30.0, 120.0, 0.5, 1.0, 2.0, 4.0, _c_soft, _c_main, {"drag": 1.6, "grav": Vector2(0, -70), "jitter": 26.0, "delay_max": 0.25})

func paint(_p: float) -> void:
	# ground rings
	for ri in range(3):
		var f := clampf((t - float(ri) * 0.14) / 0.7, 0.0, 1.0)
		if f > 0.0 and f < 1.0:
			var a := (1.0 - _smooth(f)) * (0.95 - 0.22 * float(ri))
			var r := 18.0 + (86.0 + float(ri) * 16.0) * _out_cubic(f)
			ring(to, r, 10.0 * a + 1.5, col(_c_main, 0.3 * a))
			ring(to, r, 4.5 * a + 0.8, col(_c_main, 0.85 * a))
			ring(to, r, 1.8 * a + 0.4, col(C_WHITE, 0.9 * a))
	# pillar of light: rises then fades
	var pk := clampf(t / _pillar_t, 0.0, 1.0)
	var pf := 1.0 - _smooth(clampf((t - 0.75) / 0.75, 0.0, 1.0))
	if pf > 0.0:
		var wmul := _out_cubic(pk)
		# wide soft column + narrow white-hot core
		streak(to + Vector2(0, -70), -PI * 0.5, 240.0 + 80.0 * pk, 110.0 * wmul, col(_c_main, 0.22 * pf))
		streak(to + Vector2(0, -80), -PI * 0.5, 290.0 + 90.0 * pk, 46.0 * wmul, col(_c_main, 0.45 * pf))
		streak(to + Vector2(0, -70), -PI * 0.5, 260.0 + 80.0 * pk, 16.0 * wmul, col(C_WHITE, 0.7 * pf))
		# base bloom
		soft(to, 96.0 * wmul, col(_c_main, 0.5 * pf))
		soft(to, 40.0 * wmul + 4.0, col(C_WHITE, 0.6 * pf))
	# rotating light rays
	if t < 1.0:
		var ra := (1.0 - _smooth(t / 1.0)) * 0.55
		for i in range(6):
			var ang := float(i) * TAU / 6.0 + t * 1.6
			streak(to + Vector2.from_angle(ang) * 60.0, ang, 110.0, 18.0, col(_c_soft, 0.4 * ra))
			streak(to + Vector2.from_angle(ang) * 48.0, ang, 80.0, 7.0, col(C_WHITE, 0.45 * ra))
	# star flare
	if t < 0.55:
		var k := t / 0.55
		var a := 1.0 - _smooth(k)
		var sz := 90.0 + 70.0 * _out_cubic(minf(k * 2.2, 1.0))
		streak(to + Vector2(0, -16), 0.0, sz * 1.9, 12.0 * (1.0 - 0.4 * k), col(C_WHITE, 0.9 * a))
		streak(to + Vector2(0, -16), PI * 0.5, sz * 1.5, 10.0 * (1.0 - 0.4 * k), col(C_WHITE, 0.9 * a))
		streak(to + Vector2(0, -16), PI * 0.25, sz, 7.0, col(_c_main, 0.8 * a))
		streak(to + Vector2(0, -16), -PI * 0.25, sz, 7.0, col(_c_main, 0.8 * a))
		soft(to + Vector2(0, -16), 34.0 * (1.0 - 0.3 * k), col(_c_soft, 0.75 * a))
	# rising halo ring above the marker
	if t > 0.25 and t < 1.3:
		var f2 := (t - 0.25) / 1.05
		var a2 := sin(f2 * PI) * 0.9
		var hy := -30.0 - 90.0 * _out_quad(f2)
		ring(to + Vector2(0, hy), 36.0 * (0.7 + 0.4 * f2), 5.0, col(_c_main, 0.8 * a2))
		ring(to + Vector2(0, hy), 36.0 * (0.7 + 0.4 * f2), 2.0, col(C_WHITE, 0.9 * a2))
	draw_particles(_feathers, t)
	draw_particles(_motes, t)
