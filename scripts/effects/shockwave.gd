extends BaseVfx
## 10 - Shockwave: expanding force rings travel from the player to the enemy (player -> enemy).

var _dir := Vector2.RIGHT
var _base := 0.0
var _reach := 0.0
var _hit_t := 0.44
var _dust: Array = []
var _hit_sparks: Array = []
var _c_main := Color(0.55, 0.85, 1.0)

func _init_fx() -> void:
	dur = 1.0
	_dir = aim_dir()
	_base = _dir.angle()
	_reach = from.distance_to(to)
	for i in range(26):
		_dust.append({"ang": rng.randf() * TAU, "spd": rng.randf_range(0.5, 1.0), "size": rng.randf_range(4.0, 9.0), "life": rng.randf_range(0.3, 0.55)})
	_hit_sparks = make_particles(16, to, _dir, 1.2, 100.0, 420.0, 0.2, 0.45, 2.5, 5.0, _c_main, C_WHITE, {"drag": 3.5})

func _ring_at(center: Vector2, f: float, strength: float) -> void:
	if f <= 0.0 or f >= 1.0 or strength <= 0.0:
		return
	var r := 12.0 + f * _reach * 1.05
	var a := (1.0 - f) * strength
	ring(center, r, 14.0 * a + 2.0, col(_c_main, 0.3 * a))
	ring(center, r, 6.0 * a + 1.0, col(_c_main, 0.7 * a))
	ring(center, r, 2.0 * a + 0.5, col(C_WHITE, 0.9 * a))
	ring(center, r * 0.84, 3.0 * a, col(_c_main, 0.35 * a))

func paint(_p: float) -> void:
	var f := clampf(t / 0.5, 0.0, 1.0)
	_ring_at(from, f, 1.0)
	_ring_at(from, clampf((t - 0.1) / 0.55, 0.0, 1.0), 0.6)
	_ring_at(from, clampf((t - 0.2) / 0.6, 0.0, 1.0), 0.4)
	if t < 0.3:
		var k := t / 0.3
		var a := 1.0 - k
		soft(from, 50.0 * (1.0 - 0.3 * k), col(_c_main, 0.8 * a))
		soft(from, 22.0, col(C_WHITE, a))
		ring(from, 30.0 + 26.0 * _out_cubic(k), 5.0 * (1.0 - k) + 1.0, col(C_WHITE, 0.8 * a))
		for i in range(8):
			var ang := _base + (float(i) - 3.5) * 0.42
			streak(from + Vector2.from_angle(ang) * 34.0, ang, 52.0 * (1.0 - 0.4 * k), 7.0, col(_c_main, 0.85 * a))
	var rf := 12.0 + f * _reach * 1.05
	for d in _dust:
		var life: float = d.life
		if t >= life:
			continue
		var kk: float = t / life
		var r: float = rf * (0.35 + 0.65 * float(d.spd)) + 6.0
		var pos := from + Vector2.from_angle(float(d.ang)) * r
		soft(pos, float(d.size) * (1.0 + 1.2 * kk), Color(0.65, 0.75, 0.9, 0.3 * (1.0 - kk)))
	if t >= _hit_t:
		var lt := t - _hit_t
		var k := clampf(lt / 0.28, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 44.0 * (1.0 - 0.4 * k), col(_c_main, 0.8 * a))
		soft(to, 16.0, col(C_WHITE, a))
		ring(to, 20.0 + 44.0 * _out_cubic(k), 4.0 * a + 0.6, col(_c_main, 0.85 * a), _dir.angle() - 1.1, _dir.angle() + 1.1)
		streak(to + _dir * 12.0, _base, 60.0 * (1.0 - 0.4 * k), 16.0 * a + 3.0, col(_c_main, 0.75 * a))
		draw_particles(_hit_sparks, lt)
