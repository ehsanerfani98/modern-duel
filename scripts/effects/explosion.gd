extends BaseVfx
## 11 - Explosion at the target: flash, fireball, shockwave rings, sparks, debris, smoke.

var _fire: Array = []
var _sparks: Array = []
var _smoke: Array = []
var _debris: Array = []

func _init_fx() -> void:
	dur = 1.75
	_fire = make_particles(18, to, Vector2.ZERO, -1.0, 30.0, 210.0, 0.35, 0.72, 24.0, 46.0, Color(1.0, 0.85, 0.45, 0.9), Color(1.0, 0.25, 0.08, 0.0), {"drag": 3.0, "grow": 0.6})
	_sparks = make_particles(38, to, Vector2.ZERO, -1.0, 180.0, 720.0, 0.3, 0.8, 2.5, 6.5, C_WARM, C_WHITE, {"drag": 2.3})
	_smoke = make_particles(14, to, Vector2.UP, 1.5, 20.0, 120.0, 0.9, 1.6, 24.0, 44.0, Color(0.42, 0.4, 0.44, 0.35), Color(0.25, 0.26, 0.32, 0.0), {"drag": 1.8, "grow": 1.3, "delay_max": 0.22, "jitter": 16.0})
	for i in range(14):
		var a := rng.randf() * TAU
		_debris.append({"v": Vector2.from_angle(a) * rng.randf_range(170.0, 460.0), "rot": rng.randf() * TAU, "spin": rng.randf_range(-15.0, 15.0), "size": rng.randf_range(4.0, 8.5), "life": rng.randf_range(0.5, 0.95)})

func paint(_p: float) -> void:
	# initial flash
	if t < 0.18:
		var k := t / 0.18
		soft(to, 150.0 * (1.0 - 0.3 * k), col(Color(1.0, 0.92, 0.72), 0.9 * (1.0 - k)))
		soft(to, 52.0 * (1.0 - 0.4 * k), col(C_WHITE, 1.0 - k))
		streak(to, 0.35, 290.0 * (1.0 - 0.5 * k), 34.0, col(C_WARM, 0.85 * (1.0 - k)))
		streak(to, 1.75, 250.0 * (1.0 - 0.5 * k), 26.0, col(C_WARM, 0.75 * (1.0 - k)))
		streak(to, 2.6, 190.0 * (1.0 - 0.5 * k), 18.0, col(C_ORANGE, 0.7 * (1.0 - k)))
	# main shockwave
	if t < 0.55:
		var k := clampf(t / 0.5, 0.0, 1.0)
		var r := 18.0 + 215.0 * _out_cubic(k)
		var a := 1.0 - k
		ring(to, r, 13.0 * a + 1.5, col(C_WARM, 0.45 * a))
		ring(to, r * 0.72, 5.5 * a + 0.5, col(C_ORANGE, 0.72 * a))
		ring(to, r * 0.94, 2.4 * a + 0.5, col(C_WHITE, 0.85 * a))
	# secondary ring
	if t > 0.09 and t < 0.9:
		var k := clampf((t - 0.09) / 0.62, 0.0, 1.0)
		ring(to, 12.0 + 135.0 * _out_cubic(k), 6.5 * (1.0 - k) + 1.0, col(C_ORANGE, 0.38 * (1.0 - k)))
		ring(to, 8.0 + 86.0 * _out_cubic(k), 3.0 * (1.0 - k) + 0.5, col(C_WARM, 0.45 * (1.0 - k)))
	# fireball core
	if t < 0.6:
		var k := clampf(t / 0.55, 0.0, 1.0)
		var a := 1.0 - _smooth(k)
		soft(to, 50.0, col(C_WARM, 0.85 * a))
		soft(to, 24.0, col(C_WHITE, 0.8 * a))
		# radial flame spikes
		for i in range(9):
			var ang := float(i) * TAU / 9.0 + 0.2
			streak(to + Vector2.from_angle(ang) * (26.0 + 60.0 * _out_cubic(k)), ang, 70.0 * (1.0 - 0.4 * k), 14.0 * a + 2.0, col(C_ORANGE, 0.75 * a))
	draw_particles(_fire, t)
	draw_particles(_sparks, t)
	draw_particles(_smoke, t)
	for d in _debris:
		var life: float = d.life
		if t >= life:
			continue
		var k: float = t / life
		var pos: Vector2 = to + (d.v as Vector2) * ((1.0 - exp(-2.2 * t)) / 2.2) + Vector2(0, 40.0 * t * t)
		var ang: float = float(d.rot) + float(d.spin) * t
		var sz: float = float(d.size) * (1.0 - 0.4 * k)
		poly(place(pos, [Vector2(-1, -0.4), Vector2(1, -0.2), Vector2(0.8, 0.5), Vector2(-0.8, 0.4)], ang, sz), col(Color(0.45, 0.35, 0.3), 0.9 * (1.0 - k)))
		soft(pos, sz * 1.6, col(C_ORANGE, 0.5 * (1.0 - k)))
