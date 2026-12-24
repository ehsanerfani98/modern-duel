extends BaseVfx
## 01 - Single shot: muzzle flash, tracer, impact sparks with brief smoke.

var _dir := Vector2.RIGHT
var _base := 0.0
var _muzzle := Vector2.ZERO
var _hit_t := 0.2
var _muzzle_sparks: Array = []
var _muzzle_smoke: Array = []
var _impact: Array = []

func _init_fx() -> void:
	dur = 0.7
	_dir = aim_dir()
	_base = _dir.angle()
	_muzzle = from + _dir * 24.0
	_muzzle_sparks = make_particles(8, from + _dir * 28.0, _dir, 0.55, 240.0, 560.0, 0.12, 0.28, 3.0, 6.0, C_WARM, C_WHITE, {"drag": 5.0})
	_muzzle_smoke = make_particles(4, _muzzle, _dir, 0.45, 30.0, 110.0, 0.3, 0.55, 6.0, 11.0, Color(0.7, 0.68, 0.65, 0.35), Color(0.5, 0.5, 0.55, 0.0), {"drag": 3.0, "grow": 1.6})
	_impact = make_particles(16, to, _dir, 1.1, 140.0, 460.0, 0.18, 0.42, 2.5, 5.5, C_WARM, C_WHITE, {"drag": 4.0})
	_impact.append_array(make_particles(5, to, _dir, 0.6, 20.0, 70.0, 0.3, 0.5, 7.0, 12.0, Color(0.7, 0.65, 0.6, 0.3), Color(0.5, 0.5, 0.5, 0.0), {"drag": 2.0, "grow": 1.5}))

func paint(_p: float) -> void:
	if t < 0.14:
		var k := t / 0.14
		var a := 1.0 - k
		glow(from + _dir * 28.0, 28.0 * (1.0 - 0.4 * k), col(C_ORANGE, 0.88 * a), 0.5, C_WHITE)
		streak(from + _dir * 32.0, _base, 66.0 * (1.0 - 0.5 * k), 17.0 * (1.0 - 0.5 * k), col(C_WARM, 0.95 * a))
		streak(from + _dir * 22.0, _base + 0.9, 28.0, 7.0, col(C_WARM, 0.9 * a))
		streak(from + _dir * 22.0, _base - 0.9, 28.0, 7.0, col(C_WARM, 0.9 * a))
	draw_particles(_muzzle_sparks, t)
	draw_particles(_muzzle_smoke, t)
	var fly := clampf((t - 0.04) / (_hit_t - 0.04), 0.0, 1.0)
	if t >= 0.04 and fly < 1.0:
		var head := _muzzle.lerp(to, fly)
		streak(head - _dir * 26.0, _base, 56.0, 7.0, col(C_WARM, 0.95))
		streak(head - _dir * 20.0, _base, 34.0, 3.0, col(C_WHITE, 1.0))
		soft(head, 9.0, col(C_WARM, 0.9))
	if t >= _hit_t:
		var lt := t - _hit_t
		var k := clampf(lt / 0.24, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 32.0 * (1.0 - 0.5 * k), col(C_WARM, 0.8 * a))
		soft(to, 10.0, col(C_WHITE, a))
		ring(to, 6.0 + 28.0 * _out_cubic(k), 2.5 * a + 0.5, col(C_WARM, 0.8 * a))
		streak(to, _base + PI, 40.0 * (1.0 - 0.5 * k), 9.0 * a + 2.0, col(C_WARM, 0.8 * a))
		draw_particles(_impact, lt)
