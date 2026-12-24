class_name DuelistActor
extends ArenaMarker
## Neon duelist rendered with Godot vector drawing on top of the vfx-2d marker.
## ArenaMarker from vfx-2d still supplies the actor state, hit flash, shield
## timing, facing and damage/heal API. The subclass adds illustrated silhouettes,
## idle breathing, attack lunges, persistent status auras and death fade.

var duelist_side := 0
var accent := Color("2ed8ff")
var secondary := Color("0c2a45")
var deep_fill := Color("071625")
var highlight := Color("c9f7ff")
var shield_points := 0
var statuses: Dictionary = {}

var _pose := ""
var _pose_t := 0.0
var _alpha := 1.0
var _anim_accum := 0.0

func setup_duelist(side_index: int) -> void:
	duelist_side = side_index
	if side_index == 1:
		accent = Color("ff4968")
		secondary = Color("351020")
		deep_fill = Color("190812")
		highlight = Color("ffe0e4")
	else:
		accent = Color("2ed8ff")
		secondary = Color("0d304e")
		deep_fill = Color("07182b")
		highlight = Color("d0f9ff")
	max_hp = 20.0
	hp = 20.0
	_hp_shown = 20.0
	alive = true
	shield_time = 0.0
	radius = 26.0
	z_index = 3
	queue_redraw()

func react_hit() -> void:
	_flash = 1.0
	queue_redraw()

func play_action(kind: String) -> void:
	_pose = kind
	_pose_t = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	# Inlined ArenaMarker state update: the complex vector duelist is redrawn
	# at 24 Hz while idling instead of forcing the whole scene to repaint at the
	# display refresh rate every frame. Combat feedback (hit, HP, shield, pose)
	# still redraws immediately.
	_time += delta
	var urgent := false
	if absf(_hp_shown - hp) > 0.05:
		_hp_shown = lerpf(_hp_shown, hp, 1.0 - exp(-10.0 * delta))
		if absf(_hp_shown - hp) < 0.08:
			_hp_shown = hp
		urgent = true
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
		urgent = true
	if shield_time > 0.0:
		shield_time = maxf(0.0, shield_time - delta)
		urgent = true
	if _pose != "":
		_pose_t += delta
		if _pose_t >= 0.48:
			_pose = ""
			_pose_t = 0.0
		urgent = true
	_anim_accum += delta
	var interval := 1.0 / 24.0 if alive else 1.0 / 12.0
	if urgent or _anim_accum >= interval:
		if _anim_accum >= interval:
			_anim_accum = fmod(_anim_accum, interval)
		queue_redraw()

func _a(color: Color, alpha_mul: float = 1.0) -> Color:
	return Color(color.r, color.g, color.b, color.a * _alpha * alpha_mul)

func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	if result.size() > 0:
		result.append(result[0])
	return result

func _fill(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)

func _outline(points: PackedVector2Array, color: Color, width: float = 2.0, glow: bool = true, closed: bool = true) -> void:
	var line := _closed(points) if closed else points
	if line.size() < 2:
		return
	if glow:
		draw_polyline(line, Color(color.r, color.g, color.b, color.a * 0.16), width + 8.0, true)
	draw_polyline(line, color, width, true)

func _limb(points: Array, width: float, fill_color: Color, outline_color: Color, glow: bool = true) -> void:
	var pts := PackedVector2Array(points)
	if glow:
		draw_polyline(pts, Color(outline_color.r, outline_color.g, outline_color.b, outline_color.a * 0.16), width + 12.0, true)
	draw_polyline(pts, outline_color, width + 3.5, true)
	draw_polyline(pts, fill_color, width, true)
	# Inner rim light on the forward-facing side.
	var rim := Color(highlight.r, highlight.g, highlight.b, 0.22 * _alpha)
	draw_polyline(pts, rim, maxf(1.0, width * 0.15), true)

func _line(points: Array, color: Color, width: float = 2.0) -> void:
	draw_polyline(PackedVector2Array(points), color, width, true)

func _draw() -> void:
	_alpha = 1.0 if alive else 0.26
	var tex := BaseVfx.soft_tex()
	var facing_dir := 1.0 if duelist_side == 0 else -1.0
	var dim := 1.0 if alive else 0.45
	var pulse := 0.82 + 0.18 * sin(_time * 2.2 + float(duelist_side) * 1.4)

	# Arena footprint: broad atmospheric glow, shadow and rotating energy ring.
	draw_texture_rect(tex, Rect2(-185, -220, 370, 420), false, Color(accent.r, accent.g, accent.b, 0.13 * dim * pulse))
	draw_texture_rect(tex, Rect2(-85, 72, 170, 78), false, Color(0, 0, 0, 0.62 * dim))
	draw_set_transform(Vector2(0, 108), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, 67.0, Color(0.02, 0.06, 0.11, 0.82 * dim))
	draw_arc(Vector2.ZERO, 68.0, 0.0, TAU, 72, Color(accent.r, accent.g, accent.b, 0.72 * dim), 5.0, true)
	draw_arc(Vector2.ZERO, 76.0, _time * 0.55, _time * 0.55 + 1.55, 28, Color(accent.r, accent.g, accent.b, 0.5 * dim), 4.0, true)
	draw_arc(Vector2.ZERO, 76.0, _time * 0.55 + PI, _time * 0.55 + PI + 1.55, 28, Color(accent.r, accent.g, accent.b, 0.5 * dim), 4.0, true)
	draw_arc(Vector2.ZERO, 55.0, 0.0, TAU, 64, Color(accent.r, accent.g, accent.b, 0.22 * dim), 1.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Body animation offsets.
	var lunge := 0.0
	var lean := 0.0
	if _pose == "attack":
		var k := clampf(_pose_t / 0.42, 0.0, 1.0)
		lunge = 24.0 * sin(k * PI)
		lean = -0.035 * sin(k * PI)
	elif _pose == "guard":
		lean = 0.03 * sin(clampf(_pose_t / 0.42, 0.0, 1.0) * PI)
	var bob := sin(_time * 2.1 + float(duelist_side) * 0.8) * 1.7 if alive else 0.0
	var root_offset := Vector2(lunge, bob + (0.0 if alive else 22.0))
	draw_set_transform(root_offset, lean, Vector2(facing_dir, 1.0))
	if duelist_side == 0:
		_draw_vanguard()
	else:
		_draw_wraith()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Hit flash overlay.
	if _flash > 0.001:
		draw_texture_rect(tex, Rect2(-112, -148, 224, 276), false, Color(1.0, 0.45, 0.42, _flash * 0.34))

	if alive:
		_draw_persistent_statuses(tex)

func _draw_vanguard() -> void:
	var edge := _a(accent)
	var glow_edge := _a(accent, 0.62)
	var dark := _a(deep_fill)
	var mid := _a(secondary)
	var hi := _a(highlight, 0.85)

	# Long coat tails streaming behind the gunman.
	var coat_tail := PackedVector2Array([
		Vector2(-18, -4), Vector2(26, -2), Vector2(44, 66), Vector2(22, 49),
		Vector2(10, 78), Vector2(-4, 45), Vector2(-25, 74), Vector2(-51, 57), Vector2(-30, 16),
	])
	_fill(coat_tail, dark)
	_outline(coat_tail, glow_edge, 1.8, true)
	_line([Vector2(-12, 4), Vector2(-30, 54), Vector2(-24, 44)], _a(accent, 0.42), 1.4)
	_line([Vector2(10, 18), Vector2(18, 56)], _a(accent, 0.35), 1.4)

	# Back arm hanging at the coat side.
	_limb([Vector2(-24, -47), Vector2(-42, -20), Vector2(-38, 14)], 14.0, dark, edge)
	draw_circle(Vector2(-38, 16), 7.0, dark)
	draw_arc(Vector2(-38, 16), 7.0, 0.0, TAU, 20, edge, 1.8, true)
	# Back leg and front leg.
	_limb([Vector2(-9, 8), Vector2(-18, 53), Vector2(-30, 98)], 18.0, dark, edge)
	_limb([Vector2(10, 8), Vector2(25, 51), Vector2(36, 98)], 19.0, dark, edge)
	_fill(PackedVector2Array([Vector2(-42, 99), Vector2(-24, 96), Vector2(-11, 103), Vector2(-13, 110), Vector2(-46, 110)]), dark)
	_outline(PackedVector2Array([Vector2(-42, 99), Vector2(-24, 96), Vector2(-11, 103), Vector2(-13, 110), Vector2(-46, 110)]), edge, 1.6)
	_fill(PackedVector2Array([Vector2(25, 97), Vector2(38, 94), Vector2(58, 102), Vector2(62, 109), Vector2(24, 110)]), dark)
	_outline(PackedVector2Array([Vector2(25, 97), Vector2(38, 94), Vector2(58, 102), Vector2(62, 109), Vector2(24, 110)]), edge, 1.6)
	# Knee armor glints.
	_line([Vector2(-24, 52), Vector2(-12, 48)], _a(accent, 0.7), 2.2)
	_line([Vector2(18, 50), Vector2(32, 50)], _a(accent, 0.7), 2.2)

	# Fitted tactical torso.
	var torso := PackedVector2Array([
		Vector2(-27, -55), Vector2(-10, -62), Vector2(24, -59), Vector2(37, -45),
		Vector2(28, -8), Vector2(25, 10), Vector2(-19, 12), Vector2(-24, -10),
	])
	_fill(torso, mid)
	_outline(torso, edge, 2.1)
	# Chest panel and diagonal bandolier.
	_fill(PackedVector2Array([Vector2(-8, -55), Vector2(21, -53), Vector2(18, -17), Vector2(4, -7), Vector2(-10, -20)]), _a(Color("0d4262")))
	_line([Vector2(-22, -47), Vector2(25, -15)], _a(accent, 0.55), 1.4)
	_line([Vector2(-20, -32), Vector2(27, 1)], _a(accent, 0.3), 1.1)
	# Glowing chest core.
	var core := PackedVector2Array([Vector2(8, -36), Vector2(14, -29), Vector2(8, -22), Vector2(2, -29)])
	draw_colored_polygon(core, hi)
	draw_polyline(_closed(core), _a(accent, 0.95), 1.4, true)
	# Belt and buckle.
	_line([Vector2(-20, 7), Vector2(26, 4)], _a(Color("d4b461"), 0.9), 4.0)
	draw_rect(Rect2(-2, 3, 10, 7), _a(Color("ffe6a0"), 0.9), true)

	# Neck.
	draw_rect(Rect2(-2, -66, 14, 13), _a(Color("1c4b62")), true)
	# Face and jaw.
	var face_c := Vector2(10, -83)
	draw_circle(face_c, 19.5, _a(Color("34718f")))
	draw_arc(face_c, 19.5, -1.2, 1.45, 24, _a(Color("72c5de"), 0.7), 1.3, true)
	# Swept dark hair with a cyan rim.
	var hair := PackedVector2Array([
		Vector2(-10, -88), Vector2(-14, -103), Vector2(0, -109), Vector2(18, -108),
		Vector2(32, -100), Vector2(34, -88), Vector2(25, -93), Vector2(15, -95),
		Vector2(8, -89), Vector2(0, -78), Vector2(-8, -76), Vector2(-14, -82),
	])
	_fill(hair, _a(Color("06111f")))
	_outline(hair, _a(accent, 0.68), 1.4)
	_line([Vector2(-7, -102), Vector2(16, -103), Vector2(29, -96)], _a(accent, 0.55), 1.8)
	# Brow, eye and jaw light.
	_line([Vector2(16, -88), Vector2(29, -85)], _a(Color("d9fbff"), 0.96), 2.0)
	_line([Vector2(20, -79), Vector2(26, -82)], _a(Color("0a1928"), 0.9), 1.2)
	_line([Vector2(5, -75), Vector2(14, -72), Vector2(23, -74)], _a(Color("80c5d8"), 0.45), 1.0)
	draw_circle(Vector2(2, -81), 3.3, _a(Color("24536c")))

	# Front arm raised, aimed pistol.
	_limb([Vector2(28, -47), Vector2(52, -35), Vector2(68, -26)], 15.0, mid, edge)
	draw_circle(Vector2(69, -25), 7.0, dark)
	draw_arc(Vector2(69, -25), 7.0, 0.0, TAU, 22, edge, 1.8, true)
	# Gun body and grip.
	var gun := PackedVector2Array([Vector2(61, -32), Vector2(99, -31), Vector2(103, -26), Vector2(101, -22), Vector2(62, -22)])
	_fill(gun, _a(Color("0a1a2b")))
	_outline(gun, _a(highlight, 0.93), 1.5, false)
	var grip := PackedVector2Array([Vector2(65, -23), Vector2(73, -23), Vector2(68, -4), Vector2(59, -5)])
	_fill(grip, _a(Color("0c1521")))
	_outline(grip, _a(accent, 0.74), 1.3)
	_line([Vector2(76, -28), Vector2(96, -28)], _a(Color("37bde7"), 0.9), 1.7)
	_line([Vector2(100, -27), Vector2(108, -27)], _a(highlight, 0.85), 1.6)
	# Shoulder armor fin.
	_fill(PackedVector2Array([Vector2(15, -60), Vector2(36, -53), Vector2(31, -38), Vector2(14, -46)]), dark)
	_outline(PackedVector2Array([Vector2(15, -60), Vector2(36, -53), Vector2(31, -38), Vector2(14, -46)]), glow_edge, 1.4)

func _draw_wraith() -> void:
	var edge := _a(accent)
	var glow_edge := _a(accent, 0.62)
	var dark := _a(deep_fill)
	var mid := _a(secondary)
	var hi := _a(highlight, 0.92)

	# Short tattered cloak behind the assassin.
	var cloak := PackedVector2Array([
		Vector2(-25, -46), Vector2(24, -52), Vector2(42, 32), Vector2(26, 20),
		Vector2(16, 60), Vector2(-10, 38), Vector2(-40, 66), Vector2(-46, 30), Vector2(-32, 2),
	])
	_fill(cloak, _a(Color("160712")))
	_outline(cloak, _a(accent, 0.42), 1.6)
	_line([Vector2(-24, -33), Vector2(-37, 34)], _a(accent, 0.26), 1.2)

	# Rear arm guarding the rifle grip.
	_limb([Vector2(-27, -45), Vector2(-13, -15), Vector2(2, 4)], 15.0, dark, edge)
	# Armored legs, spread in a ready stance.
	_limb([Vector2(-10, 8), Vector2(-27, 51), Vector2(-35, 98)], 20.0, dark, edge)
	_limb([Vector2(12, 8), Vector2(31, 49), Vector2(43, 97)], 21.0, dark, edge)
	_fill(PackedVector2Array([Vector2(-47, 99), Vector2(-29, 95), Vector2(-15, 103), Vector2(-16, 110), Vector2(-52, 110)]), dark)
	_outline(PackedVector2Array([Vector2(-47, 99), Vector2(-29, 95), Vector2(-15, 103), Vector2(-16, 110), Vector2(-52, 110)]), edge, 1.6)
	_fill(PackedVector2Array([Vector2(31, 96), Vector2(46, 93), Vector2(66, 102), Vector2(68, 109), Vector2(29, 110)]), dark)
	_outline(PackedVector2Array([Vector2(31, 96), Vector2(46, 93), Vector2(66, 102), Vector2(68, 109), Vector2(29, 110)]), edge, 1.6)
	# Knee and shin plates.
	_fill(PackedVector2Array([Vector2(-33, 47), Vector2(-17, 47), Vector2(-14, 60), Vector2(-28, 62)]), mid)
	_outline(PackedVector2Array([Vector2(-33, 47), Vector2(-17, 47), Vector2(-14, 60), Vector2(-28, 62)]), edge, 1.4)
	_fill(PackedVector2Array([Vector2(24, 45), Vector2(42, 44), Vector2(46, 58), Vector2(30, 61)]), mid)
	_outline(PackedVector2Array([Vector2(24, 45), Vector2(42, 44), Vector2(46, 58), Vector2(30, 61)]), edge, 1.4)
	_line([Vector2(37, 70), Vector2(42, 95)], _a(accent, 0.6), 1.6)
	_line([Vector2(-26, 68), Vector2(-32, 95)], _a(accent, 0.6), 1.6)

	# Armored torso.
	var torso := PackedVector2Array([
		Vector2(-34, -54), Vector2(-11, -63), Vector2(28, -60), Vector2(39, -42),
		Vector2(28, -18), Vector2(27, 14), Vector2(0, 23), Vector2(-25, 13), Vector2(-32, -14),
	])
	_fill(torso, mid)
	_outline(torso, edge, 2.2)
	_fill(PackedVector2Array([Vector2(-17, -52), Vector2(24, -53), Vector2(29, -25), Vector2(5, -4), Vector2(-24, -19)]), _a(Color("4a1328")))
	_line([Vector2(-15, -45), Vector2(18, -18)], _a(accent, 0.55), 1.5)
	_line([Vector2(28, -44), Vector2(21, 0)], _a(accent, 0.42), 1.3)
	# Spine status light.
	draw_circle(Vector2(4, -27), 4.0, hi)
	draw_circle(Vector2(4, -27), 8.0, _a(accent, 0.25))
	# Angular shoulder plates.
	_fill(PackedVector2Array([Vector2(-40, -46), Vector2(-29, -61), Vector2(-9, -58), Vector2(-21, -36)]), dark)
	_outline(PackedVector2Array([Vector2(-40, -46), Vector2(-29, -61), Vector2(-9, -58), Vector2(-21, -36)]), edge, 1.6)
	_fill(PackedVector2Array([Vector2(19, -58), Vector2(39, -49), Vector2(38, -30), Vector2(20, -39)]), dark)
	_outline(PackedVector2Array([Vector2(19, -58), Vector2(39, -49), Vector2(38, -30), Vector2(20, -39)]), edge, 1.6)

	# Hood silhouette around the masked head.
	var hood := PackedVector2Array([
		Vector2(-21, -58), Vector2(-24, -85), Vector2(-15, -105), Vector2(2, -114),
		Vector2(24, -110), Vector2(38, -95), Vector2(39, -76), Vector2(28, -58), Vector2(9, -53), Vector2(-7, -58),
	])
	_fill(hood, dark)
	_outline(hood, edge, 2.1)
	_line([Vector2(-10, -102), Vector2(3, -109), Vector2(20, -106)], _a(accent, 0.55), 1.6)
	# Dark face mask opening.
	var mask := PackedVector2Array([
		Vector2(-5, -95), Vector2(13, -99), Vector2(30, -91), Vector2(31, -76),
		Vector2(21, -63), Vector2(4, -62), Vector2(-8, -74),
	])
	_fill(mask, _a(Color("0b0710")))
	_outline(mask, _a(accent, 0.8), 1.4)
	# Slanted glowing eyes.
	_line([Vector2(2, -84), Vector2(13, -81)], _a(Color("ff6d80"), 0.98), 3.1)
	_line([Vector2(18, -81), Vector2(29, -87)], _a(Color("ff6d80"), 0.98), 3.1)
	draw_circle(Vector2(8, -81), 1.7, _a(Color("fff1f1"), 0.98))
	draw_circle(Vector2(24, -84), 1.7, _a(Color("fff1f1"), 0.98))
	_line([Vector2(6, -72), Vector2(19, -69), Vector2(27, -74)], _a(accent, 0.42), 1.1)

	# Front arm gripping the rifle.
	_limb([Vector2(31, -46), Vector2(53, -28), Vector2(66, -12)], 15.0, mid, edge)
	draw_circle(Vector2(68, -10), 7.0, dark)
	draw_arc(Vector2(68, -10), 7.0, 0.0, TAU, 22, edge, 1.8, true)

	# Long suppressed rifle held diagonally across the body.
	_fill(PackedVector2Array([Vector2(-30, 3), Vector2(-2, -2), Vector2(10, 14), Vector2(-12, 24)]), dark)
	_outline(PackedVector2Array([Vector2(-30, 3), Vector2(-2, -2), Vector2(10, 14), Vector2(-12, 24)]), edge, 1.5)
	_line([Vector2(-3, 9), Vector2(87, -29)], _a(accent, 0.95), 10.0)
	_line([Vector2(-3, 9), Vector2(87, -29)], dark, 6.4)
	_line([Vector2(2, 5), Vector2(83, -30)], _a(highlight, 0.35), 1.5)
	# Barrel, magazine, foregrip and muzzle brake.
	_line([Vector2(82, -29), Vector2(112, -42)], _a(accent, 0.92), 5.0)
	_line([Vector2(85, -31), Vector2(110, -42)], dark, 2.6)
	_fill(PackedVector2Array([Vector2(27, 0), Vector2(42, -7), Vector2(47, 15), Vector2(36, 21)]), _a(Color("110a14")))
	_outline(PackedVector2Array([Vector2(27, 0), Vector2(42, -7), Vector2(47, 15), Vector2(36, 21)]), edge, 1.4)
	_fill(PackedVector2Array([Vector2(56, -19), Vector2(68, -25), Vector2(71, -13), Vector2(60, -8)]), dark)
	_outline(PackedVector2Array([Vector2(56, -19), Vector2(68, -25), Vector2(71, -13), Vector2(60, -8)]), edge, 1.2)
	# Cyan/red optic on top of the receiver.
	_line([Vector2(8, -15), Vector2(27, -23)], _a(accent, 0.9), 3.2)
	draw_circle(Vector2(30, -24), 2.4, hi)

func _draw_persistent_statuses(tex: Texture2D) -> void:
	# Status colours echo the HUD pills so they are readable at a glance.
	if statuses.has("marked") or statuses.has("exposed"):
		var ring_color := Color("ff8c52") if statuses.has("exposed") else Color("ffc04d")
		var pulse := 0.6 + 0.4 * sin(_time * 3.1)
		draw_arc(Vector2(0, -5), 86.0, 0.0, TAU, 72, Color(ring_color.r, ring_color.g, ring_color.b, 0.25 * pulse), 1.5, true)
		for i in 4:
			var angle := float(i) * PI * 0.5 + _time * 0.25
			var dir := Vector2.from_angle(angle)
			draw_line(dir * 77.0, dir * 94.0, Color(ring_color.r, ring_color.g, ring_color.b, 0.7), 2.0, true)
	if statuses.has("covered"):
		var a := 0.26 + 0.08 * sin(_time * 2.8)
		draw_arc(Vector2(0, 4), 83.0, PI * 0.92, PI * 2.08, 44, Color(0.34, 0.8, 1.0, a), 3.0, true)
		draw_arc(Vector2(0, 4), 90.0, PI * 1.08, PI * 1.92, 36, Color(0.75, 0.95, 1.0, a * 0.7), 1.3, true)
	if statuses.has("poisoned"):
		var a2 := 0.16 + 0.06 * sin(_time * 4.0)
		draw_texture_rect(tex, Rect2(-112, -108, 224, 230), false, Color(0.35, 1.0, 0.46, a2))
		for i in 5:
			var phase := fposmod(_time * 0.45 + float(i) * 0.19, 1.0)
			var px := sin(float(i) * 2.3 + _time) * 38.0 - 20.0 + float(i) * 11.0
			var py := 42.0 - phase * 118.0
			draw_circle(Vector2(px, py), 2.5 + 2.0 * (1.0 - phase), Color(0.45, 1.0, 0.5, (1.0 - phase) * 0.62))
	if statuses.has("wounded"):
		var a3 := 0.32 + 0.12 * sin(_time * 4.5)
		draw_arc(Vector2(0, -10), 73.0, 0.45, 1.4, 20, Color(1.0, 0.36, 0.42, a3), 2.1, true)
		draw_arc(Vector2(0, -10), 74.0, 3.6, 4.45, 20, Color(1.0, 0.36, 0.42, a3 * 0.7), 1.5, true)
	if statuses.has("stunned"):
		for i in 4:
			var ang := _time * 2.7 + float(i) * TAU / 4.0
			var p := Vector2(cos(ang) * 40.0, -113.0 + sin(ang) * 10.0)
			draw_circle(p, 4.2, Color(1.0, 0.86, 0.45, 0.88))
			draw_circle(p + Vector2(0, -1), 1.6, Color(1, 1, 1, 0.9))
	if shield_points > 0:
		var sa := 0.42 + 0.12 * sin(_time * 4.0)
		draw_arc(Vector2(0, -5), 96.0, 0.0, TAU, 64, Color(0.32, 0.8, 1.0, sa * 0.45), 4.5, true)
		draw_arc(Vector2(0, -5), 96.0, _time * 0.7, _time * 0.7 + 1.4, 18, Color(0.8, 0.97, 1.0, sa * 1.4), 2.0, true)
		draw_arc(Vector2(0, -5), 96.0, _time * 0.7 + PI, _time * 0.7 + PI + 1.4, 18, Color(0.8, 0.97, 1.0, sa * 1.4), 2.0, true)
	if shield_points > 0:
		# Shield point pips around the silhouette bottom.
		for i in shield_points:
			draw_rect(Rect2(-26.0 + float(i) * 18.0, 126.0, 13.0, 4.0), Color(0.42, 0.83, 1.0, 0.9), true)
