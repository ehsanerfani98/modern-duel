extends BaseVfx
## 30 - Poison: toxic green cloud with rising bubbles on the target (at enemy).

var _c_main := Color(0.42, 1.0, 0.35)
var _c_acid := Color(0.75, 1.0, 0.4)
var _c_core := Color(0.85, 1.0, 0.7)
var _fumes: Array = []
var _bubbles: Array = []
var _drips: Array = []
var _base_blobs: Array = []

func _init_fx() -> void:
	dur = 2.0
	_fumes = make_particles(22, to, Vector2.UP, 0.8, 30.0, 110.0, 0.6, 1.1, 10.0, 22.0, Color(0.35, 0.95, 0.35, 0.38), Color(0.3, 0.6, 0.25, 0.0), {"drag": 1.4, "grav": Vector2(0, -44), "jitter": 22.0, "grow": 1.2, "delay_max": 0.3})
	for i in range(16):
		_bubbles.append({
			"x": rng.randf_range(-30.0, 30.0),
			"y": rng.randf_range(-8.0, 14.0),
			"delay": rng.randf_range(0.0, 1.1),
			"life": rng.randf_range(0.45, 0.8),
			"size": rng.randf_range(3.5, 8.0),
		})
	for i in range(10):
		_drips.append({"x": rng.randf_range(-36.0, 36.0), "y": rng.randf_range(-30.0, -12.0), "delay": rng.randf_range(0.05, 0.7), "speed": rng.randf_range(40.0, 90.0), "size": rng.randf_range(2.5, 4.5)})
	for i in range(7):
		var ang := rng.randf() * TAU
		_base_blobs.append({"off": Vector2.from_angle(ang) * rng.randf_range(4.0, 26.0), "size": rng.randf_range(16.0, 28.0), "ph": rng.randf() * TAU})

func paint(_p: float) -> void:
	var pa := pulse(t / dur, 0.15)
	# toxic puddle glow at the feet
	soft(to + Vector2(0, 8), 66.0, col(_c_main, 0.3 * pa))
	draw_circle(to + Vector2(0, 8), 36.0, Color(_c_main.r * 0.2, _c_main.g * 0.5, _c_main.b * 0.2, 0.3 * pa))
	ring(to + Vector2(0, 8), 36.0 + 2.0 * sin(t * 8.0), 3.0, col(_c_main, 0.65 * pa))
	# bubbling inner puddle
	for b in _base_blobs:
		var bp := to + Vector2(0, 8) + (b.off as Vector2)
		var bs: float = b.size * (0.8 + 0.2 * sin(t * 6.0 + float(b.ph)))
		soft(bp, bs, col(_c_main, 0.38 * pa))
		soft(bp - Vector2(bs * 0.25, bs * 0.25), bs * 0.45, col(_c_acid, 0.4 * pa))
	# acid drips falling from the cloud
	for d in _drips:
		var age: float = t - float(d.delay)
		var life := 0.45
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var pos := to + Vector2(float(d.x), float(d.y) + float(d.speed) * age)
		var a := sin(k * PI) * 0.95 * pa
		streak(pos, PI * 0.5, float(d.size) * 4.0, float(d.size) * 1.3, col(_c_main, 0.8 * a))
		soft(pos, float(d.size) * 1.6, col(_c_core, 0.9 * a))
		if k > 0.82:
			# tiny splash when the drip lands
			var sk := (k - 0.82) / 0.18
			ring(to + Vector2(float(d.x), 30.0), 3.0 + 10.0 * sk, 2.0 * (1.0 - sk), col(_c_acid, 0.8 * (1.0 - sk) * pa))
	# rising toxic bubbles
	for q in _bubbles:
		var age: float = t - float(q.delay)
		var life: float = q.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var bob := sin(age * 14.0 + float(q.x)) * 3.0
		var pos := to + Vector2(float(q.x) + bob, float(q.y) - 46.0 * age)
		var sz: float = float(q.size) * (0.6 + 0.6 * _out_back(minf(k * 3.0, 1.0))) * (1.0 - 0.5 * _in_quad(clampf((k - 0.82) / 0.18, 0.0, 1.0)))
		var a := pa * clampf(k * 5.0, 0.0, 1.0) * (1.0 - _smooth(seg(k, 0.8, 1.0)))
		if sz <= 0.2:
			continue
		ring(pos, sz, 2.6, col(_c_main, 0.8 * a))
		ring(pos, sz, 1.2, col(_c_acid, 0.9 * a))
		draw_circle(pos, sz * 0.8, Color(_c_main.r, _c_main.g, _c_main.b, 0.18 * a))
		soft(pos + Vector2(-sz * 0.35, -sz * 0.35), sz * 0.55, col(C_WHITE, 0.5 * a))
		soft(pos, sz * 2.0, col(_c_main, 0.22 * a))
	# splat marks popping at the start
	if t < 0.26:
		var k := t / 0.26
		var a := 1.0 - k
		soft(to, 58.0 * (1.0 - 0.3 * k), col(_c_main, 0.7 * a))
		ring(to + Vector2(0, 6), 8.0 + 42.0 * _out_cubic(k), 5.0 * a + 0.8, col(_c_main, 0.85 * a))
		for i in range(7):
			var ang := float(i) * TAU / 7.0 + 0.3
			streak(to + Vector2.from_angle(ang) * (22.0 + 28.0 * _out_cubic(k)), ang, 28.0 * (1.0 - 0.4 * k), 7.0, col(_c_acid, 0.8 * a))
	draw_particles(_fumes, t, pa)
