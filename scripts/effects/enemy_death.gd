extends BaseVfx
## 27 - Enemy death: hot burst, shards, ash and lingering smoke (at enemy).

var _burst: Array = []
var _sparks: Array = []
var _ash: Array = []
var _smoke: Array = []
var _shards: Array = []
var _c_main := Color(1.0, 0.42, 0.3)
var _c_hot := Color(1.0, 0.8, 0.45)

func _init_fx() -> void:
	dur = 1.75
	_burst = make_particles(20, to, Vector2.ZERO, -1.0, 60.0, 280.0, 0.3, 0.65, 14.0, 30.0, Color(1.0, 0.6, 0.3, 0.85), Color(1.0, 0.25, 0.15, 0.0), {"drag": 3.4, "grow": 0.5})
	_sparks = make_particles(34, to, Vector2.ZERO, -1.0, 160.0, 620.0, 0.3, 0.75, 2.5, 6.0, _c_main, _c_hot, {"drag": 2.6})
	_ash = make_particles(28, to, Vector2.UP, 1.2, 20.0, 110.0, 0.9, 1.5, 3.0, 7.0, Color(1.0, 0.55, 0.35, 0.9), Color(0.35, 0.2, 0.2, 0.0), {"drag": 1.5, "grav": Vector2(0, -34), "delay_max": 0.25, "jitter": 14.0})
	_smoke = make_particles(10, to, Vector2.UP, 1.2, 18.0, 80.0, 0.9, 1.5, 18.0, 34.0, Color(0.45, 0.34, 0.34, 0.32), Color(0.25, 0.22, 0.26, 0.0), {"drag": 1.6, "grow": 1.4, "delay_max": 0.25, "jitter": 12.0})
	for i in range(14):
		var ang := rng.randf() * TAU
		_shards.append({"v": Vector2.from_angle(ang) * rng.randf_range(130.0, 400.0), "rot": rng.randf() * TAU, "spin": rng.randf_range(-14.0, 14.0), "size": rng.randf_range(4.0, 8.5), "life": rng.randf_range(0.5, 0.95)})

func paint(_p: float) -> void:
	# white-hot flash
	if t < 0.2:
		var k := t / 0.2
		var a := 1.0 - k
		soft(to, 120.0 * (1.0 - 0.3 * k), col(Color(1.0, 0.9, 0.75), 0.9 * a))
		soft(to, 44.0 * (1.0 - 0.4 * k), col(C_WHITE, a))
		streak(to, 0.4, 240.0 * (1.0 - 0.5 * k), 28.0, col(_c_hot, 0.85 * a))
		streak(to, 1.9, 210.0 * (1.0 - 0.5 * k), 22.0, col(_c_main, 0.8 * a))
	# ring waves
	if t < 0.55:
		var k := clampf(t / 0.5, 0.0, 1.0)
		var a := 1.0 - k
		var r := 18.0 + 170.0 * _out_cubic(k)
		ring(to, r, 12.0 * a + 1.5, col(_c_main, 0.42 * a))
		ring(to, r * 0.76, 5.0 * a + 0.6, col(_c_hot, 0.75 * a))
		ring(to, r * 0.96, 2.2 * a + 0.4, col(C_WHITE, 0.85 * a))
	if t > 0.08 and t < 0.9:
		var k := clampf((t - 0.08) / 0.65, 0.0, 1.0)
		ring(to, 10.0 + 104.0 * _out_cubic(k), 5.0 * (1.0 - k) + 0.8, col(_c_hot, 0.4 * (1.0 - k)))
	# core
	var ca := 1.0 - _smooth(clampf(t / 0.55, 0.0, 1.0))
	if ca > 0.0:
		soft(to, 52.0, col(_c_hot, 0.8 * ca))
		soft(to, 24.0, col(C_WHITE, 0.8 * ca))
	draw_particles(_burst, t)
	draw_particles(_sparks, t)
	draw_particles(_smoke, t)
	draw_particles(_ash, t)
	for d in _shards:
		var life: float = d.life
		if t >= life:
			continue
		var k: float = t / life
		var pos: Vector2 = to + (d.v as Vector2) * ((1.0 - exp(-2.5 * t)) / 2.5) + Vector2(0, 30.0 * t * t)
		var ang: float = float(d.rot) + float(d.spin) * t
		var sz: float = float(d.size) * (1.0 - 0.45 * k)
		poly(place(pos, [Vector2(-1, -0.45), Vector2(1, -0.2), Vector2(0.75, 0.55), Vector2(-0.8, 0.4)], ang, sz), col(_c_main, 0.9 * (1.0 - k)))
		poly(place(pos, [Vector2(-0.5, -0.2), Vector2(0.5, -0.1), Vector2(0.35, 0.28), Vector2(-0.4, 0.2)], ang, sz), col(_c_hot, 0.85 * (1.0 - k)))
		soft(pos, sz * 1.4, col(_c_main, 0.35 * (1.0 - k)))
