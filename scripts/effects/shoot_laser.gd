extends BaseVfx
## 05 - Laser beam: short charge, thick glowing beam, impact flare.

var _dir := Vector2.RIGHT
var _base := 0.0
var _muzzle := Vector2.ZERO
var _charge_t := 0.2
var _fire_t := 0.62
var _end_t := 0.92
var _sparks: Array = []
var _embers: Array = []
var _c_main := Color(0.3, 0.95, 1.0)

func _init_fx() -> void:
	dur = 1.1
	_dir = aim_dir()
	_base = _dir.angle()
	_muzzle = from + _dir * 26.0
	_sparks = make_particles(18, to, _dir, 1.2, 140.0, 520.0, 0.2, 0.5, 2.5, 5.0, _c_main, C_WHITE, {"drag": 3.5})
	_embers = make_particles(10, to, Vector2.UP, 1.0, 15.0, 70.0, 0.4, 0.8, 2.0, 4.0, C_WARM, _c_main, {"drag": 1.5, "grav": Vector2(0, -25)})

func paint(_p: float) -> void:
	if t < _charge_t:
		var k := t / _charge_t
		soft(_muzzle, 5.0 + 14.0 * k, col(_c_main, 0.75))
		soft(_muzzle, 2.0 + 5.0 * k, col(C_WHITE, 0.95))
		streak(_muzzle + _dir * 18.0 * k, _base, 36.0 * k, 2.5, col(_c_main, 0.7 * k))
		ring(_muzzle, 16.0 - 9.0 * k, 2.0, col(_c_main, 0.7))
		return
	var w := 1.0
	var a := 1.0
	if t < _fire_t:
		a = clampf((t - _charge_t) / 0.04, 0.0, 1.0)
		w = 0.65 + 0.35 * a + 0.1 * sin(t * 60.0)
	else:
		var k := clampf((t - _fire_t) / (_end_t - _fire_t), 0.0, 1.0)
		w = 1.0 - 0.82 * _out_quad(k)
		a = 1.0 - k
	if t < _end_t:
		# beam stack: wide glow, color body, white-hot core
		draw_line(_muzzle, to, col(_c_main, 0.16 * a), 30.0 * w, true)
		draw_line(_muzzle, to, col(_c_main, 0.5 * a), 13.0 * w, true)
		draw_line(_muzzle, to, col(C_WHITE, 0.95 * a), 4.0 * w + 0.6, true)
		# muzzle flare
		glow(_muzzle, 30.0 * w, col(_c_main, 0.9 * a), 0.45, C_WHITE)
		streak(_muzzle, _base + 0.6, 46.0 * w, 8.0 * w, col(_c_main, 0.8 * a))
		streak(_muzzle, _base - 0.6, 46.0 * w, 8.0 * w, col(_c_main, 0.8 * a))
		# impact flare
		soft(to, 52.0 * w, col(_c_main, 0.85 * a))
		soft(to, 20.0 * w, col(C_WHITE, a))
		streak(to, _base, 70.0 * w, 10.0 * w, col(C_WHITE, 0.85 * a))
		streak(to, _base + PI * 0.5, 74.0 * w, 9.0 * w, col(_c_main, 0.8 * a))
		ring(to, 26.0 * w, 3.0, col(_c_main, 0.85 * a), _base - 0.7 + t * 3.0, _base + 0.7 + t * 3.0)
		ring(to, 26.0 * w, 3.0, col(_c_main, 0.85 * a), _base - 0.7 + t * 3.0 + PI, _base + 0.7 + t * 3.0 + PI)
	if t >= _charge_t:
		draw_particles(_sparks, t - _charge_t)
		draw_particles(_embers, t - _charge_t)
	# lingering scorch flicker at the impact point
	if t >= _fire_t and t < _end_t + 0.15:
		var k2 := clampf((t - _fire_t) / (_end_t + 0.15 - _fire_t), 0.0, 1.0)
		var aa := (1.0 - k2) * 0.7
		streak(to, _base + 0.5, 44.0 * (1.0 - 0.4 * k2), 6.0, col(_c_main, aa))
		streak(to, _base - 0.5, 44.0 * (1.0 - 0.4 * k2), 6.0, col(C_WARM, aa))
