extends BaseVfx
## 15 - Hit taken: red impact flash, sparks and a cracking ring on the player (at player).

var _c_main := Color(1.0, 0.3, 0.24)
var _sparks: Array = []
var _smoke: Array = []

func _init_fx() -> void:
	dur = 0.8
	_sparks = make_particles(20, to, Vector2.RIGHT, -1.0, 160.0, 560.0, 0.2, 0.5, 2.5, 6.0, _c_main, C_WARM, {"drag": 4.0})
	_smoke = make_particles(5, to, Vector2.UP, -1.0, 20.0, 70.0, 0.4, 0.7, 8.0, 14.0, Color(0.6, 0.35, 0.32, 0.3), Color(0.4, 0.25, 0.3, 0.0), {"drag": 2.5, "grow": 1.6})

func paint(_p: float) -> void:
	if t < 0.22:
		var k := t / 0.22
		var a := 1.0 - k
		soft(to, 90.0 * (1.0 - 0.35 * k), col(_c_main, 0.75 * a))
		soft(to, 34.0 * (1.0 - 0.3 * k), col(C_WHITE, 0.9 * a))
		# jagged impact star
		for i in range(7):
			var ang := float(i) * TAU / 7.0 + 0.3
			streak(to + Vector2.from_angle(ang) * (16.0 + 34.0 * _out_cubic(k)), ang, 58.0 * (1.0 - 0.4 * k), 9.0 * (1.0 - 0.3 * k), col(_c_main, 0.85 * a))
			streak(to + Vector2.from_angle(ang) * (12.0 + 22.0 * _out_cubic(k)), ang, 38.0 * (1.0 - 0.4 * k), 4.0, col(C_WHITE, 0.85 * a))
	var f := clampf(t / 0.45, 0.0, 1.0)
	if f < 1.0:
		var a := 1.0 - _smooth(f)
		var r := 26.0 + 74.0 * _out_cubic(f)
		ring(to, r, 10.0 * a + 1.5, col(_c_main, 0.35 * a))
		ring(to, r, 4.0 * a + 0.8, col(_c_main, 0.85 * a))
		ring(to, r * 0.72, 2.0 * a + 0.4, col(C_WARM, 0.6 * a))
	# lingering red crack lines
	if t > 0.08 and t < 0.62:
		var ma := 1.0 - _smooth((t - 0.08) / 0.54)
		for i in range(5):
			var ang := 0.3 + float(i) * 1.257
			var p0 := to + Vector2.from_angle(ang) * 16.0
			var p1 := to + Vector2.from_angle(ang + 0.25) * 35.0
			var p2 := to + Vector2.from_angle(ang - 0.1) * 52.0
			streak((p0 + p1) * 0.5, (p1 - p0).angle(), 24.0, 3.0, col(_c_main, 0.8 * ma))
			streak((p1 + p2) * 0.5, (p2 - p1).angle(), 20.0, 2.5, col(C_WARM, 0.75 * ma))
	draw_particles(_sparks, t)
	draw_particles(_smoke, t)
