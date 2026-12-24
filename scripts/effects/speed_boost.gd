extends BaseVfx
## 20 - Speed boost: cyan wind streaks and chevrons rush forward around the player (at player).
## `from == to` is the player. The streaks run toward the enemy when `aim_dir` points right.

var _c_main := Color(0.32, 0.9, 1.0)
var _c_soft := Color(0.72, 0.96, 1.0)
var _streaks: Array = []
var _chevrons: Array = []
var _sparks: Array = []
var _dir := Vector2.RIGHT

func _init_fx() -> void:
	dur = 1.15
	_dir = Vector2.RIGHT
	for i in range(18):
		_streaks.append({
			"x": rng.randf_range(-150.0, 30.0),
			"y": rng.randf_range(-54.0, 54.0),
			"len": rng.randf_range(40.0, 110.0),
			"delay": rng.randf_range(0.0, 0.42),
			"life": rng.randf_range(0.3, 0.5),
			"width": rng.randf_range(3.0, 6.5),
			"speed": rng.randf_range(520.0, 900.0),
		})
	for i in range(4):
		_chevrons.append({"delay": 0.06 + float(i) * 0.13, "y": rng.randf_range(-22.0, 22.0), "size": rng.randf_range(14.0, 20.0)})
	_sparks = make_particles(16, to, _dir, 0.9, 120.0, 420.0, 0.25, 0.5, 2.5, 5.0, _c_main, C_WHITE, {"drag": 3.5})
	_sparks.append_array(make_particles(10, to, _dir.rotated(PI), 1.1, 80.0, 260.0, 0.25, 0.5, 2.0, 4.0, _c_soft, _c_main, {"drag": 3.5}))

func _draw_chevron(pos: Vector2, size: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array([pos + Vector2(-size * 0.55, -size), pos + Vector2(size * 0.45, 0), pos + Vector2(-size * 0.55, size)])
	polyline(pts, color, width)

func paint(_p: float) -> void:
	# aura at the feet
	var pa := pulse(t / dur, 0.15)
	soft(to, 62.0, col(_c_main, 0.26 * pa))
	ring(to, 38.0 + 3.0 * sin(t * 14.0), 3.0, col(_c_main, 0.55 * pa))
	# burst ring at start
	var f := clampf(t / 0.4, 0.0, 1.0)
	if f < 1.0:
		var a := 1.0 - _smooth(f)
		ring(to, 26.0 + 58.0 * _out_cubic(f), 6.0 * a + 1.0, col(_c_main, 0.8 * a))
		ring(to, 26.0 + 44.0 * _out_cubic(f), 2.4 * a + 0.5, col(C_WHITE, 0.85 * a))
	# speed lines rushing forward
	for q in _streaks:
		var age: float = t - float(q.delay)
		var life: float = q.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var a := sin(k * PI)
		var head_x: float = float(q.x) + float(q.speed) * age
		var pos := to + Vector2(head_x, float(q.y))
		var ln: float = float(q.len) * (0.6 + 0.4 * a)
		streak(pos, 0.0, ln, float(q.width) * 1.9, col(_c_main, 0.35 * a))
		streak(pos, 0.0, ln, float(q.width) * 0.8, col(_c_soft, 0.9 * a))
		streak(pos + Vector2(ln * 0.3, 0.0), 0.0, ln * 0.35, float(q.width) * 0.32, col(C_WHITE, 0.95 * a))
	# chevrons
	for c in _chevrons:
		var age: float = t - float(c.delay)
		var life := 0.42
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var a := (1.0 - _smooth(seg(k, 0.55, 1.0))) * clampf(k * 6.0, 0.0, 1.0)
		var pos := to + Vector2(-34.0 + 120.0 * k, float(c.y))
		var sz: float = float(c.size) * (0.8 + 0.3 * k)
		_draw_chevron(pos, sz, col(_c_main, 0.5 * a), sz * 0.55)
		_draw_chevron(pos, sz * 0.8, col(C_WHITE, 0.95 * a), sz * 0.26)
	# afterimage ghosts behind the player
	for gi in range(3):
		var gk := clampf((t - 0.04 - float(gi) * 0.07) / 0.4, 0.0, 1.0)
		if gk > 0.0 and gk < 1.0:
			var ga := (1.0 - gk) * 0.35
			var gp := to + Vector2(-26.0 - float(gi) * 22.0 - 30.0 * gk, 0.0)
			ring(gp, 30.0 - float(gi) * 3.0, 6.0, col(_c_main, 0.5 * ga))
			ring(gp, 30.0 - float(gi) * 3.0, 2.0, col(C_WHITE, 0.8 * ga))
	draw_particles(_sparks, t)
