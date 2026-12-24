extends BaseVfx
## 02 - Triple burst: three staggered tracers with muzzle flashes and impacts.

var _dir := Vector2.RIGHT
var _hit_t := 0.17
var _shots: Array = []

func _init_fx() -> void:
	dur = 1.05
	_dir = aim_dir()
	var perp := _dir.orthogonal()
	for i in range(3):
		var off := (float(i) - 1.0) * 13.0
		var start := from + _dir * 24.0 + perp * off * 0.4
		var finish := to + perp * off * 1.8
		var sdir := (finish - start).normalized()
		_shots.append({
			"t0": float(i) * 0.13,
			"start": start,
			"finish": finish,
			"dir": sdir,
			"sparks": make_particles(8, finish, sdir, 1.0, 150.0, 430.0, 0.16, 0.36, 2.5, 5.0, C_WARM, C_WHITE, {"drag": 4.5}),
		})

func paint(_p: float) -> void:
	for s in _shots:
		_draw_shot(t - float(s.t0), s)

func _draw_shot(lt: float, s: Dictionary) -> void:
	if lt < 0.0:
		return
	var start: Vector2 = s.start
	var finish: Vector2 = s.finish
	var dir: Vector2 = s.dir
	var base := dir.angle()
	if lt < 0.13:
		var k := lt / 0.13
		var a := 1.0 - k
		glow(start, 24.0 * (1.0 - 0.4 * k), col(C_ORANGE, 0.9 * a), 0.5, C_WHITE)
		streak(start + dir * 8.0, base, 58.0 * (1.0 - 0.5 * k), 15.0 * (1.0 - 0.5 * k), col(C_WARM, 0.95 * a))
		streak(start, base + 1.0, 24.0, 6.0, col(C_WARM, 0.9 * a))
		streak(start, base - 1.0, 24.0, 6.0, col(C_WARM, 0.9 * a))
	var fly := lt / _hit_t
	if fly < 1.0:
		var head := start.lerp(finish, fly)
		streak(head - dir * 26.0, base, 54.0, 6.5, col(C_WARM, 0.95))
		streak(head - dir * 18.0, base, 32.0, 2.8, col(C_WHITE, 1.0))
		soft(head, 8.0, col(C_WARM, 0.85))
	else:
		var lt2 := lt - _hit_t
		var k := clampf(lt2 / 0.22, 0.0, 1.0)
		var a := 1.0 - k
		soft(finish, 26.0 * (1.0 - 0.5 * k), col(C_WARM, 0.8 * a))
		soft(finish, 9.0, col(C_WHITE, a))
		ring(finish, 5.0 + 22.0 * _out_cubic(k), 2.2 * a + 0.4, col(C_WARM, 0.75 * a))
		streak(finish, base + PI, 34.0 * (1.0 - 0.5 * k), 8.0 * a + 2.0, col(C_WARM, 0.8 * a))
		draw_particles(s.sparks, lt2)
