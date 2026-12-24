extends BaseVfx
## 08 - Frost shot: spinning ice crystal, snow trail, ice shatter on impact.

var _dir := Vector2.RIGHT
var _base := 0.0
var _start := Vector2.ZERO
var _hit_t := 0.3
var _shards: Array = []
var _snow: Array = []
var _mist: Array = []
var _c_main := Color(0.55, 0.88, 1.0)

func _init_fx() -> void:
	dur = 1.25
	_dir = aim_dir()
	_base = _dir.angle()
	_start = from + _dir * 26.0
	for i in range(10):
		var ang := _base + rng.randf_range(-1.4, 1.4)
		_shards.append({"v": Vector2.from_angle(ang) * rng.randf_range(120.0, 380.0), "rot": rng.randf() * TAU, "spin": rng.randf_range(-10.0, 10.0), "size": rng.randf_range(4.5, 9.0), "life": rng.randf_range(0.3, 0.6)})
	_snow = make_particles(24, to, Vector2.ZERO, -1.0, 40.0, 240.0, 0.4, 0.9, 2.5, 5.5, _c_main, C_WHITE, {"drag": 3.0})
	_mist = make_particles(8, to, Vector2.ZERO, -1.0, 15.0, 70.0, 0.5, 0.9, 14.0, 26.0, Color(0.6, 0.85, 1.0, 0.3), Color(0.5, 0.7, 0.95, 0.0), {"drag": 2.0, "grow": 1.4})

func paint(_p: float) -> void:
	if t < 0.05:
		glow(_start, 20.0 * (t / 0.05), col(_c_main, 0.9), 0.5, C_WHITE)
	var fly := t / _hit_t
	if fly < 1.0:
		var head := _start.lerp(to, fly)
		for i in range(1, 8):
			var tp := fly - float(i) * 0.045
			if tp > 0.0:
				var px := _start.lerp(to, tp)
				soft(px + Vector2.from_angle(tp * 20.0 + float(i)) * 4.0, 6.0 - float(i) * 0.55, col(_c_main, 0.45 * (1.0 - float(i) / 8.0)))
		var spin := _base + t * 14.0
		var pts := place(head, [Vector2(0, -13), Vector2(7, 0), Vector2(0, 13), Vector2(-7, 0)], spin, 1.0)
		poly(pts, col(_c_main, 0.9))
		poly(place(head, [Vector2(0, -8), Vector2(3.5, 0), Vector2(0, 8), Vector2(-3.5, 0)], spin, 1.0), col(C_WHITE, 0.95))
		soft(head, 14.0, col(_c_main, 0.6))
		streak(head - _dir * 16.0, _base, 40.0, 10.0, col(_c_main, 0.35))
	elif t < _hit_t + 0.85:
		var lt := t - _hit_t
		var k := clampf(lt / 0.25, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 56.0 * (1.0 - 0.4 * k), col(_c_main, 0.75 * a))
		soft(to, 20.0, col(C_WHITE, a))
		ring(to, 8.0 + 56.0 * _out_cubic(k), 3.5 * a + 0.8, col(_c_main, 0.85 * a))
		ring(to, 4.0 + 30.0 * _out_cubic(k), 2.0 * a + 0.5, col(C_WHITE, 0.7 * a))
		for i in range(6):
			var ang := _base + float(i) * TAU / 6.0 + 0.3
			streak(to + Vector2.from_angle(ang) * (14.0 + 26.0 * _out_cubic(k)), ang, 34.0 * (1.0 - 0.4 * k), 4.0, col(_c_main, 0.75 * a))
		# snowflake mark lingers on the target
		if lt < 0.72:
			var ma := 1.0 - _smooth(clampf((lt - 0.15) / 0.5, 0.0, 1.0))
			for i in range(3):
				streak(to, _base + float(i) * PI / 3.0, 42.0, 2.5, col(_c_main, 0.8 * ma))
		draw_particles(_snow, lt)
		draw_particles(_mist, lt)
		for s in _shards:
			var life: float = s.life
			if lt >= life:
				continue
			var kk: float = lt / life
			var pos: Vector2 = to + (s.v as Vector2) * ((1.0 - exp(-3.0 * lt)) / 3.0)
			var ang: float = float(s.rot) + float(s.spin) * lt
			var sz: float = float(s.size) * (1.0 - 0.45 * kk)
			poly(place(pos, [Vector2(0, -1.2), Vector2(0.55, 0), Vector2(0, 1.0), Vector2(-0.55, 0)], ang, sz), col(_c_main, 0.95 * (1.0 - kk)))
			poly(place(pos, [Vector2(0, -0.7), Vector2(0.25, 0), Vector2(0, 0.55), Vector2(-0.25, 0)], ang, sz), col(C_WHITE, 0.9 * (1.0 - kk)))
