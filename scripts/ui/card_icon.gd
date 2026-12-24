extends Control
class_name CardIcon
## Card family icon drawn with simple Godot vector primitives (_draw).
## No external textures are used.

enum Kind { ATTACK, DEFENSE, TACTICAL, TRICK, EQUIPMENT, SUPPORT }

const INK := Color("0f1420")
const COLORS := {
	Kind.ATTACK: Color("e5534b"),
	Kind.DEFENSE: Color("4a9ee8"),
	Kind.TACTICAL: Color("3fb8af"),
	Kind.TRICK: Color("a371f7"),
	Kind.EQUIPMENT: Color("e8a33d"),
	Kind.SUPPORT: Color("4cc38a"),
}

@export var kind: Kind = Kind.ATTACK:
	set(value):
		kind = value
		queue_redraw()

func _draw() -> void:
	var color: Color = COLORS.get(kind, Color.WHITE)
	var center := size * 0.5
	var r: float = minf(size.x, size.y) * 0.42
	match kind:
		Kind.ATTACK:
			draw_colored_polygon(_star(center, r, r * 0.45, 8), color)
			draw_colored_polygon(_polygon(center, r * 0.5, 4, 0.0), INK)
			draw_colored_polygon(_polygon(center, r * 0.28, 4, 0.0), color)
		Kind.DEFENSE:
			var shield := PackedVector2Array([
				center + Vector2(-r * 0.8, -r * 0.85),
				center + Vector2(r * 0.8, -r * 0.85),
				center + Vector2(r * 0.8, r * 0.1),
				center + Vector2(0.0, r),
				center + Vector2(-r * 0.8, r * 0.1),
			])
			draw_colored_polygon(shield, color)
			draw_colored_polygon(_scale_points(shield, center, 0.55), INK)
		Kind.TACTICAL:
			draw_arc(center, r * 0.72, 0.0, TAU, 32, color, 5.0, true)
			draw_circle(center, r * 0.16, color)
			for i in 4:
				var dir := Vector2.RIGHT.rotated(TAU * float(i) / 4.0)
				draw_line(center + dir * (r * 0.45), center + dir * (r * 1.08), color, 5.0, true)
		Kind.TRICK:
			draw_colored_polygon(_polygon(center, r, 4, 0.0), color)
			draw_colored_polygon(_polygon(center, r * 0.5, 4, 0.0), INK)
			draw_circle(center, r * 0.22, color)
		Kind.EQUIPMENT:
			draw_colored_polygon(_polygon(center, r, 6, PI / 6.0), color)
			draw_circle(center, r * 0.32, INK)
		Kind.SUPPORT:
			draw_circle(center, r, color)
			draw_rect(Rect2(center - Vector2(r * 0.62, r * 0.2), Vector2(r * 1.24, r * 0.4)), INK)
			draw_rect(Rect2(center - Vector2(r * 0.2, r * 0.62), Vector2(r * 0.4, r * 1.24)), INK)

func _polygon(center: Vector2, radius: float, sides: int, start_angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := start_angle + TAU * float(i) / float(sides)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points

func _star(center: Vector2, outer: float, inner: float, points: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in points * 2:
		var angle := -PI * 0.5 + TAU * float(i) / float(points * 2)
		var radius := outer if i % 2 == 0 else inner
		result.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return result

func _scale_points(points: PackedVector2Array, center: Vector2, factor: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(center + (point - center) * factor)
	return result
