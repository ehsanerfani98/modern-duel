extends BaseVfx
## 22 - Energy shield: a cyan bubble pops around the player with hex marks and a shine sweep (at player).

var _c_main := Color(0.42, 0.9, 1.0)
var _c_soft := Color(0.8, 0.97, 1.0)
var _motes: Array = []
var _sdur := 2.45
var _r := 52.0

func _init_fx() -> void:
	dur = _sdur
	_motes = make_particles(14, to, Vector2.RIGHT, -1.0, 14.0, 46.0, 0.8, 1.4, 2.0, 3.5, _c_soft, _c_main, {"drag": 1.0, "full": true, "jitter": 46.0, "delay_max": 0.5})

func _hex_ring(center: Vector2, radius: float, size: float, alpha: float, rot: float) -> void:
	for i in range(6):
		var hc := center + Vector2.from_angle(rot + float(i) * TAU / 6.0) * radius
		var pts := place(hc, shape_ngon(6, rot), 0.0, size)
		for j in range(6):
			var p0 := pts[j]
			var p1 := pts[(j + 1) % 6]
			if p0.distance_to(center) < _r * 0.96 and p1.distance_to(center) < _r * 0.96:
				draw_line(p0, p1, col(_c_main, 0.32 * alpha), 1.6, true)

func paint(_p: float) -> void:
	# appear with overshoot, fade out at the end
	var in_k := clampf(t / 0.24, 0.0, 1.0)
	var out_k := clampf((t - (_sdur - 0.4)) / 0.4, 0.0, 1.0)
	var sc := _out_back(in_k) * (1.0 - 0.12 * _in_quad(out_k))
	var a := clampf(in_k * 1.6, 0.0, 1.0) * (1.0 - _smooth(out_k))
	var r := _r * sc
	if a <= 0.01 or sc <= 0.01:
		return
	var pulse := 0.88 + 0.12 * sin(t * 7.0)
	var dir := Vector2.from_angle(t * 1.4 - 0.6)
	# bubble fill + inner glow
	soft(to, r * 1.55, col(_c_main, 0.2 * a))
	draw_circle(to, r, Color(_c_main.r * 0.3, _c_main.g * 0.5, _c_main.b * 0.7, 0.16 * a))
	draw_circle(to, r * 0.72, Color(_c_main.r, _c_main.g, _c_main.b, 0.08 * a))
	# hex marks inside the bubble
	_hex_ring(to, r * 0.52, r * 0.2, a, t * 0.5)
	_hex_ring(to, r * 0.88, r * 0.16, a * 0.7, -t * 0.4)
	# rim
	ring(to, r, 12.0 * a, col(_c_main, 0.16 * a))
	ring(to, r, 4.0 * a, col(_c_main, 0.55 * a))
	ring(to, r - 1.0, 1.8 * a + 0.3, col(C_WHITE, 0.95 * a * pulse))
	# rotating shine sweep on the rim
	ring(to, r + 2.0, 3.2 * a, col(_c_soft, 0.9 * a), dir.angle() - 0.55, dir.angle() + 0.55)
	ring(to, r + 2.0, 3.2 * a, col(_c_soft, 0.7 * a), dir.angle() + PI - 0.3, dir.angle() + PI + 0.3)
	# specular highlight blobs
	soft(to + Vector2.from_angle(-2.2) * r * 0.62, r * 0.3, col(C_WHITE, 0.32 * a))
	soft(to + Vector2.from_angle(-2.5) * r * 0.5, r * 0.16, col(C_WHITE, 0.4 * a))
	# orbital arcs
	for i in range(3):
		var a0 := t * 2.2 + float(i) * TAU / 3.0
		ring(to, r + 8.0 * sc, 2.0, col(_c_main, 0.6 * a), a0, a0 + 0.6)
	# pop sparkles at the start
	if t < 0.32:
		var k := t / 0.32
		var aa := 1.0 - k
		for i in range(10):
			var ang := float(i) * TAU / 10.0 + 0.15
			streak(to + Vector2.from_angle(ang) * (r * 0.8 + 26.0 * _out_cubic(k)), ang, 34.0, 5.0, col(_c_soft, 0.8 * aa))
		soft(to, r * 1.2, col(_c_soft, 0.45 * aa))
	draw_particles(_motes, t, a * 0.7)
