extends SceneTree
## Check of Debug Mode: the switch in the options brings the Debug button in
## the main menu and the pause menu, and is remembered; the skin preview shows
## a picture from a file, shows it anew when the file is saved again, and says
## so when it cannot read it or the shape is wrong; the ways of customers and
## rats are drawn from where they are to where they go, and can be switched off.
## usage: godot --headless --path . --script res://tools/test_debug.gd
## With a window and an output directory (-- <dir>) it takes pictures as well.

const FILE := "user://test_skin.png"

var failures := 0
var out := ""


func _init() -> void:
	await process_frame
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	GameSettings.ensure_loaded()
	var was := GameSettings.debug_mode
	var paths_were := GameSettings.show_paths
	GameSettings.show_paths = true
	GameSettings.debug_mode = false
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(0.5)
	var menu := current_scene
	_check(not menu._debug_button.visible, "no Debug button at first")
	menu._show_options()
	await _snap("options")
	menu._options._debug.button_pressed = true
	menu._show_main()
	_check(menu._debug_button.visible, "Debug Mode in the options brings it")
	GameSettings._loaded = false
	GameSettings.debug_mode = false
	GameSettings.ensure_loaded()
	_check(GameSettings.debug_mode, "and is remembered")
	await _snap("menu")
	menu._debug_button.pressed.emit()
	var panel: DebugPanel = menu._debug
	_check(panel.is_visible_in_tree() and not menu._main.visible, "it opens the page")
	await _snap("empty")

	# Pictures.
	var skin := panel.preview._skin
	var plain := skin.albedo_texture
	var path := ProjectSettings.globalize_path(FILE)
	_paint(Color.RED, Vector2i(256, 512)).save_png(FILE)
	panel.show_file(path)
	_check(_color(skin) == Color.RED, "a picture is on the body")
	_check("256 x 512" in panel._status.text and not "stretched" in panel._status.text, "and its size is told")
	skin.albedo_texture = plain
	get_root().files_dropped.emit(PackedStringArray([path]))
	_check(_color(skin) == Color.RED, "dropped on the window as well")
	await _wait(1.2)  # (files tell the time in seconds)
	_paint(Color.BLUE, Vector2i(256, 512)).save_png(FILE)
	await _wait(1.0)
	_check(_color(skin) == Color.BLUE, "saved again, it changes")
	await _wait(1.2)
	FileAccess.open(FILE, FileAccess.WRITE).store_string("half a pict")
	await _wait(1.0)
	_check(_color(skin) == Color.BLUE, "half a file does no harm")
	_paint(Color.GREEN, Vector2i(3000, 1000)).save_png(FILE)
	panel.show_file(path)
	_check("stretched" in panel._status.text and "3000 x 1000" in panel._status.text and skin.albedo_texture.get_width() <= DebugPanel.LARGEST, "another shape is told, and a big one made smaller")
	for kind in ["jpg", "webp"]:
		var other := "user://test_skin.%s" % kind
		if kind == "jpg":
			_paint(Color.RED, Vector2i(256, 512)).save_jpg(other)
		else:
			_paint(Color.RED, Vector2i(256, 512)).save_webp(other)
		panel.show_file(ProjectSettings.globalize_path(other))
		_check(_color(skin).r > 0.95 and _color(skin).g < 0.05, "a .%s works" % kind)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(other))
	FileAccess.open("user://test_skin.txt", FileAccess.WRITE).store_string("hello")
	var before := skin.albedo_texture
	panel.show_file(ProjectSettings.globalize_path("user://test_skin.txt"))
	_check("not a picture" in panel._status.text and skin.albedo_texture == before, "a text is not a picture")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_skin.txt"))
	DirAccess.remove_absolute(path)
	_check((load("res://assets/Resources/skins/materials/1staff.tres") as StandardMaterial3D).albedo_texture == plain, "the game's own skin is untouched")

	# Turning.
	panel.preview._gui_input(_drag(Vector2(150, 0)))
	_check(absf(panel.preview._turned.rotation.y - deg_to_rad(90.0)) < 0.01, "dragging turns it")
	panel.preview._gui_input(_drag(Vector2(0, 5000)))
	_check(absf(panel.preview._tilted.rotation.x) <= deg_to_rad(80.1), "but not upside down")
	if out != "":
		panel.preview._tilted.rotation.x = 0.0
		panel.preview._turned.rotation.y = deg_to_rad(25.0)
		panel.show_file(ProjectSettings.globalize_path("res://assets/Resources/skins/jorji.png"))
		await _snap("skin")
	panel.closed.emit()
	_check(menu._main.visible and not panel.visible, "Back goes back")

	# In the game.
	change_scene_to_file("res://scenes/game.tscn")
	await _wait(1.0)
	var players := get_nodes_in_group("Player").size()
	var pause: PauseMenu = get_nodes_in_group("pause_menu")[0]
	pause.open()
	_check(pause._debug_button.visible, "the pause menu has it too")
	pause._debug_button.pressed.emit()
	await _wait(0.3)
	_check(pause._debug.is_visible_in_tree() and get_nodes_in_group("Player").size() == players, "the body there is not a player")
	await _snap("pause")
	await _paths(pause._debug)
	pause.close()
	pause.open()
	_check(pause._main.visible and not pause._debug.visible, "it opens at the front page again")
	GameSettings.debug_mode = was
	GameSettings.show_paths = paths_were
	GameSettings.save_settings()
	pause._show_main()
	_check(pause._debug_button.visible == was, "without Debug Mode it is gone")
	print("RESULT failures=%d" % failures)
	quit(failures)


func _paths(panel: DebugPanel) -> void:
	var view: NavView = current_scene.find_children("*", "NavView", true, false)[0]
	var spawner: SpawnNPC = current_scene.level.find_children("SpawnNPC", "Node", true, false)[0]
	var coming := spawner.spawn_npc(NPC.Wants.TO_ENTER, 1)
	var passing := spawner.spawn_npc(NPC.Wants.TO_EXIT_SCENE, 1)
	passing.find_exit(true)
	var trigger: FloorTrigger = current_scene.level.get_node("!FloorTrigger/FloorTrigger")
	var rat := trigger.spawn_rat(current_scene.level.get_node("Spawn").global_position)
	await _wait(1.0)
	var door := NPC.entrance_of(current_scene.level).global_position
	_check(coming.route().size() > 2 and coming.route()[0].distance_to(coming.body.global_position) < 0.01
			and UnityComponent.flat_distance(coming.route()[-1], door) < 8.0, "a customer's way goes from the body to the door (%d points)" % coming.route().size())
	_check(passing.route().size() > 1 and rat.route().size() > 1, "a passer-by and a rat have one too")
	_check(view.visible and view._drawn.get_surface_count() == 1, "they are drawn")
	var colors: PackedColorArray = view._drawn.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for kind in [NavView.COMING, NavView.LEAVING, NavView.RAT]:
		_check(Array(colors).any(func(c): return absf(c.r - kind[0].r) + absf(c.g - kind[0].g) + absf(c.b - kind[0].b) < 0.05), "%s has its colour" % kind[1])
	panel._paths.button_pressed = false
	await _wait(0.1)
	_check(not view.visible and view._drawn.get_surface_count() == 0, "switched off they are gone")
	panel._paths.button_pressed = true
	GameSettings.debug_mode = false
	await _wait(0.1)
	_check(not view.visible, "and without Debug Mode")
	GameSettings.debug_mode = true


func _paint(color: Color, size: Vector2i) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	image.fill(color)
	return image


func _color(skin: StandardMaterial3D) -> Color:
	return skin.albedo_texture.get_image().get_pixel(5, 5)


func _drag(by: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.relative = by
	return event


func _snap(what: String) -> void:
	await _wait(0.3)
	if out != "":
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out + "/debug_%s.png" % what)


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
