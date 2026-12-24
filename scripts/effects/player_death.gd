extends BaseVfx
## 28 - Player death: cold flash, scattered shards, shock rings and rising wisps (at player).

var _burst: Array = []
var _sparks: Array = []
var _wisps: Array = []
var _shards: Array = []
var _smoke: Array = []
var _c_main := Color(0.35, 0.85, 1.0)
var _c_hot := Color(0.8, 0.97, 1.0)

func _init_fx() -> void:
	dur = 2.1
	_burst = make_particles(22, to, Vector2.ZERO, -1.0, 50.0, 260.0, 0.35, 0.75, 14.0, 30.0, Color(0.4, 0.8, 1.0, 0.85), Color(0.2, 0.3, 0.75, 0.0), {"drag": 3.2, "grow": 0.5})
	_sparks = make_particles(36, to, Vector2.ZERO, -1.0, 150.0, 640.0, 0.3, 0.8, 2.5, 6.0, _c_main, _c_hot, {"drag": 2.5})
	_wisps = make_particles(26, to, Vector2.UP, 1.3, 20.0, 120.0, 0.9, 1.6, 3.0, 7.0, Color(0.55, 0.9, 1.0, 0.9), Color(0.35, 0.5, 1.0, 0.0), {"drag": 1.4, "grav": Vector2(0, -48), "delay_max": 0.3, "jitter": 16.0})
	_smoke = make_particles(10, to, Vector2.UP, 1.3, 16.0, 80.0, 1.0, 1.7, 20.0, 36.0, Color(0.3, 0.42, 0.6, 0.3), Color(0.2, 0.25, 0.4, 0.0), {"drag": 1.5, "grow": 1.4, "delay_max": 0.3, "jitter": 14.0})
	for i in range(18):
		var ang := rng.randf() * TAU
		_shards.append({"v": Vector2.from_angle(ang) * rng.randf_range(140.0, 470.0), "rot": rng.randf() * TAU, "spin": rng.randf_range(-15.0, 15.0), "size": rng.randf_range(4.0, 9.0), "life": rng.randf_range(0.55, 1.0)})

func paint(_p: float) -> void:
	# slow-start flash
	if t < 0.25:
		var k := t / 0.25
		var a := 1.0 - k
		soft(to, 140.0 * (1.0 - 0.3 * k), col(Color(0.8, 0.95, 1.0), 0.9 * a))
		soft(to, 50.0 * (1.0 - 0.4 * k), col(C_WHITE, a))
		streak(to, 0.6, 270.0 * (1.0 - 0.5 * k), 30.0, col(_c_hot, 0.85 * a))
		streak(to, 2.2, 240.0 * (1.0 - 0.5 * k), 24.0, col(_c_main, 0.8 * a))
		streak(to, -0.5, 200.0 * (1.0 - 0.5 * k), 18.0, col(_c_main, 0.7 * a))
	# expanding rings (two waves)
	for ri in range(2):
		var start_t := float(ri) * 0.12
		if t > start_t and t < start_t + 0.7:
			var k := (t - start_t) / 0.7
			var a := (1.0 - _smooth(k)) * (1.0 - 0.3 * float(ri))
			var r := 18.0 + (150.0 + 40.0 * float(ri)) * _out_cubic(k)
			ring(to, r, 12.0 * a + 1.5, col(_c_main, 0.38 * a))
			ring(to, r, 5.0 * a + 0.8, col(_c_main, 0.8 * a))
			ring(to, r * 0.95, 2.2 * a + 0.4, col(C_WHITE, 0.85 * a))
	# collapsing core
	if t < 0.5:
		var k := t / 0.5
		var a := 1.0 - _smooth(k)
		soft(to, 52.0 * (1.0 - 0.5 * k), col(_c_main, 0.8 * a))
		soft(to, 24.0 * (1.0 - 0.5 * k), col(C_WHITE, 0.85 * a))
	# soul pillar rising
	var pa := pulse(t / dur, 0.12)
	if pa > 0.0:
		streak(to + Vector2(0, -40), -PI * 0.5, 150.0 + 70.0 * clampf(t / 1.6, 0.0, 1.0), 64.0, col(_c_main, 0.22 * pa))
		streak(to + Vector2(0, -46), -PI * 0.5, 170.0, 20.0, col(_c_hot, 0.35 * pa))
		soft(to + Vector2(0, -30), 60.0, col(_c_main, 0.4 * pa))
	# a final fading halo left on the floor
	if t > 0.35:
		var ha := 1.0 - _smooth(clampf((t - 0.35) / 1.4, 0.0, 1.0))
		ring(to, 34.0, 3.0, col(_c_main, 0.5 * ha))
		ring(to, 34.0 + 3.0 * sin(t * 5.0), 1.5, col(C_WHITE, 0.6 * ha))
	draw_particles(_burst, t)
	draw_particles(_sparks, t)
	draw_particles(_smoke, t)
	draw_particles(_wisps, t)
	for d in _shards:
		var life: float = d.life
		if t >= life:
			continue
		var k: float = t / life
		var pos: Vector2 = to + (d.v as Vector2) * ((1.0 - exp(-2.4 * t)) / 2.4) + Vector2(0, 26.0 * t * t)
		var ang: float = float(d.rot) + float(d.spin) * t
		var sz: float = float(d.size) * (1.0 - 0.45 * k)
		poly(place(pos, [Vector2(-1, 0.7), Vector2(1, 0.5), Vector2(0.1, -0.85)], ang, sz), col(_c_main, 0.9 * (1.0 - k)))
		poly(place(pos, [Vector2(-0.55, 0.35), Vector2(0.55, 0.25), Vector2(0.05, -0.45)], ang, sz), col(_c_hot, 0.9 * (1.0 - k)))
		soft(pos, sz * 1.5, col(_c_main, 0.35 * (1.0 - k)))
