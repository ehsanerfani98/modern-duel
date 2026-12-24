extends BaseVfx
## 04 - Plasma bolt: charge-up, glowing orb with trail, plasma burst on impact.

var _dir := Vector2.RIGHT
var _base := 0.0
var _muzzle := Vector2.ZERO
var _launch_t := 0.16
var _hit_t := 0.58
var _burst: Array = []
var _embers: Array = []
var _smoke: Array = []
var _c_main := Color(0.32, 0.85, 1.0)
var _c_alt := Color(0.72, 0.45, 1.0)

func _init_fx() -> void:
	dur = 1.15
	_dir = aim_dir()
	_base = _dir.angle()
	_muzzle = from + _dir * 26.0
	_burst = make_particles(30, to, _dir, -1.0, 140.0, 520.0, 0.25, 0.6, 3.0, 7.5, _c_main, C_WHITE, {"drag": 3.2})
	for i in range(_burst.size()):
		if i % 3 == 0:
			_burst[i].col = _c_alt
	_embers = make_particles(12, to, Vector2.UP, -1.0, 15.0, 70.0, 0.5, 1.0, 2.0, 4.0, _c_main, C_WHITE, {"drag": 1.6, "grav": Vector2(0, -30)})
	_smoke = make_particles(6, to, Vector2.UP, 0.9, 20.0, 80.0, 0.5, 0.9, 10.0, 18.0, Color(0.45, 0.5, 0.75, 0.3), Color(0.3, 0.3, 0.45, 0.0), {"drag": 2.0, "grow": 1.6})

func paint(_p: float) -> void:
	if t < _launch_t:
		var k := t / _launch_t
		glow(_muzzle, 8.0 + 20.0 * k, col(_c_main, 0.8), 0.45, C_WHITE)
		ring(_muzzle, 34.0 - 24.0 * k, 2.5, col(_c_main, 0.75 * k))
		for i in range(6):
			var ang := _base + float(i) * TAU / 6.0 + t * 5.0
			soft(_muzzle + Vector2.from_angle(ang) * (34.0 - 28.0 * k), 4.0, col(_c_alt, 0.4 + 0.5 * k))
		return
	var fly := clampf((t - _launch_t) / (_hit_t - _launch_t), 0.0, 1.0)
	if t < _hit_t:
		var head := _muzzle.lerp(to, fly)
		streak(head - _dir * 34.0, _base, 80.0, 22.0, col(_c_main, 0.55))
		for i in range(1, 9):
			var tp := fly - float(i) * 0.038
			if tp > 0.0:
				var px := _muzzle.lerp(to, tp)
				var cc := _c_main.lerp(_c_alt, float(i) / 9.0)
				soft(px + _dir.orthogonal() * sin(t * 30.0 + float(i)) * 3.0, 13.0 - float(i) * 1.0, col(cc, 0.5 * (1.0 - float(i) / 10.0)))
		soft(head, 32.0, col(_c_main, 0.85))
		soft(head, 16.0, col(_c_alt, 0.75))
		soft(head, 8.0, col(C_WHITE, 0.95))
		ring(head, 15.0, 2.4, col(_c_alt, 0.85), t * 11.0, t * 11.0 + 2.0)
		ring(head, 15.0, 2.4, col(_c_alt, 0.85), t * 11.0 + PI, t * 11.0 + PI + 2.0)
		return
	var lt := t - _hit_t
	var k := clampf(lt / 0.6, 0.0, 1.0)
	var a := 1.0 - k
	if k < 1.0:
		soft(to, 74.0 * (1.0 - 0.4 * k), col(_c_main, 0.85 * a))
		soft(to, 28.0 * (1.0 - 0.3 * k), col(C_WHITE, a))
		ring(to, 14.0 + 96.0 * _out_cubic(k), 8.0 * a + 1.0, col(_c_main, 0.8 * a))
		ring(to, 8.0 + 62.0 * _out_cubic(k), 4.0 * a + 0.6, col(_c_alt, 0.75 * a))
		for i in range(6):
			var ang := float(i) * TAU / 6.0 + 0.35
			streak(to + Vector2.from_angle(ang) * (20.0 + 46.0 * _out_cubic(k)), ang, 52.0 * (1.0 - 0.4 * k), 7.0, col(_c_main, 0.75 * a))
	draw_particles(_burst, lt)
	draw_particles(_embers, lt)
	draw_particles(_smoke, lt)
