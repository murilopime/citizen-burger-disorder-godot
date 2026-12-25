class_name PauseMenu
extends CanvasLayer
## In-game menu of menu.cs (Esc): Resume, Options, Quit to Main Menu; online
## also who is in and how to join, with Debug Mode on also Debug.
## Like the original it does not stop the game (the kitchen keeps running);
## it only frees the mouse.

const MAIN_MENU := "res://scenes/main_menu.tscn"

static var is_open := false

var _ui: Control
var _main: HBoxContainer
var _options: OptionsPanel
var _debug: DebugPanel
var _debug_button: Button


func _ready() -> void:
	add_to_group("pause_menu")
	layer = 10
	_ui = Control.new()
	_ui.theme = UIStyle.theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	_ui.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_ui.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main = HBoxContainer.new()
	_main.add_theme_constant_override("separation", 50)
	center.add_child(_main)
	_main.add_child(OnlineInfo.new())
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_main.add_child(buttons)
	for item in [["Resume", close], ["Options", _show_options], ["Debug", _show_debug], ["Quit to Main Menu", _quit_to_menu]]:
		var b := UIStyle.button(item[0], 300)
		b.pressed.connect(item[1])
		buttons.add_child(b)
		if item[0] == "Debug":
			_debug_button = b

	_options = OptionsPanel.new()
	_options.visible = false
	_options.closed.connect(_show_main)
	center.add_child(_options)
	_ui.visible = false
	is_open = false


func _exit_tree() -> void:
	is_open = false


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_show_main()
	_ui.visible = true
	is_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	_ui.visible = false
	is_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show_options() -> void:
	_main.visible = false
	_options.open()


func _show_debug() -> void:
	if _debug == null:  # (few ever need it)
		_debug = DebugPanel.new()
		_debug.closed.connect(_show_main)
		_options.add_sibling(_debug)
	_main.visible = false
	_debug.visible = true


func _show_main() -> void:
	_debug_button.visible = GameSettings.debug_mode
	_options.visible = false
	if _debug:
		_debug.visible = false
	_main.visible = true


func _quit_to_menu() -> void:
	is_open = false
	Net.of(get_tree()).leave()
	get_tree().change_scene_to_file(MAIN_MENU)
