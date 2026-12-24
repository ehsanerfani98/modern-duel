extends BaseVfx
## 21 - Power up: orange flame aura, rising chevrons and an ember burst (at player).

var _c_main := Color(1.0, 0.5, 0.16)
var _c_hot := Color(1.0, 0.85, 0.42)
var _flames: Array = []
var _embers: Array = []
var _ring_sparks: Array = []
var _arrows: Array = []

func _init_fx() -> void:
	dur = 1.4
	_flames = make_particles(26, to, Vector2.UP, 0.55, 50.0, 170.0, 0.45, 0.9, 10.0, 20.0, Color(1.0, 0.55, 0.16, 0.75), Color(1.0, 0.25, 0.08, 0.0), {"drag": 1.4, "grav": Vector2(0, -70), "jitter": 22.0, "grow": -0.55, "delay_max": 0.45})
	_embers = make_particles(22, to, Vector2.UP, 1.1, 50.0, 210.0, 0.5, 1.0, 2.0, 4.5, _c_hot, _c_main, {"drag": 1.5, "grav": Vector2(0, -55), "jitter": 14.0, "delay_max": 0.4})
	_ring_sparks = make_particles(22, to, Vector2.RIGHT, -1.0, 140.0, 420.0, 0.25, 0.55, 2.5, 5.5, _c_hot, C_WHITE, {"drag": 3.5})
	for i in range(3):
		_arrows.append({"delay": 0.08 + float(i) * 0.16, "x": rng.randf_range(-22.0, 22.0)})

func _draw_arrow(pos: Vector2, size: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array([pos + Vector2(-size * 0.8, size * 0.45), pos + Vector2(0, -size * 0.6), pos + Vector2(size * 0.8, size * 0.45)])
	polyline(pts, color, width)

func paint(_p: float) -> void:
	# pulsing fire aura at the feet
	var pa := pulse(t / dur, 0.15)
	var wob := 0.5 + 0.5 * sin(t * 10.0)
	soft(to + Vector2(0, 6), 72.0 + 6.0 * wob, col(_c_main, 0.3 * pa))
	ring(to, 40.0 + 3.0 * wob, 5.0, col(_c_main, 0.75 * pa))
	ring(to, 40.0 + 3.0 * wob, 2.0, col(_c_hot, 0.9 * pa))
	# burst ring + cross flare
	var f := clampf(t / 0.45, 0.0, 1.0)
	if f < 1.0:
		var a := 1.0 - _smooth(f)
		ring(to, 24.0 + 78.0 * _out_cubic(f), 11.0 * a + 1.5, col(_c_main, 0.35 * a))
		ring(to, 24.0 + 78.0 * _out_cubic(f), 4.5 * a + 0.8, col(_c_hot, 0.85 * a))
		ring(to, 24.0 + 54.0 * _out_cubic(f), 2.0 * a + 0.4, col(C_WHITE, 0.85 * a))
	if t < 0.3:
		var k := t / 0.3
		var a := 1.0 - k
		soft(to + Vector2(0, -8), 82.0 * (1.0 - 0.3 * k), col(_c_main, 0.75 * a))
		soft(to + Vector2(0, -8), 32.0 * (1.0 - 0.3 * k), col(C_WHITE, 0.85 * a))
		for i in range(4):
			var ang := 0.3 + float(i) * PI * 0.5
			streak(to + Vector2(0, -8), ang, 150.0 * (1.0 - 0.4 * k), 11.0 * (1.0 - 0.4 * k), col(_c_hot, 0.85 * a))
	draw_particles(_ring_sparks, t)
	# persistent flame teardrops rising around the body
	for i in range(7):
		var ph := fposmod(t * 1.6 + float(i) / 7.0, 1.0)
		var ang := float(i) * TAU / 7.0 + 0.5
		var rad := 26.0 + 6.0 * sin(t * 7.0 + float(i))
		var pos := to + Vector2.from_angle(ang) * rad + Vector2(0, 6.0 - 30.0 * ph)
		var fa := sin(ph * PI) * pa
		soft(pos, 15.0 - 4.0 * ph, col(_c_main, 0.75 * fa))
		streak(pos + Vector2(0, -6.0 * ph), -PI * 0.5, 26.0 - 8.0 * ph, 9.0 - 3.0 * ph, col(_c_hot, 0.7 * fa))
	draw_particles(_flames, t)
	draw_particles(_embers, t)
	# rising "power" arrows
	for q in _arrows:
		var age: float = t - float(q.delay)
		var life := 0.62
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var a := sin(k * PI)
		var pos := to + Vector2(float(q.x), -44.0 - 52.0 * k)
		var sz := 14.0 + 5.0 * _out_back(minf(k * 3.0, 1.0))
		_draw_arrow(pos, sz * 1.15, col(_c_main, 0.5 * a), sz * 0.7)
		_draw_arrow(pos, sz * 0.9, col(C_WHITE, 0.95 * a), sz * 0.3)
