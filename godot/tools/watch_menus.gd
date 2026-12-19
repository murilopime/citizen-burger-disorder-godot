extends SceneTree
## Visual check of the menus (needs a window): main menu, its options, then
## the game with the pause menu and its options.
## usage: godot --path . --script res://tools/watch_menus.gd -- <out dir>

var out_dir := ""


func _init() -> void:
	out_dir = OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(1.0).timeout
	await _snap("main")
	current_scene._show_options()
	await create_timer(0.2).timeout
	await _snap("main_options")
	current_scene._show_main()
	current_scene._play()
	await create_timer(2.0).timeout
	get_nodes_in_group("pause_menu")[0].open()
	await create_timer(0.2).timeout
	await _snap("pause")
	get_nodes_in_group("pause_menu")[0]._show_options()
	await create_timer(0.2).timeout
	await _snap("pause_options")
	get_nodes_in_group("pause_menu")[0]._quit_to_menu()
	await create_timer(1.0).timeout
	print("back in: %s" % current_scene.name)
	quit()


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out_dir + "/menu_%s.png" % what)
