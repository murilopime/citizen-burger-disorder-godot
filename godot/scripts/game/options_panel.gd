class_name OptionsPanel
extends VBoxContainer
## The Options page of menu.cs: mouse sensitivity (1-20) and look inversion,
## whether the button hints show, and Debug Mode; saved right away. Used by the
## main menu and the pause menu.

signal closed

var _sens_label: Label
var _slider: HSlider
var _invert: CheckBox
var _hints: CheckBox
var _debug: CheckBox


func _init() -> void:
	add_theme_constant_override("separation", 14)
	var back := UIStyle.button("Back", 360)
	back.pressed.connect(func(): closed.emit())
	add_child(back)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_sens_label = UIStyle.shadow_label("", 22)
	_sens_label.custom_minimum_size = Vector2(190, 0)
	_sens_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(_sens_label)
	_slider = HSlider.new()
	_slider.min_value = 1
	_slider.max_value = 20
	_slider.step = 1
	_slider.custom_minimum_size = Vector2(160, 30)
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_sensitivity)
	row.add_child(_slider)
	add_child(row)
	_invert = CheckBox.new()
	_invert.text = "Look Inversion"
	_invert.toggled.connect(_on_invert)
	add_child(_invert)
	_hints = CheckBox.new()
	_hints.text = "Show Button Hints"
	_hints.toggled.connect(_on_hints)
	add_child(_hints)
	_debug = CheckBox.new()
	_debug.text = "Debug Mode"
	_debug.toggled.connect(_on_debug)
	add_child(_debug)


func open() -> void:
	GameSettings.ensure_loaded()
	_slider.set_value_no_signal(GameSettings.sensitivity)
	_invert.set_pressed_no_signal(GameSettings.invert_look)
	_hints.set_pressed_no_signal(GameSettings.show_hints)
	_debug.set_pressed_no_signal(GameSettings.debug_mode)
	_sens_label.text = "Sensitivity: %d" % int(GameSettings.sensitivity)
	visible = true


func _on_sensitivity(v: float) -> void:
	GameSettings.sensitivity = v
	_sens_label.text = "Sensitivity: %d" % int(v)
	GameSettings.save_settings()


func _on_invert(on: bool) -> void:
	GameSettings.invert_look = on
	GameSettings.save_settings()


func _on_hints(on: bool) -> void:
	GameSettings.show_hints = on
	GameSettings.save_settings()


func _on_debug(on: bool) -> void:
	GameSettings.debug_mode = on
	GameSettings.save_settings()
