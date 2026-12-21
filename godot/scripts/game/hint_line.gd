class_name HintLine
extends CanvasLayer
## One line at the bottom of the screen: what the mouse buttons do now.
## Can be turned off in the options (GameSettings.show_hints).

var _label: Label


func _ready() -> void:
	GameSettings.ensure_loaded()
	visible = GameSettings.show_hints
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -44.0
	_label.offset_bottom = -14.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)


func _process(_delta: float) -> void:
	visible = GameSettings.show_hints  # (it can change in the pause menu)


func show_text(text: String) -> void:
	_label.text = text
