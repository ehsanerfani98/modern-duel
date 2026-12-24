extends BaseVfx
## 07 - Chain lightning: jittering jagged bolts, branch arcs, impact burst.

var _dir := Vector2.RIGHT
var _base := 0.0
var _muzzle := Vector2.ZERO
var _start_t := 0.04
var _end_t := 0.34
var _fade_end := 0.64
var _sparks: Array = []
var _c_main := Color(0.62, 0.72, 1.0)
var _c_core := Color(0.92, 0.96, 1.0)

func _init_fx() -> void:
	dur = 0.85
	_dir = aim_dir()
	_base = _dir.angle()
	_muzzle = from + _dir * 26.0
	_sparks = make_particles(26, to, _dir, -1.0, 120.0, 520.0, 0.18, 0.45, 2.0, 5.0, _c_main, C_WHITE, {"drag": 4.0})

func _bolt(a: Vector2, b: Vector2, step: float, amp: float, seed_f: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var d := b - a
	var total := d.length()
	var n := maxi(2, int(total / step))
	var normal := Vector2(-d.y, d.x).normalized() if total > 0.001 else Vector2.UP
	var r := RandomNumberGenerator.new()
	r.seed = int(seed_f * 100003.0) + 17
	pts.append(a)
	for i in range(1, n):
		var f := float(i) / float(n)
		pts.append(a + d * f + normal * r.randf_range(-amp, amp) * sin(f * PI))
	pts.append(b)
	return pts

func paint(_p: float) -> void:
	var frame := int(t * 22.0)
	if t < _start_t:
		var k := t / _start_t
		soft(_muzzle, 6.0 + 16.0 * k, col(_c_main, 0.8))
		soft(_muzzle, 3.0 + 5.0 * k, col(C_WHITE, 0.9))
		for i in range(5):
			var ang := _base + float(i) * TAU / 5.0 + t * 30.0
			streak(_muzzle + Vector2.from_angle(ang) * 10.0, ang, 24.0, 3.5, col(_c_main, 0.6 * k))
		return
	if t > _fade_end:
		draw_particles(_sparks, t - _start_t)
		return
	var k_fade := 1.0 - clampf((t - _end_t) / (_fade_end - _end_t), 0.0, 1.0)
	var alpha := k_fade * (0.72 + 0.28 * sin(t * 90.0 + float(frame))) * clampf((t - _start_t) / 0.02, 0.0, 1.0)
	var bolt := _bolt(_muzzle, to, 26.0, 18.0, float(frame) + 1.0)
	polyline(bolt, col(_c_main, 0.2 * alpha), 18.0)
	polyline(bolt, col(_c_main, 0.55 * alpha), 8.0)
	polyline(bolt, col(_c_core, 0.95 * alpha), 2.8)
	# branches
	for bi in range(3):
		var f0 := 0.28 + 0.2 * float(bi) + 0.05 * sin(t * 40.0 + float(bi))
		var idx := clampi(int(float(bolt.size()) * f0), 0, bolt.size() - 1)
		var p_start := bolt[idx]
		var target := to + Vector2.from_angle(_base + (float(bi) - 1.0) * 1.25 + 0.4 * sin(t * 30.0 + float(bi) * 2.0)) * (46.0 + 18.0 * float(bi))
		var br := _bolt(p_start, target, 18.0, 12.0, float(frame) * 3.0 + float(bi) + 7.0)
		polyline(br, col(_c_main, 0.5 * alpha), 4.5)
		polyline(br, col(_c_core, 0.85 * alpha), 1.6)
	# glow at both ends
	soft(_muzzle, 24.0 * alpha + 6.0, col(_c_main, 0.8 * alpha))
	soft(_muzzle, 9.0, col(C_WHITE, 0.9 * alpha))
	soft(to, 44.0 * alpha + 8.0, col(_c_main, 0.85 * alpha))
	soft(to, 18.0, col(C_WHITE, 0.9 * alpha))
	if t < _end_t + 0.12:
		ring(to, 36.0, 2.6, col(_c_main, 0.7 * alpha))
		for i in range(6):
			var ang := _base + PI + (float(i) - 2.5) * 0.45
			streak(to + Vector2.from_angle(ang) * 28.0, ang, 48.0, 5.5, col(_c_main, 0.75 * alpha))
	draw_particles(_sparks, t - _start_t)
