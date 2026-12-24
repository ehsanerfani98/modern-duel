extends BaseVfx
## 24 - Ice armor: frost crystals orbit the player, snap into a shell and melt away (at player).

var _c_main := Color(0.58, 0.88, 1.0)
var _c_soft := Color(0.88, 0.97, 1.0)
var _snow: Array = []
var _mist: Array = []
var _sdur := 2.3
var _r := 50.0

func _init_fx() -> void:
	dur = _sdur
	_snow = make_particles(24, to, Vector2.RIGHT, -1.0, 14.0, 54.0, 0.8, 1.4, 2.0, 4.0, _c_soft, _c_main, {"drag": 1.2, "full": true, "jitter": 44.0, "delay_max": 0.3})
	_mist = make_particles(10, to, Vector2.RIGHT, -1.0, 20.0, 70.0, 0.5, 0.8, 12.0, 22.0, Color(0.65, 0.88, 1.0, 0.3), Color(0.6, 0.8, 1.0, 0.0), {"drag": 2.0, "grow": 1.3, "jitter": 30.0})

func _draw_crystal(center: Vector2, ang: float, size: float, alpha: float) -> void:
	var axis := Vector2.from_angle(ang)
	var perp := axis.orthogonal()
	# diamond shard with two tones
	var outer := PackedVector2Array([center + axis * size * 1.45, center + perp * size * 0.52, center - axis * size * 0.75, center - perp * size * 0.52])
	var inner := PackedVector2Array([center + axis * size * 1.05, center + perp * size * 0.28, center - axis * size * 0.5, center - perp * size * 0.28])
	poly(place(outer[0], [Vector2.ZERO], 0.0, 1.0), col(_c_main, 0.0))
	poly(outer, col(_c_main, 0.85 * alpha))
	poly(inner, col(_c_soft, 0.9 * alpha))
	soft(center, size * 1.6, col(_c_main, 0.4 * alpha))

func paint(_p: float) -> void:
	var in_k := clampf(t / 0.35, 0.0, 1.0)
	var out_k := clampf((t - (_sdur - 0.45)) / 0.45, 0.0, 1.0)
	var a := clampf(in_k * 1.5, 0.0, 1.0) * (1.0 - _smooth(out_k))
	var shell := _out_cubic(clampf(t / 0.42, 0.0, 1.0))
	if a <= 0.01:
		return
	# cold aura + rim
	soft(to, _r * 1.75, col(_c_main, 0.22 * a))
	draw_circle(to, _r * (0.45 + 0.55 * shell), Color(_c_main.r * 0.4, _c_main.g * 0.55, _c_main.b * 0.75, 0.18 * a))
	var rim_r := _r * (0.45 + 0.55 * shell) + 6.0 * _in_quad(out_k)
	ring(to, rim_r, 10.0 * a, col(_c_main, 0.18 * a))
	ring(to, rim_r, 3.5 * a, col(_c_main, 0.6 * a))
	# frosted arcs on the shell
	for i in range(4):
		var a0 := t * 0.9 + float(i) * TAU / 4.0
		ring(to, rim_r, 2.4 * a, col(_c_soft, 0.9 * a), a0, a0 + 0.85)
	# 8 crystals: first they spiral far out, then snap to the shell radius
	for i in range(8):
		var ang := float(i) * TAU / 8.0 + t * (2.6 * (1.0 - shell) + 0.35)
		var orbit_r: float = lerpf(96.0, _r + 2.0, shell) + 14.0 * _in_quad(out_k)
		var pos := to + Vector2.from_angle(ang) * orbit_r
		var sz := 11.0 + 2.0 * sin(t * 5.0 + float(i)) + 3.0 * out_k
		# trail while spiralling in
		if shell < 0.98:
			var ang_prev := ang - 0.14
			streak(to + Vector2.from_angle(ang_prev) * orbit_r, ang_prev + PI * 0.5, 34.0, 8.0, col(_c_main, 0.45 * a))
		_draw_crystal(pos, ang + PI * 0.5, sz, a * clampf(in_k * 1.4, 0.0, 1.0))
	# snap-in ring
	if t > 0.36 and t < 0.8:
		var k := (t - 0.36) / 0.44
		var aa := (1.0 - _smooth(k)) * 0.9
		ring(to, 30.0 + 46.0 * _out_cubic(k), 5.0 * aa + 0.8, col(_c_soft, 0.8 * aa))
		ring(to, 30.0 + 30.0 * _out_cubic(k), 2.0 * aa + 0.4, col(C_WHITE, 0.9 * aa))
	# fresh snow burst at appear
	if t < 0.4:
		var k := t / 0.4
		var aa := 1.0 - k
		for i in range(8):
			var ang2 := float(i) * TAU / 8.0 + 0.3
			streak(to + Vector2.from_angle(ang2) * (34.0 + 30.0 * _out_cubic(k)), ang2, 30.0, 4.5, col(_c_soft, 0.8 * aa))
		soft(to, 44.0, col(_c_soft, 0.4 * aa))
	draw_particles(_snow, t, a * 0.85)
	if out_k > 0.0:
		draw_particles(_mist, out_k * 0.8, a)
