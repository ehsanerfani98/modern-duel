extends BaseVfx
## 12 - Sword slash: silver arc in front of the player, then a crescent blade wave to the enemy.

var _dir := Vector2.RIGHT
var _base := 0.0
var _sparks: Array = []
var _hit_sparks: Array = []
var _c_main := Color(0.75, 0.95, 1.0)
var _wave_t := 0.12
var _hit_t := 0.34

func _init_fx() -> void:
	dur = 0.85
	_dir = aim_dir()
	_base = _dir.angle()
	_sparks = make_particles(14, to, _dir, 1.25, 140.0, 480.0, 0.2, 0.45, 2.5, 5.0, _c_main, C_WHITE, {"drag": 4.0})
	_hit_sparks = make_particles(8, to, _dir.rotated(PI), 1.4, 80.0, 300.0, 0.2, 0.4, 2.0, 4.0, C_WARM, C_WHITE, {"drag": 4.0})

func _crescent(center: Vector2, mid_angle: float, half: float, radius: float, alpha: float) -> void:
	var widths := [13.0, 6.5, 2.6]
	var cols := [col(_c_main, 0.3 * alpha), col(_c_main, 0.78 * alpha), col(C_WHITE, 0.95 * alpha)]
	for i in range(3):
		var h: float = half * (1.0 - 0.22 * float(i))
		var w: float = float(widths[i]) * alpha + 0.5
		ring(center, radius - float(i) * 3.0, w, cols[i], mid_angle - h, mid_angle + h)

func paint(_p: float) -> void:
	# 1) close-range slash sweep
	if t < 0.3:
		var k := clampf(t / 0.2, 0.0, 1.0)
		var fade := 1.0 - _smooth(clampf((t - 0.14) / 0.16, 0.0, 1.0))
		var sweep := lerpf(-1.15, 1.15, _out_cubic(k))
		var r := 64.0
		ring(from, r, 16.0 * fade + 1.0, col(_c_main, 0.28 * fade), _base - 1.15, _base + sweep)
		ring(from, r, 7.0 * fade + 0.8, col(_c_main, 0.8 * fade), _base - 1.15, _base + sweep)
		ring(from, r, 2.6 * fade + 0.4, col(C_WHITE, 0.95 * fade), _base - 1.15, _base + sweep)
		ring(from, r - 12.0, 4.0 * fade, col(_c_main, 0.4 * fade), _base - 1.15, _base + sweep)
		var tip := from + Vector2.from_angle(_base + sweep) * r
		glow(tip, 20.0 * fade + 4.0, col(_c_main, 0.9 * fade), 0.5, C_WHITE)
		streak(tip, _base + sweep, 46.0 * fade + 6.0, 7.0, col(C_WHITE, 0.85 * fade))
		for i in range(3):
			var la := _base + sweep - 0.35 - float(i) * 0.22
			streak(from + Vector2.from_angle(la) * (r - 6.0), la + PI * 0.5, 26.0, 4.0, col(_c_main, 0.5 * fade))
	# 2) crescent blade wave flying to the target
	if t >= _wave_t and t < _hit_t + 0.06:
		var wf := clampf((t - _wave_t) / (_hit_t - _wave_t), 0.0, 1.0)
		var pos := (from + _dir * 62.0).lerp(to, wf)
		var wa := 1.0 - 0.35 * wf
		streak(pos + _dir * 20.0, _base, 90.0, 24.0, col(_c_main, 0.2 * wa))
		_crescent(pos, _base, 0.95, 52.0 - 8.0 * wf, wa)
		soft(pos + _dir * 30.0, 26.0, col(_c_main, 0.45 * wa))
	# 3) impact
	if t >= _hit_t:
		var lt := t - _hit_t
		var k := clampf(lt / 0.26, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 50.0 * (1.0 - 0.4 * k), col(_c_main, 0.8 * a))
		soft(to, 18.0, col(C_WHITE, a))
		streak(to, _base + 0.75, 96.0 * (1.0 - 0.35 * k), 9.0 * a + 1.5, col(C_WHITE, 0.9 * a))
		streak(to, _base - 0.75, 96.0 * (1.0 - 0.35 * k), 9.0 * a + 1.5, col(_c_main, 0.85 * a))
		ring(to, 10.0 + 46.0 * _out_cubic(k), 3.5 * a + 0.6, col(_c_main, 0.8 * a), _base - 1.2, _base + 1.2)
		draw_particles(_sparks, lt)
		draw_particles(_hit_sparks, lt)
