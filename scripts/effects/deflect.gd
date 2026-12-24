extends BaseVfx
## 09 - Deflect: an incoming round hits the guard and ricochets away (enemy -> player).

var _dir := Vector2.RIGHT
var _start := Vector2.ZERO
var _hit := Vector2.ZERO
var _hit_t := 0.2
var _ric_dir := Vector2.RIGHT
var _sparks: Array = []
var _ring_sparks: Array = []
var _c_main := Color(0.5, 0.92, 1.0)
var _c_enemy := Color(1.0, 0.42, 0.3)

func _init_fx() -> void:
	dur = 0.95
	_dir = aim_dir()
	_start = from + _dir * 26.0
	_hit = to - _dir * 36.0
	_ric_dir = _dir.rotated(rng.randf_range(2.35, 2.8))
	_sparks = make_particles(22, _hit, _dir.rotated(PI), 1.25, 160.0, 560.0, 0.2, 0.5, 2.5, 5.5, C_WARM, C_WHITE, {"drag": 4.0})
	_sparks.append_array(make_particles(10, _hit, _ric_dir, 0.6, 100.0, 320.0, 0.2, 0.45, 2.0, 4.0, _c_main, C_WHITE, {"drag": 4.0}))
	_ring_sparks = make_particles(14, _hit, _dir.rotated(PI), 1.5, 60.0, 180.0, 0.3, 0.55, 1.8, 3.5, _c_main, C_WHITE, {"drag": 3.0})

func paint(_p: float) -> void:
	if t < _hit_t:
		var head := _start.lerp(_hit, t / _hit_t)
		streak(head - _dir * 26.0, _dir.angle(), 58.0, 7.5, col(_c_enemy, 0.95))
		streak(head - _dir * 18.0, _dir.angle(), 34.0, 3.0, col(C_WHITE, 1.0))
		soft(head, 10.0, col(_c_enemy, 0.9))
		return
	var lt := t - _hit_t
	if lt < 0.32:
		var k := clampf(lt / 0.32, 0.0, 1.0)
		var a := 1.0 - k
		soft(_hit, 48.0 * (1.0 - 0.4 * k), col(_c_main, 0.8 * a))
		soft(_hit, 16.0, col(C_WHITE, a))
		# guard arc facing the incoming round
		ring(to, 40.0, 5.0 * a + 1.0, col(_c_main, 0.9 * a), _dir.angle() - 1.0, _dir.angle() + 1.0)
		ring(to, 40.0 + 10.0 * _out_cubic(k), 3.0 * a, col(_c_main, 0.5 * a), _dir.angle() - 1.25, _dir.angle() + 1.25)
		streak(_hit, _dir.angle() + PI, 60.0 * (1.0 - 0.4 * k), 12.0, col(_c_main, 0.8 * a))
		streak(_hit, _dir.angle() + 1.2, 52.0 * (1.0 - 0.5 * k), 6.0, col(C_WARM, 0.9 * a))
		streak(_hit, _dir.angle() - 1.2, 52.0 * (1.0 - 0.5 * k), 6.0, col(C_WARM, 0.9 * a))
	_ricochet(lt)
	draw_particles(_sparks, lt)
	draw_particles(_ring_sparks, lt)

func _ricochet(lt: float) -> void:
	if lt > 0.6:
		return
	var k := lt / 0.6
	var head := _hit + _ric_dir * 640.0 * lt * (1.0 - 0.3 * k)
	var a := 1.0 - _smooth(seg(k, 0.55, 1.0))
	streak(head - _ric_dir * 24.0, _ric_dir.angle(), 54.0, 6.5, col(_c_main, 0.9 * a))
	streak(head - _ric_dir * 16.0, _ric_dir.angle(), 30.0, 2.6, col(C_WHITE, a))
	soft(head, 9.0, col(_c_main, 0.85 * a))
