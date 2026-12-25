extends Node3D
## Main menu (menu.cs): the MainMenu scene as a backdrop with its music, the
## title, the version, a name for the player, and Play (alone) / Multiplayer /
## Options / Quit, with Debug Mode on also Debug. (The original logged in on the game's website.)

const GAME := "res://scenes/game.tscn"

var _ui: Control
var _main: Control
var _options: OptionsPanel
var _online: MultiplayerPanel
var _debug: DebugPanel
var _debug_button: Button
var _name_edit: LineEdit


func _ready() -> void:
	GameSettings.ensure_loaded()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UIStyle.theme()
	layer.add_child(_ui)

	var title := UIStyle.shadow_label("CITIZEN BURGER DISORDER by DarKer", 44)
	_ui.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 24
	title.offset_bottom = 90

	var version := UIStyle.shadow_label("V" + GameSettings.VERSION, 20)
	_ui.add_child(version)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -170
	version.offset_top = -44
	version.offset_right = -16
	version.offset_bottom = -12

	var center := CenterContainer.new()
	_ui.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 80
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 12)
	center.add_child(_main)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	var name_label := UIStyle.shadow_label("Username:", 26)
	name_row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = GameSettings.username
	_name_edit.placeholder_text = "Cook"
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(240, 48)
	_name_edit.text_submitted.connect(func(_t): _play())
	name_row.add_child(_name_edit)
	_main.add_child(name_row)
	for item in [["Play", _play], ["Multiplayer", _show_online], ["Options", _show_options], ["Debug", _show_debug], ["Quit", get_tree().quit]]:
		var b := UIStyle.button(item[0], 360)
		b.pressed.connect(item[1])
		_main.add_child(b)
		if item[0] == "Debug":
			_debug_button = b
			b.visible = GameSettings.debug_mode

	_options = OptionsPanel.new()
	_options.visible = false
	_options.closed.connect(_show_main)
	center.add_child(_options)

	_online = MultiplayerPanel.new()
	_online.visible = false
	_online.closed.connect(_show_main)
	_online.entered.connect(func(): get_tree().change_scene_to_file(GAME))
	center.add_child(_online)
	if Net.message != "":
		# Back here because the online game is over: say why. (Not yet: Net
		# may only be made when the tree is done with putting this in.)
		_show_online.call_deferred(Net.message)
		Net.message = ""


func _play() -> void:
	_save_name()
	get_tree().change_scene_to_file(GAME)


func _save_name() -> void:
	GameSettings.username = _name_edit.text.strip_edges()
	GameSettings.save_settings()


func _show_online(status := "") -> void:
	_save_name()
	_online.username = GameSettings.username
	_main.visible = false
	_online.open(status)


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
	_online.visible = false
	_main.visible = true
