extends BaseVfx
## 14 - Enemy fire: three hot bolts from the enemy toward the player (enemy -> player).

var _dir := Vector2.RIGHT
var _start := Vector2.ZERO
var _hit_t := 0.16
var _shots: Array = []
var _c_main := Color(1.0, 0.35, 0.28)
var _c_hot := Color(1.0, 0.72, 0.35)

func _init_fx() -> void:
	dur = 1.0
	_dir = aim_dir()
	_start = from + _dir * 26.0
	var perp := _dir.orthogonal()
	for i in range(3):
		var off := (float(i) - 1.0) * 15.0
		var finish := to + perp * off * 1.5 - _dir * 20.0
		var sdir := (finish - _start).normalized()
		_shots.append({
			"t0": float(i) * 0.14,
			"finish": finish,
			"dir": sdir,
			"sparks": make_particles(9, finish, sdir, 1.0, 120.0, 380.0, 0.18, 0.4, 2.5, 5.0, _c_main, _c_hot, {"drag": 4.2}),
		})

func paint(_p: float) -> void:
	for s in _shots:
		_draw_shot(t - float(s.t0), s)

func _draw_shot(lt: float, s: Dictionary) -> void:
	if lt < 0.0:
		return
	var finish: Vector2 = s.finish
	var dir: Vector2 = s.dir
	var base := dir.angle()
	if lt < 0.14:
		var k := lt / 0.14
		var a := 1.0 - k
		glow(_start, 24.0 * (1.0 - 0.4 * k), col(_c_hot, 0.9 * a), 0.5, C_WHITE)
		streak(_start + dir * 8.0, base, 56.0 * (1.0 - 0.5 * k), 14.0 * (1.0 - 0.5 * k), col(_c_main, 0.95 * a))
		streak(_start, base + 1.0, 24.0, 6.0, col(_c_main, 0.9 * a))
		streak(_start, base - 1.0, 24.0, 6.0, col(_c_main, 0.9 * a))
	var fly := lt / _hit_t
	if fly < 1.0:
		var head := _start.lerp(finish, fly)
		streak(head - dir * 26.0, base, 56.0, 7.0, col(_c_main, 0.95))
		streak(head - dir * 20.0, base, 34.0, 3.0, col(C_WHITE, 1.0))
		soft(head, 11.0, col(_c_hot, 0.9))
		soft(head, 5.0, col(C_WHITE, 0.9))
	else:
		var lt2 := lt - _hit_t
		var k := clampf(lt2 / 0.24, 0.0, 1.0)
		var a := 1.0 - k
		soft(finish, 32.0 * (1.0 - 0.5 * k), col(_c_main, 0.8 * a))
		soft(finish, 11.0, col(_c_hot, a))
		ring(finish, 6.0 + 26.0 * _out_cubic(k), 2.5 * a + 0.5, col(_c_main, 0.8 * a))
		streak(finish + dir * 10.0, base, 38.0 * (1.0 - 0.5 * k), 9.0 * a + 2.0, col(_c_hot, 0.8 * a))
		draw_particles(s.sparks, lt2)
