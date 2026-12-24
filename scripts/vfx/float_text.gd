class_name FloatText
extends BaseVfx
## Short floating popup text (e.g. "-15", "+25", "SHIELD").

var text := ""
var color := Color.WHITE
var font_size := 24
var rise := 44.0

func _init_fx() -> void:
	additive = false
	dur = 0.95

func paint(p: float) -> void:
	var font := ThemeDB.fallback_font
	var a := 1.0 - _smooth(seg(p, 0.55, 1.0))
	var pop := 1.0 + 0.45 * (1.0 - _out_back(clampf(p * 5.0, 0.0, 1.0)))
	var fs := int(round(float(font_size) * pop))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(-w * 0.5, -_out_cubic(p) * rise)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.02, 0.03, 0.06, 0.9 * a))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(color.r, color.g, color.b, a))
