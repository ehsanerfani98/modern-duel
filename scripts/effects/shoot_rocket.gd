extends BaseVfx
## 06 - Rocket: arcing flight with smoke trail, then a big explosion.

var _p0 := Vector2.ZERO
var _p1 := Vector2.ZERO
var _p2 := Vector2.ZERO
var _base := 0.0
var _hit_t := 0.58
var _fire: Array = []
var _sparks: Array = []
var _smoke: Array = []
var _debris: Array = []
var _trail_smoke: Array = []
var _trail_sparks: Array = []

func _init_fx() -> void:
	dur = 2.1
	var dir := aim_dir()
	_base = dir.angle()
	_p0 = from + dir * 26.0
	_p1 = to
	_p2 = (from + to) * 0.5 + dir.orthogonal() * (-70.0)
	_fire = make_particles(16, to, Vector2.ZERO, -1.0, 30.0, 190.0, 0.35, 0.7, 26.0, 46.0, Color(1.0, 0.85, 0.45, 0.9), Color(1.0, 0.25, 0.08, 0.0), {"drag": 3.0, "grow": 0.6})
	_sparks = make_particles(34, to, Vector2.ZERO, -1.0, 180.0, 680.0, 0.3, 0.75, 2.5, 6.0, C_WARM, C_WHITE, {"drag": 2.4})
	_smoke = make_particles(12, to, Vector2.UP, 1.4, 20.0, 110.0, 0.9, 1.5, 22.0, 40.0, Color(0.4, 0.38, 0.42, 0.35), Color(0.25, 0.26, 0.32, 0.0), {"drag": 1.8, "grow": 1.3, "delay_max": 0.2})
	for i in range(12):
		var a := rng.randf() * TAU
		_debris.append({"v": Vector2.from_angle(a) * rng.randf_range(160.0, 420.0), "rot": rng.randf() * TAU, "spin": rng.randf_range(-14.0, 14.0), "size": rng.randf_range(4.0, 8.0), "life": rng.randf_range(0.45, 0.85)})
	for i in range(18):
		var tt := (float(i) / 17.0) * _hit_t
		_trail_smoke.append({"t0": tt, "pos": _path(tt / _hit_t) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)), "size": rng.randf_range(6.0, 11.0), "life": rng.randf_range(0.45, 0.8), "drift": Vector2(rng.randf_range(-14, 14), rng.randf_range(-26, -6))})
	for i in range(10):
		var tt := rng.randf_range(0.05, 0.95) * _hit_t
		_trail_sparks.append({"t0": tt, "pos": _path(tt / _hit_t), "v": Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 30)), "life": rng.randf_range(0.2, 0.4)})

func _path(f: float) -> Vector2:
	var u := clampf(f, 0.0, 1.0)
	var inv := 1.0 - u
	return _p0 * inv * inv + _p2 * 2.0 * inv * u + _p1 * u * u

func paint(_p: float) -> void:
	# smoke trail puffs (appear when the rocket passes them)
	for q in _trail_smoke:
		var age: float = t - float(q.t0)
		var life: float = q.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		soft((q.pos as Vector2) + (q.drift as Vector2) * age, float(q.size) * (1.0 + 1.8 * k), Color(0.6, 0.58, 0.62, 0.35 * (1.0 - k)))
	if t < _hit_t:
		var f := t / _hit_t
		var pos := _path(f)
		var ahead := _path(minf(f + 0.02, 1.0))
		var heading := (ahead - pos).angle() if ahead.distance_to(pos) > 0.01 else _base
		var hd := Vector2.from_angle(heading)
		# rocket body + nose light
		streak(pos + hd * 6.0, heading, 20.0, 6.5, col(Color(0.85, 0.88, 0.95), 1.0))
		glow(pos + hd * 12.0, 16.0, col(C_ORANGE, 0.9), 0.45, C_WHITE)
		# exhaust flame
		var tail := pos - hd * (12.0 + 5.0 * sin(t * 80.0))
		streak(tail, heading, 36.0 + 8.0 * sin(t * 65.0), 12.0, col(C_WARM, 0.9))
		soft(tail, 12.0, col(C_WHITE, 0.9))
		for q in _trail_sparks:
			var age: float = t - float(q.t0)
			var life: float = q.life
			if age > 0.0 and age < life:
				var k: float = age / life
				soft((q.pos as Vector2) + (q.v as Vector2) * age, 3.2 * (1.0 - 0.6 * k), col(C_WARM, 1.0 - k))
		return
	var lt := t - _hit_t
	if lt < 0.18:
		var k := lt / 0.18
		soft(to, 130.0 * (1.0 - 0.3 * k), col(Color(1.0, 0.9, 0.7), 0.85 * (1.0 - k)))
		soft(to, 44.0 * (1.0 - 0.4 * k), col(C_WHITE, 1.0 - k))
		streak(to, 0.3, 250.0 * (1.0 - 0.5 * k), 30.0, col(C_WARM, 0.8 * (1.0 - k)))
		streak(to, 1.6, 210.0 * (1.0 - 0.5 * k), 24.0, col(C_WARM, 0.7 * (1.0 - k)))
	if lt < 0.5:
		var k := clampf(lt / 0.45, 0.0, 1.0)
		var r := 18.0 + 190.0 * _out_cubic(k)
		var a := 1.0 - k
		ring(to, r, 12.0 * a + 1.5, col(C_WARM, 0.45 * a))
		ring(to, r * 0.72, 5.0 * a + 0.5, col(C_ORANGE, 0.7 * a))
	if lt < 0.85 and lt > 0.08:
		var k := clampf((lt - 0.08) / 0.6, 0.0, 1.0)
		ring(to, 12.0 + 120.0 * _out_cubic(k), 6.0 * (1.0 - k) + 1.0, col(C_ORANGE, 0.35 * (1.0 - k)))
	if lt < 0.55:
		var k := clampf(lt / 0.5, 0.0, 1.0)
		var a := 1.0 - _smooth(k)
		soft(to, 46.0, col(C_WARM, 0.85 * a))
		soft(to, 20.0, col(C_WHITE, 0.8 * a))
	draw_particles(_fire, lt)
	draw_particles(_sparks, lt)
	draw_particles(_smoke, lt)
	for d in _debris:
		var life: float = d.life
		if lt >= life:
			continue
		var k: float = lt / life
		var pos: Vector2 = to + (d.v as Vector2) * ((1.0 - exp(-2.2 * lt)) / 2.2)
		var ang: float = float(d.rot) + float(d.spin) * lt
		var sz: float = float(d.size) * (1.0 - 0.4 * k)
		poly(place(pos, [Vector2(-1, -0.4), Vector2(1, -0.2), Vector2(0.8, 0.5), Vector2(-0.8, 0.4)], ang, sz), col(Color(0.45, 0.35, 0.3), 0.9 * (1.0 - k)))
		soft(pos, sz * 1.6, col(C_ORANGE, 0.5 * (1.0 - k)))
