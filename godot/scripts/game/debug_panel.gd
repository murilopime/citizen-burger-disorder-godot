class_name DebugPanel
extends HBoxContainer
## The Debug page of the main menu and the pause menu, there when Debug Mode is
## on in the options. Switches the ways of the customers (NavView) on and off.
## Shows how a picture from the computer looks as a skin,
## and shows it anew whenever its file is saved again. (Only here: nobody
## wears it in the game.)

signal closed

const LOOK_EVERY := 0.5  ## seconds between looking whether the file has changed
const LARGEST := 2048  ## pixels; more than that is made smaller
const HOW := "Choose a picture, or drop one on the window.\n\nBest is 256 x 512, laid out as TEMPLATE.png: the head at the top, the shirt in the middle, the legs below.\n\nDrag the body to turn it."

var preview: SkinPreview

var _paths: CheckBox
var _status: Label
var _dialog: FileDialog
var _path := ""
var _saved_at := 0  ## when the file shown was last changed
var _look_in := 0.0


func _init() -> void:
	add_theme_constant_override("separation", 24)
	preview = SkinPreview.new()
	preview.custom_minimum_size = Vector2(320, 440)
	add_child(preview)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size.x = 360
	add_child(column)
	var back := UIStyle.button("Back", 360)
	back.pressed.connect(func(): closed.emit())
	column.add_child(back)
	_paths = CheckBox.new()
	_paths.text = "Show Where Customers Go" if not Net.is_guest() else "Where Customers Go: host only"
	_paths.disabled = Net.is_guest()  # (they are not walking in this game, only shown)
	_paths.button_pressed = GameSettings.show_paths
	_paths.toggled.connect(_on_paths)
	column.add_child(_paths)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 14)
	for kind in [NavView.COMING, NavView.SITTING, NavView.LEAVING, NavView.RAT]:
		var label := UIStyle.shadow_label(kind[1], 16)
		label.add_theme_color_override("font_color", kind[0])
		legend.add_child(label)
	column.add_child(legend)
	column.add_child(UIStyle.shadow_label("Skin Preview", 26))
	var choose := UIStyle.button("Choose a Picture...", 360)
	choose.pressed.connect(func(): _dialog.popup_centered_ratio(0.7))
	column.add_child(choose)
	var badge := CheckBox.new()
	badge.text = "Name Badge"
	badge.button_pressed = true
	badge.toggled.connect(func(on): preview.badge.visible = on)
	column.add_child(badge)
	_status = UIStyle.shadow_label(HOW, 16)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 360
	column.add_child(_status)
	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga", "Pictures")
	_dialog.file_selected.connect(show_file)
	add_child(_dialog)


func _ready() -> void:
	_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	get_window().files_dropped.connect(func(files):
		if is_visible_in_tree():
			show_file(files[0]))


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0 or _path == "" or not is_visible_in_tree():
		return
	_look_in = LOOK_EVERY
	var saved_at := FileAccess.get_modified_time(_path)
	if saved_at != _saved_at and saved_at != 0:
		var image := _read(_path)
		if image:  # (or it is just being written: next time)
			_show(image, saved_at)


func _on_paths(on: bool) -> void:
	GameSettings.show_paths = on
	GameSettings.save_settings()


## Puts the picture in this file on the body.
func show_file(path: String) -> void:
	var image := _read(path)
	if image == null:
		_status.text = "%s is not a picture that can be read. Use a .png or .jpg." % path.get_file()
		return
	_path = path
	_show(image, FileAccess.get_modified_time(path))


func _show(image: Image, saved_at: int) -> void:
	_saved_at = saved_at
	var size := image.get_size()
	var text := "%s, %d x %d\n\nSave it again in your drawing program and it changes here too." % [_path.get_file(), size.x, size.y]
	if absf(float(size.y) / size.x - 2.0) > 0.02:
		text += "\n\nIt is not twice as high as it is wide, so it looks stretched. Best is 256 x 512."
	_status.text = text
	if maxi(size.x, size.y) > LARGEST:
		var less := float(LARGEST) / maxi(size.x, size.y)
		image.resize(maxi(int(size.x * less), 1), maxi(int(size.y * less), 1))
	image.generate_mipmaps()
	preview.wear(image)


## The picture in a file, or null.
static func _read(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	var problem := ERR_FILE_UNRECOGNIZED
	match path.get_extension().to_lower():
		"png":
			problem = image.load_png_from_buffer(bytes)
		"jpg", "jpeg":
			problem = image.load_jpg_from_buffer(bytes)
		"webp":
			problem = image.load_webp_from_buffer(bytes)
		"bmp":
			problem = image.load_bmp_from_buffer(bytes)
		"tga":
			problem = image.load_tga_from_buffer(bytes)
	return image if problem == OK and not image.is_empty() else null
