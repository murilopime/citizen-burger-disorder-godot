class_name UIStyle
## Shared look of the menus (Unity's OnGUI with the game's MainSkin and the
## Eras Bold font): dark translucent buttons and white text.

const FONT := "res://assets/Resources/text/ERASBD.ttf"
const SHADOW := Color(0.1, 0.1, 0.1)  ## Color.Lerp(black, grey, 0.1)


static func theme() -> Theme:
	var t := Theme.new()
	var font := load(FONT) as Font
	t.default_font = font
	t.default_font_size = 22
	for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {
			"normal": Color(0.1, 0.1, 0.1, 0.75),
			"hover": Color(0.25, 0.25, 0.25, 0.85),
			"pressed": Color(0.4, 0.15, 0.1, 0.9),
			"focus": Color(0.1, 0.1, 0.1, 0.75),
			"disabled": Color(0.1, 0.1, 0.1, 0.4),
		}[kind]
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(10)
		if kind == "focus":
			sb.draw_center = false
			sb.border_color = Color(1, 0.8, 0.3)
			sb.set_border_width_all(2)
		t.set_stylebox(kind, "Button", sb)
		if kind == "normal" or kind == "focus":
			var le := sb.duplicate() as StyleBoxFlat
			if kind == "focus":
				le.draw_center = true
				le.bg_color = Color(0.1, 0.1, 0.1, 0.75)
			t.set_stylebox(kind, "LineEdit", le)
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_color", "CheckBox", Color.WHITE)
	t.set_icon("unchecked", "CheckBox", _empty_box())
	return t


## (Godot's own can hardly be seen on a dark button.)
static func _empty_box() -> ImageTexture:
	var box := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	box.fill_rect(Rect2i(1, 1, 14, 14), Color(0.88, 0.88, 0.88))
	box.fill_rect(Rect2i(3, 3, 10, 10), Color(0.1, 0.1, 0.1))
	return ImageTexture.create_from_image(box)


## OnGUI drew big labels twice: a dark copy 2 px down-left, then white.
static func shadow_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", SHADOW)
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func button(text: String, width := 220.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 56)
	return b
