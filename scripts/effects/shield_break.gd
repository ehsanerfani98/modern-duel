extends BaseVfx
## 25 - Shield break: an enemy bolt cracks the player's shield and the shards fly off (enemy -> player).

var _dir := Vector2.RIGHT
var _start := Vector2.ZERO
var _hit := Vector2.ZERO
var _hit_t := 0.2
var _c_shield := Color(0.45, 0.9, 1.0)
var _c_enemy := Color(1.0, 0.42, 0.3)
var _shards: Array = []
var _sparks: Array = []
var _flash: Array = []

func _init_fx() -> void:
	dur = 1.25
	_dir = aim_dir()
	_start = from + _dir * 26.0
	_hit = to - _dir * 48.0
	_sparks = make_particles(20, _hit, _dir.rotated(PI), 1.3, 140.0, 480.0, 0.2, 0.5, 2.5, 5.0, _c_shield, C_WHITE, {"drag": 4.0})
	_flash = make_particles(12, _hit, Vector2.RIGHT, -1.0, 120.0, 420.0, 0.18, 0.4, 2.5, 5.0, C_WARM, C_WHITE, {"drag": 4.2})
	for i in range(16):
		var ang := rng.randf() * TAU
		_shards.append({
			"v": Vector2.from_angle(ang) * rng.randf_range(140.0, 420.0),
			"rot": rng.randf() * TAU,
			"spin": rng.randf_range(-12.0, 12.0),
			"size": rng.randf_range(5.0, 10.5),
			"life": rng.randf_range(0.5, 0.9),
			"delay": rng.randf_range(0.0, 0.05),
		})

func paint(_p: float) -> void:
	# incoming bolt
	if t < _hit_t:
		var head := _start.lerp(_hit, t / _hit_t)
		streak(head - _dir * 26.0, _dir.angle(), 58.0, 7.5, col(_c_enemy, 0.95))
		streak(head - _dir * 18.0, _dir.angle(), 34.0, 3.0, col(C_WHITE, 1.0))
		soft(head, 11.0, col(_c_enemy, 0.9))
		# shield shimmer just before the hit
		if t > _hit_t - 0.08:
			ring(to, 48.0, 2.0, col(_c_shield, 0.5), _dir.angle() - 0.9, _dir.angle() + 0.9)
		return
	var lt := t - _hit_t
	# 1) brief strained shield bubble with cracks
	if lt < 0.2:
		var k := clampf(lt / 0.2, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 78.0, col(_c_shield, 0.3 * a))
		draw_circle(to, 48.0, Color(_c_shield.r * 0.4, _c_shield.g * 0.6, _c_shield.b * 0.8, 0.2 * a))
		ring(to, 48.0 + 4.0 * k, 7.0 * a + 1.0, col(_c_shield, 0.5 * a))
		ring(to, 48.0 + 4.0 * k, 2.4 * a + 0.4, col(C_WHITE, 0.95 * a))
		# crack lines spread from the hit point
		for i in range(7):
			var ang := _dir.angle() + PI + (float(i) - 3.0) * 0.34
			var p0 := _hit
			var p1 := _hit + Vector2.from_angle(ang + 0.18) * 26.0
			var p2 := _hit + Vector2.from_angle(ang - 0.1) * 46.0
			streak((p0 + p1) * 0.5, (p1 - p0).angle(), 28.0, 3.2, col(C_WHITE, 0.95 * a))
			streak((p1 + p2) * 0.5, (p2 - p1).angle(), 24.0, 2.4, col(_c_shield, 0.85 * a))
	# 2) release flash + ring
	if lt < 0.34:
		var k := clampf(lt / 0.34, 0.0, 1.0)
		var a := 1.0 - k
		soft(to, 96.0 * (1.0 - 0.35 * k), col(_c_shield, 0.8 * a))
		soft(to, 34.0, col(C_WHITE, 0.95 * a))
		ring(to, 24.0 + 92.0 * _out_cubic(k), 10.0 * a + 1.5, col(_c_shield, 0.4 * a))
		ring(to, 24.0 + 92.0 * _out_cubic(k), 4.0 * a + 0.8, col(_c_shield, 0.85 * a))
		ring(to, 18.0 + 56.0 * _out_cubic(k), 2.0 * a + 0.4, col(C_WHITE, 0.9 * a))
		for i in range(8):
			var ang := float(i) * TAU / 8.0 + 0.25
			streak(to + Vector2.from_angle(ang) * (40.0 + 44.0 * _out_cubic(k)), ang, 46.0 * (1.0 - 0.4 * k), 6.5, col(_c_shield, 0.8 * a))
	draw_particles(_flash, lt)
	draw_particles(_sparks, lt)
	# 3) glass shards
	for s in _shards:
		var age: float = lt - float(s.delay)
		var life: float = s.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var pos: Vector2 = to + (s.v as Vector2) * ((1.0 - exp(-2.6 * age)) / 2.6) + Vector2(0, 46.0 * age * age)
		var ang: float = float(s.rot) + float(s.spin) * age
		var sz: float = float(s.size) * (1.0 - 0.4 * k)
		var aa := 1.0 - k
		var tri := PackedVector2Array([Vector2(-1.0, 0.7), Vector2(1.0, 0.5), Vector2(0.1, -0.85)])
		poly(place(pos, tri, ang, sz), Color(_c_shield.r * 0.5, _c_shield.g * 0.75, _c_shield.b * 0.9, 0.85 * aa))
		poly(place(pos, tri, ang, sz * 0.62), Color(0.9, 0.98, 1.0, 0.9 * aa))
		soft(pos, sz * 1.5, col(_c_shield, 0.4 * aa))
		# thin glint line along the longest edge
		streak(pos, ang + 0.4, sz * 2.4, 2.0, col(C_WHITE, 0.7 * aa))
