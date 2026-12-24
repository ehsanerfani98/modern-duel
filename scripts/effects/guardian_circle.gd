extends BaseVfx
## 26 - Guardian circle: a golden rune circle with orbiting ward orbs (at player).

var _c_main := Color(1.0, 0.8, 0.34)
var _c_soft := Color(1.0, 0.95, 0.74)
var _motes: Array = []
var _sdur := 2.5
var _r := 64.0

func _init_fx() -> void:
	dur = _sdur
	_motes = make_particles(18, to, Vector2.UP, 0.9, 26.0, 90.0, 0.6, 1.2, 2.0, 4.0, _c_soft, _c_main, {"drag": 1.4, "grav": Vector2(0, -35), "jitter": 54.0, "delay_max": 0.4})

func _sigil(center: Vector2, radius: float, alpha: float, rot: float) -> void:
	# outer and inner rings
	ring(center, radius, 7.0 * alpha + 1.0, col(_c_main, 0.3 * alpha))
	ring(center, radius, 2.8 * alpha + 0.5, col(_c_main, 0.9 * alpha))
	ring(center, radius, 1.2 * alpha + 0.3, col(_c_soft, 0.85 * alpha))
	ring(center, radius * 0.76, 1.8 * alpha, col(_c_main, 0.75 * alpha))
	ring(center, radius * 0.36, 1.6 * alpha, col(_c_main, 0.65 * alpha))
	# rune ticks between the rings
	for i in range(18):
		var ang := rot + float(i) * TAU / 18.0
		var d := Vector2.from_angle(ang)
		var long := i % 3 == 0
		var r0 := radius * (0.8 if long else 0.86)
		var r1 := radius * 0.97
		draw_line(center + d * r0, center + d * r1, col(_c_soft, (0.9 if long else 0.5) * alpha), 2.4 if long else 1.5, true)
	# rotating triangles (hexagram style markings)
	for t_i in range(2):
		var pts := PackedVector2Array()
		var base := -rot * 0.6 + float(t_i) * PI / 3.0
		for j in range(3):
			pts.append(center + Vector2.from_angle(base + float(j) * TAU / 3.0) * radius * 0.72)
		for j in range(3):
			draw_line(pts[j], pts[(j + 1) % 3], col(_c_main, 0.55 * alpha), 1.6, true)
	# corner nodes
	for i in range(6):
		var ang := -rot + float(i) * TAU / 6.0
		soft(center + Vector2.from_angle(ang) * radius * 0.9, 6.0, col(_c_soft, 0.85 * alpha))

func _orb(center: Vector2, radius: float, ang: float, alpha: float, size: float) -> void:
	var pos := center + Vector2.from_angle(ang) * radius
	# tail along the orbit
	for i in range(1, 6):
		var ta := ang - float(i) * 0.11
		soft(center + Vector2.from_angle(ta) * radius, size * (1.0 - 0.15 * float(i)) * 1.4, col(_c_main, 0.4 * alpha * (1.0 - float(i) / 6.0)))
	glow(pos, size * 2.6, col(_c_main, 0.9 * alpha), 0.45, _c_soft)
	soft(pos, size * 0.7, col(C_WHITE, 0.95 * alpha))

func paint(_p: float) -> void:
	var in_k := clampf(t / 0.35, 0.0, 1.0)
	var out_k := clampf((t - (_sdur - 0.45)) / 0.45, 0.0, 1.0)
	var a := clampf(in_k * 1.6, 0.0, 1.0) * (1.0 - _smooth(out_k))
	var sc := _out_back(in_k) * (1.0 - 0.1 * out_k)
	if a <= 0.01:
		return
	var r := _r * sc
	# floor glow under the sigil
	soft(to, r * 1.55, col(_c_main, 0.24 * a))
	_sigil(to, r, a, t * 0.9)
	# inner pulse wave
	if in_k >= 1.0 and out_k <= 0.0:
		var ph := fposmod(t * 1.1, 1.0)
		ring(to, r * 0.2 + r * 0.8 * ph, 2.6 * (1.0 - ph), col(_c_main, 0.5 * (1.0 - ph) * a))
	# five orbiting ward orbs
	for i in range(5):
		var ang := t * 1.9 + float(i) * TAU / 5.0
		_orb(to + Vector2(0, 4.0 * sin(t * 3.0 + float(i))), r * 0.88, ang, a, 5.0)
	# appear burst
	if t < 0.36:
		var k := t / 0.36
		var aa := 1.0 - k
		ring(to, 20.0 + 66.0 * _out_cubic(k), 6.0 * aa + 1.0, col(_c_main, 0.85 * aa))
		soft(to, 58.0 * (1.0 - 0.3 * k), col(_c_soft, 0.55 * aa))
		for i in range(12):
			var ang2 := float(i) * TAU / 12.0 + 0.2
			streak(to + Vector2.from_angle(ang2) * (30.0 + 50.0 * _out_cubic(k)), ang2, 34.0, 4.5, col(_c_soft, 0.8 * aa))
	# release burst
	if out_k > 0.0:
		var a2 := sin(out_k * PI) * 0.8
		ring(to, 26.0 + 80.0 * _out_cubic(out_k), 5.0 * (1.0 - out_k) + 1.0, col(_c_main, 0.8 * a2))
		for i in range(10):
			var ang3 := -t * 0.9 + float(i) * TAU / 10.0
			streak(to + Vector2.from_angle(ang3) * (40.0 + 54.0 * _out_cubic(out_k)), ang3, 36.0, 5.0, col(_c_soft, 0.75 * a2))
	draw_particles(_motes, t, a * 0.85)
