extends BaseVfx
## 18 - Health orb: a glowing green orb drops from the enemy and flies into the player (player -> enemy).
## `to` is the enemy (orb spawn), `from` is the player (orb destination).

var _c_main := Color(0.35, 1.0, 0.52)
var _c_soft := Color(0.65, 1.0, 0.8)
var _start := Vector2.ZERO
var _ctrl := Vector2.ZERO
var _arrive_t := 0.72
var _sparkles: Array = []
var _burst: Array = []
var _plus_delay := 0.0

func _init_fx() -> void:
	dur = 1.35
	_start = to + Vector2(0, -70)
	var dest := from
	var dist := _start.distance_to(dest)
	var mid := (_start + dest) * 0.5
	_ctrl = mid + Vector2(0, -dist * 0.22)
	_sparkles = make_particles(16, _start, Vector2.UP, -1.0, 30.0, 110.0, 0.35, 0.7, 2.5, 5.0, _c_main, C_WHITE, {"drag": 1.8})
	_burst = make_particles(22, dest, Vector2.UP, -1.0, 70.0, 260.0, 0.35, 0.7, 2.5, 5.5, _c_main, C_WHITE, {"drag": 3.0, "grav": Vector2(0, -40)})

func _orbit(f: float) -> Vector2:
	var u := clampf(f, 0.0, 1.0)
	var inv := 1.0 - u
	return _start * inv * inv + _ctrl * 2.0 * inv * u + from * u * u

func paint(_p: float) -> void:
	# spawn flash at the enemy
	if t < 0.22:
		var k := t / 0.22
		var a := 1.0 - k
		soft(_start, 44.0 * (1.0 - 0.4 * k), col(_c_main, 0.75 * a))
		soft(_start, 16.0, col(C_WHITE, 0.85 * a))
		ring(_start, 8.0 + 34.0 * _out_cubic(k), 3.0 * a + 0.6, col(_c_main, 0.8 * a))
	if t < _arrive_t:
		var f := _out_quad(clampf(t / _arrive_t, 0.0, 1.0))
		var pos := _orbit(f)
		# sparkle trail
		for i in range(1, 9):
			var tp := f - float(i) * 0.04
			if tp > 0.0:
				var px := _orbit(tp)
				soft(px + Vector2.from_angle(t * 12.0 + float(i)) * 4.0, 8.0 - float(i) * 0.7, col(_c_main, 0.5 * (1.0 - float(i) / 9.0)))
		# orb: glow + orb body + heart mark
		var s := 1.0 + 0.1 * sin(t * 18.0)
		soft(pos, 34.0 * s, col(_c_main, 0.8))
		soft(pos, 16.0 * s, col(C_WHITE, 0.9))
		draw_circle(pos, 13.0 * s, Color(_c_main.r * 0.55, _c_main.g * 0.9, _c_main.b * 0.65, 0.95))
		draw_circle(pos + Vector2(-4, -4), 4.0 * s, Color(1.0, 1.0, 1.0, 0.85))
		# small heart
		var hs := 6.5 * s
		draw_circle(pos + Vector2(-hs * 0.42, -hs * 0.1), hs * 0.52, Color(1.0, 1.0, 1.0, 0.95))
		draw_circle(pos + Vector2(hs * 0.42, -hs * 0.1), hs * 0.52, Color(1.0, 1.0, 1.0, 0.95))
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-hs * 0.92, hs * 0.12), pos + Vector2(hs * 0.92, hs * 0.12), pos + Vector2(0, hs * 1.15)]), Color(1.0, 1.0, 1.0, 0.95))
		for i in range(4):
			var ang := t * 4.0 + float(i) * TAU / 4.0
			streak(pos + Vector2.from_angle(ang) * 20.0, ang, 8.0, 2.5, col(C_WHITE, 0.8))
		draw_particles(_sparkles, t, 0.0)
	else:
		var lt := t - _arrive_t
		var k := clampf(lt / 0.35, 0.0, 1.0)
		var a := 1.0 - k
		soft(from, 70.0 * (1.0 - 0.35 * k), col(_c_main, 0.8 * a))
		soft(from, 26.0, col(C_WHITE, 0.85 * a))
		ring(from, 14.0 + 62.0 * _out_cubic(k), 8.0 * a + 1.0, col(_c_main, 0.4 * a))
		ring(from, 14.0 + 62.0 * _out_cubic(k), 3.5 * a + 0.6, col(_c_main, 0.85 * a))
		ring(from, 8.0 + 36.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WHITE, 0.8 * a))
		draw_particles(_burst, lt)
		# rising plus sign drawn with streaks
		if lt < 0.7:
			var pk := lt / 0.7
			var pa := sin(pk * PI)
			var pp := from + Vector2(0, -20.0 - 38.0 * pk)
			var ps := 7.0 + 3.0 * _out_back(minf(pk * 3.0, 1.0))
			streak(pp, 0.0, ps * 2.2, ps * 0.72, col(_c_main, 0.4 * pa))
			streak(pp, PI * 0.5, ps * 2.2, ps * 0.72, col(_c_main, 0.4 * pa))
			streak(pp, 0.0, ps * 2.2, ps * 0.42, col(C_WHITE, pa))
			streak(pp, PI * 0.5, ps * 2.2, ps * 0.42, col(C_WHITE, pa))
