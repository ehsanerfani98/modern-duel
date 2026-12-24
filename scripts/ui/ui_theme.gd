class_name UiTheme
extends RefCounted
## Shared theme for the whole game. All visuals are built with Godot's own
## resources (StyleBoxFlat, SystemFont) and no external asset files.

const BG := Color("0f1420")
const PANEL := Color("182133")
const PANEL_LIGHT := Color("243049")
const TEXT := Color("e8edf5")
const TEXT_MUTED := Color("8b98ad")
const ACCENT := Color("ffb347")
const DANGER := Color("e5534b")
const SUCCESS := Color("4cc38a")

## Keyed by CardIcon.Kind values (kept as ints to avoid a script dependency).
const TYPE_COLORS := {
	0: Color("e5534b"), # Attack
	1: Color("4a9ee8"), # Defense
	2: Color("3fb8af"), # Tactical
	3: Color("a371f7"), # Trick
	4: Color("e8a33d"), # Equipment
	5: Color("4cc38a"), # Support
}

const FA_DIGITS: PackedStringArray = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]

static func fa_number(value: int) -> String:
	var text := str(value)
	var result := ""
	for i in text.length():
		var ch := text[i]
		if ch >= "0" and ch <= "9":
			result += FA_DIGITS[int(ch)]
		else:
			result += ch
	return result

static func type_color(kind: int) -> Color:
	return TYPE_COLORS.get(kind, ACCENT)

static func build_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Vazirmatn", "Segoe UI", "Tahoma", "Noto Sans Arabic", "Noto Naskh Arabic", "Arial"])
	font.allow_system_fallback = true
	return font

static func flat_style(bg: Color, radius: int, border: int, border_color: Color, pad_h: int, pad_v: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.border_color = border_color
	style.content_margin_left = pad_h
	style.content_margin_right = pad_h
	style.content_margin_top = pad_v
	style.content_margin_bottom = pad_v
	return style

static func card_style(accent: Color) -> StyleBoxFlat:
	var style := flat_style(PANEL, 18, 3, accent, 0, 0)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 4)
	return style

static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = build_font()
	theme.default_font_size = 24

	theme.set_color("font_color", "Label", TEXT)

	var button_styles := {
		"normal": flat_style(Color("233150"), 16, 2, Color("3b4f78"), 24, 16),
		"hover": flat_style(Color("2d3f66"), 16, 2, ACCENT, 24, 16),
		"pressed": flat_style(Color("1b2740"), 16, 2, ACCENT, 24, 16),
		"disabled": flat_style(Color("1a2130"), 16, 2, Color("2a3448"), 24, 16),
	}
	for state in button_styles:
		theme.set_stylebox(state, "Button", button_styles[state])
	var focus_style := flat_style(Color(0, 0, 0, 0), 16, 2, ACCENT, 24, 16)
	theme.set_stylebox("focus", "Button", focus_style)
	theme.set_font_size("font_size", "Button", 28)
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_focus_color", "Button", TEXT)
	theme.set_color("font_disabled_color", "Button", TEXT_MUTED)

	theme.set_stylebox("panel", "PanelContainer", flat_style(PANEL, 18, 1, PANEL_LIGHT, 16, 16))
	theme.set_stylebox("panel", "Panel", flat_style(PANEL, 18, 1, PANEL_LIGHT, 0, 0))

	theme.set_type_variation("CardPanel", "PanelContainer")
	theme.set_stylebox("panel", "CardPanel", card_style(ACCENT))

	theme.set_type_variation("CostBadge", "PanelContainer")
	theme.set_stylebox("panel", "CostBadge", flat_style(Color("2b3a57"), 20, 1, Color("4a6294"), 8, 4))

	theme.set_stylebox("background", "ProgressBar", flat_style(Color("243049"), 8, 0, Color.TRANSPARENT, 0, 0))
	theme.set_stylebox("fill", "ProgressBar", flat_style(ACCENT, 8, 0, Color.TRANSPARENT, 0, 0))
	return theme
