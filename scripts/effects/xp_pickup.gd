extends BaseVfx
## 29 - XP pickup: golden motes burst from the enemy, then stream into the player (player -> enemy).
## `to` = enemy (source), `from` = player (collector).

var _c_main := Color(1.0, 0.82, 0.35)
var _c_soft := Color(1.0, 0.96, 0.74)
var _c_xp := Color(0.45, 0.95, 1.0)
var _motes: Array = []
var _collect_t := 0.22
var _arrive_t := 0.95
var _sparkles: Array = []

func _init_fx() -> void:
	dur = 1.55
	for i in range(14):
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(40.0, 92.0)
		var scatter := to + Vector2.from_angle(ang) * dist
		_motes.append({
			"scatter": scatter,
			"delay": rng.randf_range(0.0, 0.08),
			"gob": _collect_t + rng.randf_range(0.0, 0.2),
			"flight": rng.randf_range(0.5, 0.72),
			"size": rng.randf_range(3.0, 6.0),
			"gold": i % 3 != 0,
			"curve": Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-60.0, -15.0)),
			"spin": rng.randf_range(4.0, 9.0),
		})
	_sparkles = make_particles(18, from, Vector2.UP, -1.0, 50.0, 200.0, 0.35, 0.7, 2.5, 5.0, _c_main, _c_soft, {"drag": 3.0, "grav": Vector2(0, -30)})

func _orb_path(q: Dictionary, f: float) -> Vector2:
	var a: Vector2 = q.scatter
	var ctrl: Vector2 = (a + from) * 0.5 + (q.curve as Vector2)
	var inv := 1.0 - f
	return a * inv * inv + ctrl * 2.0 * inv * f + from * f * f

func paint(_p: float) -> void:
	# spawn flash on the enemy
	if t < 0.24:
		var k := t / 0.24
		var a := 1.0 - k
		soft(to, 54.0 * (1.0 - 0.4 * k), col(_c_main, 0.75 * a))
		soft(to, 18.0, col(C_WHITE, 0.85 * a))
		ring(to, 8.0 + 38.0 * _out_cubic(k), 3.5 * a + 0.6, col(_c_main, 0.85 * a))
		for i in range(8):
			var ang := float(i) * TAU / 8.0 + 0.2
			streak(to + Vector2.from_angle(ang) * (18.0 + 26.0 * _out_cubic(k)), ang, 32.0 * (1.0 - 0.4 * k), 5.0, col(_c_soft, 0.8 * a))
	# motes: scatter out, hang, then curve into the player
	var arrived := 0
	for q in _motes:
		var delay: float = q.delay
		var gob: float = q.gob
		var flight: float = q.flight
		var c: Color = _c_main if q.gold else _c_xp
		var c2: Color = _c_soft if q.gold else C_WHITE
		var sz: float = q.size
		var pos := to
		var alpha := 0.0
		if t < delay:
			continue
		elif t < gob:
			# scatter out and hover
			var k := clampf((t - delay) / 0.2, 0.0, 1.0)
			var hover := 0.5 + 0.5 * sin(t * 14.0 + float(q.spin))
			pos = to.lerp((q.scatter as Vector2) + (q.curve as Vector2) * 0.35, _out_cubic(k))
			pos += Vector2.from_angle(t * float(q.spin)) * 3.0 * hover
			alpha = clampf(k * 2.0, 0.0, 1.0)
		else:
			var f := clampf((t - gob) / flight, 0.0, 1.0)
			if f < 1.0:
				var fe := _in_quad(f) * 0.6 + f * 0.4
				pos = _orb_path(q, fe)
				alpha = 1.0
				# little tail
				for j in range(1, 5):
					var fj := clampf(fe - float(j) * 0.035, 0.0, 1.0)
					soft(_orb_path(q, fj), sz * (1.2 - 0.15 * float(j)), col(c, 0.42 * (1.0 - float(j) / 5.0)))
			else:
				arrived += 1
				continue
		# mote glow + diamond core
		soft(pos, sz * 3.2, col(c, 0.6 * alpha))
		soft(pos, sz * 1.5, col(c2, 0.9 * alpha))
		var tw := 0.6 + 0.4 * sin(t * 20.0 + float(q.spin))
		streak(pos, t * float(q.spin), sz * 4.2 * tw, sz * 1.1, col(c2, 0.8 * alpha))
		streak(pos, t * float(q.spin) + PI * 0.5, sz * 4.2 * tw, sz * 1.1, col(c2, 0.8 * alpha))
	# arrival flash on the player
	if arrived > 0 and t > _arrive_t - 0.05:
		var lt := t - (_arrive_t - 0.05)
		var k := clampf(lt / 0.35, 0.0, 1.0)
		var a := 1.0 - k
		if k < 1.0:
			var ratio := float(arrived) / float(_motes.size())
			soft(from, 64.0 * (1.0 - 0.35 * k) * (0.5 + 0.5 * ratio), col(_c_main, 0.75 * a))
			soft(from, 24.0, col(C_WHITE, 0.85 * a))
			ring(from, 14.0 + 56.0 * _out_cubic(k), 7.0 * a + 1.0, col(_c_main, 0.4 * a))
			ring(from, 14.0 + 56.0 * _out_cubic(k), 3.0 * a + 0.6, col(_c_main, 0.85 * a))
			ring(from, 8.0 + 32.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WHITE, 0.8 * a))
		draw_particles(_sparkles, lt)
