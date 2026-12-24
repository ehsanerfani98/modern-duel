extends BaseVfx
## 03 - Shotgun: fan of pellets, wide muzzle cone, heavy smoke.

var _dir := Vector2.RIGHT
var _base := 0.0
var _start := Vector2.ZERO
var _pellets: Array = []
var _smoke: Array = []
var _sparks: Array = []
var _pellet_hit := 0.13

func _init_fx() -> void:
	dur = 1.0
	_dir = aim_dir()
	_base = _dir.angle()
	var perp := _dir.orthogonal()
	_start = from + _dir * 26.0
	for i in range(9):
		var f := (float(i) / 4.0) - 1.0
		var target := to + perp * f * 110.0 + _dir * rng.randf_range(-10.0, 34.0)
		var pdir := (target - _start).normalized()
		_pellets.append({
			"start": _start + perp * f * 6.0,
			"finish": target,
			"dir": pdir,
			"delay": rng.randf_range(0.0, 0.03),
			"sparks": make_particles(4, target, pdir, 0.9, 90.0, 300.0, 0.16, 0.32, 2.0, 4.0, C_WARM, C_WHITE, {"drag": 5.0}),
			"dust": make_particles(2, target, pdir, 0.8, 20.0, 70.0, 0.3, 0.5, 6.0, 10.0, Color(0.7, 0.66, 0.6, 0.28), Color(0.5, 0.5, 0.52, 0.0), {"drag": 2.5, "grow": 1.6}),
		})
	_sparks = make_particles(20, _start, _dir, 0.32, 220.0, 640.0, 0.14, 0.36, 3.0, 6.0, C_WARM, C_WHITE, {"drag": 4.5})
	_smoke = make_particles(9, _start + _dir * 12.0, _dir, 0.3, 40.0, 150.0, 0.5, 0.85, 9.0, 16.0, Color(0.72, 0.7, 0.68, 0.4), Color(0.45, 0.45, 0.52, 0.0), {"drag": 2.4, "grow": 1.8})

func paint(_p: float) -> void:
	if t < 0.18:
		var k := t / 0.18
		var a := 1.0 - k
		glow(from + _dir * 30.0, 36.0 * (1.0 - 0.4 * k), col(C_ORANGE, 0.9 * a), 0.45, C_WHITE)
		streak(from + _dir * 58.0 * (1.0 - 0.4 * k), _base, 96.0 * (1.0 - 0.45 * k), 46.0 * (1.0 - 0.45 * k), col(C_WARM, 0.85 * a))
		for i in range(5):
			var ang: float = _base + lerpf(-0.34, 0.34, float(i) / 4.0)
			streak(from + Vector2.from_angle(ang) * 46.0, ang, 88.0 * (1.0 - 0.4 * k), 10.0, col(C_WARM, 0.85 * a))
	draw_particles(_sparks, t)
	draw_particles(_smoke, t)
	for pel in _pellets:
		var lt: float = t - float(pel.delay)
		if lt < 0.0:
			continue
		var dir: Vector2 = pel.dir
		var pbase := dir.angle()
		var fly := lt / _pellet_hit
		if fly < 1.0:
			var head: Vector2 = (pel.start as Vector2).lerp(pel.finish, fly)
			streak(head - dir * 22.0, pbase, 40.0, 4.5, col(C_WARM, 0.95))
			streak(head - dir * 16.0, pbase, 26.0, 2.2, col(C_WHITE, 1.0))
			soft(head, 6.0, col(C_WARM, 0.8))
		else:
			var lt2 := lt - _pellet_hit
			var k := clampf(lt2 / 0.24, 0.0, 1.0)
			var a := 1.0 - k
			var fin: Vector2 = pel.finish
			soft(fin, 18.0 * (1.0 - 0.5 * k), col(C_WARM, 0.75 * a))
			soft(fin, 6.0, col(C_WHITE, a))
			ring(fin, 4.0 + 14.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WARM, 0.7 * a))
			draw_particles(pel.sparks, lt2)
			draw_particles(pel.dust, lt2)
