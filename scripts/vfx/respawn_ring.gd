extends BaseVfx
## Small helper effect: a marker reappears with a soft ring in its team color.

var _color := Color(0.4, 0.9, 1.0)

func _init_fx() -> void:
	dur = 0.6
	var m := get_parent()
	if m != null and "team_color" in m:
		_color = m.team_color

func paint(_p: float) -> void:
	var f := clampf(t / 0.55, 0.0, 1.0)
	var a := 1.0 - _smooth(f)
	var r := 10.0 + 56.0 * _out_cubic(f)
	soft(to, 40.0, col(_color, 0.4 * a))
	ring(to, r, 5.0 * a + 1.0, col(_color, 0.9 * a))
	ring(to, r * 0.6, 2.0 * a + 0.5, col(C_WHITE, 0.8 * a))
	if t < 0.3:
		var k := t / 0.3
		var aa := 1.0 - k
		soft(to, 34.0 * (1.0 - 0.4 * k), col(C_WHITE, 0.8 * aa))
		for i in range(6):
			var ang := float(i) * TAU / 6.0 + t * 2.0
			streak(to + Vector2.from_angle(ang) * (20.0 + 24.0 * _out_cubic(k)), ang, 34.0, 4.0, col(_color, 0.8 * aa))
