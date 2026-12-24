extends Node2D
## Top-down arena floor: dark plate, grid, soft team lights and floor markings.

const GRID := 48.0

var arena_rect := Rect2(16, 72, 1248, 486)
var player_pos := Vector2(360, 305)
var enemy_pos := Vector2(920, 305)

func _ready() -> void:
	z_index = 0
	get_viewport().size_changed.connect(queue_redraw)

func _draw() -> void:
	var vs := get_viewport_rect().size
	var tex := BaseVfx.soft_tex()
	# whole-screen dark base
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.035, 0.042, 0.07))
	# arena plate
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.07, 0.085, 0.135)
	plate.set_corner_radius_all(22)
	plate.set_border_width_all(1)
	plate.border_color = Color(0.3, 0.45, 0.75, 0.28)
	plate.shadow_color = Color(0, 0, 0, 0.35)
	plate.shadow_size = 14
	draw_style_box(plate, arena_rect)
	# clipped content inside the plate: grid and lights
	var r := arena_rect.grow(-2.0)
	# team floor lights (normal blend soft textures)
	draw_texture_rect(tex, Rect2(player_pos.x - 260, player_pos.y - 220, 520, 440), false, Color(0.2, 0.6, 0.95, 0.16))
	draw_texture_rect(tex, Rect2(enemy_pos.x - 260, enemy_pos.y - 220, 520, 440), false, Color(0.95, 0.3, 0.22, 0.14))
	# grid lines
	var x := r.position.x + fmod(GRID - fposmod(r.position.x, GRID), GRID)
	while x < r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.45, 0.6, 0.9, 0.07), 1.0)
		x += GRID
	var y := r.position.y + fmod(GRID - fposmod(r.position.y, GRID), GRID)
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0.45, 0.6, 0.9, 0.07), 1.0)
		y += GRID
	# Center markings. Circle, crosshair and dashed line share the exact same
	# midpoint between the two duelists (no asymmetric offset / vertical drift).
	var c := (player_pos + enemy_pos) * 0.5
	draw_arc(c, 106.0, 0.0, TAU, 72, Color(0.5, 0.65, 0.9, 0.16), 1.8, true)
	draw_arc(c, 108.0, 0.0, TAU, 72, Color(0.5, 0.65, 0.9, 0.07), 5.0, true)
	draw_line(c + Vector2(-16, 0), c + Vector2(16, 0), Color(0.6, 0.75, 1.0, 0.30), 2.0, true)
	draw_line(c + Vector2(0, -16), c + Vector2(0, 16), Color(0.6, 0.75, 1.0, 0.30), 2.0, true)
	# Symmetric centred dashes along the perpendicular bisector of the duelists.
	var dir := (enemy_pos - player_pos).normalized()
	var perp := dir.orthogonal()
	var dash_half := 6.5
	var dash_step := 25.0
	var dash_count := 6
	for i in range(-dash_count, dash_count + 1):
		var offset := float(i) * dash_step
		draw_line(c + perp * (offset - dash_half), c + perp * (offset + dash_half), Color(0.65, 0.75, 1.0, 0.22), 2.0, true)
	# corner brackets
	var bl := 22.0
	var bc := Color(0.5, 0.7, 1.0, 0.35)
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx := 1.0 if corner.x < c.x else -1.0
		var sy := 1.0 if corner.y < c.y else -1.0
		var p: Vector2 = corner
		draw_line(p + Vector2(sx * 6, 0), p + Vector2(sx * (6 + bl), 0), bc, 2.0)
		draw_line(p + Vector2(0, sy * 6), p + Vector2(0, sy * (6 + bl)), bc, 2.0)
