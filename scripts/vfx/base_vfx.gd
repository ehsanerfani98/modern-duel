class_name BaseVfx
extends Node2D
## Base class for the one-shot 2D VFX in this library.
## An effect draws itself every frame, then frees itself.
## Set `from` and `to` (in the parent's local space) before add_child().

const C_WHITE := Color(1.0, 1.0, 1.0)
const C_WARM := Color(1.0, 0.82, 0.38)
const C_ORANGE := Color(1.0, 0.52, 0.16)
const C_RED := Color(1.0, 0.28, 0.22)
const C_GREEN := Color(0.35, 1.0, 0.52)
const C_CYAN := Color(0.32, 0.9, 1.0)
const C_VIOLET := Color(0.72, 0.48, 1.0)
const C_GOLD := Color(1.0, 0.82, 0.35)
const C_ICE := Color(0.62, 0.9, 1.0)

static var _soft_tex: Texture2D
static var _additive_mat: CanvasItemMaterial

## Procedural effects redraw at 30 Hz instead of the display refresh rate.
## Their analytic timelines still advance every frame, so timing stays exact.
const REDRAW_INTERVAL := 1.0 / 30.0
## Desktop uses 80% of the original particle count; mobile uses a lighter 62%.
## Keep the signature/feel of each effect while removing redundant tiny motes.
const PARTICLE_SCALE_DESKTOP := 0.80
const PARTICLE_SCALE_MOBILE := 0.62

var from := Vector2.ZERO
var to := Vector2.ZERO
var dur := 1.0
var t := 0.0
var additive := true
var rng := RandomNumberGenerator.new()
var _redraw_accum := 0.0

func _ready() -> void:
	rng.randomize()
	_init_fx()
	if additive:
		if _additive_mat == null:
			_additive_mat = CanvasItemMaterial.new()
			_additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = _additive_mat
	z_index = 10

func _process(delta: float) -> void:
	t += delta
	if t >= dur:
		queue_free()
		return
	tick(delta)
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = fmod(_redraw_accum, REDRAW_INTERVAL)
		queue_redraw()

func _init_fx() -> void:
	pass

func tick(_delta: float) -> void:
	pass

func _draw() -> void:
	paint(clampf(t / maxf(dur, 0.0001), 0.0, 1.0))

func paint(_p: float) -> void:
	pass

# ---------------------------------------------------------------- textures

static func soft_tex() -> Texture2D:
	if _soft_tex == null:
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var half := size * 0.5
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
				var a := clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

# ---------------------------------------------------------------- helpers

func aim_dir() -> Vector2:
	var d := to - from
	return d.normalized() if d.length_squared() > 0.01 else Vector2.RIGHT

func col(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(c.a * a, 0.0, 1.0))

func _out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

func _out_quad(x: float) -> float:
	return 1.0 - (1.0 - clampf(x, 0.0, 1.0)) * (1.0 - clampf(x, 0.0, 1.0))

func _in_quad(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x

func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func _out_back(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

func seg(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)

## Fade in quickly, then fade out.
func pulse(x: float, in_len: float = 0.15) -> float:
	if x <= 0.0 or x >= 1.0:
		return 0.0
	if x < in_len:
		return x / in_len
	return 1.0 - _smooth((x - in_len) / (1.0 - in_len))

# ---------------------------------------------------------------- drawing

func soft(pos: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.0 or color.a <= 0.002:
		return
	draw_texture_rect(soft_tex(), Rect2(pos.x - radius, pos.y - radius, radius * 2.0, radius * 2.0), false, color)

func glow(pos: Vector2, radius: float, color: Color, core: float = 0.5, core_color: Color = Color(1, 1, 1)) -> void:
	soft(pos, radius, color)
	soft(pos, radius * core, Color(core_color.r, core_color.g, core_color.b, color.a))

func streak(pos: Vector2, angle: float, length: float, width: float, color: Color) -> void:
	if length <= 0.1 or width <= 0.1 or color.a <= 0.002:
		return
	draw_set_transform(pos, angle, Vector2.ONE)
	draw_texture_rect(soft_tex(), Rect2(-length * 0.5, -width * 0.5, length, width), false, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func ring(pos: Vector2, radius: float, width: float, color: Color, a0: float = 0.0, a1: float = TAU) -> void:
	if radius <= 0.2 or color.a <= 0.002 or width <= 0.05:
		return
	if a1 - a0 > TAU:
		a1 = a0 + TAU
	var pts := clampi(int(absf(a1 - a0) * radius / 5.0), 6, 180)
	draw_arc(pos, radius, a0, a1, pts, color, width, true)

func poly(points: PackedVector2Array, color: Color) -> void:
	if points.size() >= 3 and color.a > 0.002:
		draw_colored_polygon(points, color)

func polyline(points: PackedVector2Array, color: Color, width: float = 2.0) -> void:
	if points.size() >= 2 and color.a > 0.002:
		draw_polyline(points, color, width, true)

## Unit-space points -> placed, rotated and scaled points.
func place(center: Vector2, pts: Array, ang: float = 0.0, sc: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cs := cos(ang) * sc
	var sn := sin(ang) * sc
	for pt in pts:
		var v: Vector2 = pt
		out.append(Vector2(center.x + v.x * cs - v.y * sn, center.y + v.x * sn + v.y * cs))
	return out

static func shape_ngon(n: int, rot: float = 0.0) -> Array:
	var pts: Array = []
	for i in range(n):
		pts.append(Vector2.from_angle(rot + float(i) * TAU / float(n)))
	return pts

# ---------------------------------------------------------------- particles
# A particle is a dictionary: pos0, vel, life, delay, size, grow, drag, grav, col, col_b.
# Motion is analytic, so every frame is a pure function of time.

func make_particles(count: int, origin: Vector2, dir: Vector2, spread: float, spd_min: float, spd_max: float, life_min: float, life_max: float, size_min: float, size_max: float, col_a: Color, col_b: Color, opts: Dictionary = {}) -> Array:
	var parts: Array = []
	var quality := PARTICLE_SCALE_MOBILE if OS.has_feature("mobile") else PARTICLE_SCALE_DESKTOP
	var scaled_count := maxi(2, int(round(float(count) * quality)))
	var full_circle: bool = opts.get("full", spread < 0.0)
	var base_ang := dir.angle() if not full_circle else 0.0
	var delay_max: float = opts.get("delay_max", 0.0)
	var drag: float = opts.get("drag", 2.0)
	var grav: Vector2 = opts.get("grav", Vector2.ZERO)
	var grow: float = opts.get("grow", -0.6)
	var jitter: float = opts.get("jitter", 0.0)
	for i in range(scaled_count):
		var ang := base_ang + (rng.randf() * TAU if full_circle else rng.randf_range(-spread, spread))
		var spd := rng.randf_range(spd_min, spd_max)
		var p0 := origin
		if jitter > 0.0:
			p0 += Vector2.from_angle(rng.randf() * TAU) * rng.randf() * jitter
		parts.append({
			"pos0": p0,
			"vel": Vector2.from_angle(ang) * spd,
			"life": rng.randf_range(life_min, life_max),
			"delay": rng.randf_range(0.0, delay_max),
			"size": rng.randf_range(size_min, size_max),
			"grow": grow,
			"drag": drag,
			"grav": grav,
			"col": col_a.lerp(col_b, rng.randf() * 0.35),
			"col_b": col_b,
		})
	return parts

func draw_particles(parts: Array, now: float, alpha_mul: float = 1.0) -> void:
	for q in parts:
		var age: float = now - float(q.delay)
		var life: float = q.life
		if age <= 0.0 or age >= life:
			continue
		var k: float = age / life
		var d: float = q.drag
		var travel: Vector2 = (q.vel as Vector2) * age
		if d > 0.001:
			travel = (q.vel as Vector2) * ((1.0 - exp(-d * age)) / d)
		var pos: Vector2 = (q.pos0 as Vector2) + travel + 0.5 * (q.grav as Vector2) * age * age
		var radius: float = float(q.size) * maxf(0.06, 1.0 + float(q.grow) * k)
		var c: Color = (q.col as Color).lerp(q.col_b as Color, k)
		c.a = clampf(c.a * (1.0 - k) * alpha_mul, 0.0, 1.0)
		soft(pos, radius, c)
