extends SceneTree
## Visual check of the main menu camera fly-through (needs a window): runs the
## menu at 4x speed and saves a picture every 2 real seconds with the shot.
## usage: godot --path . --script res://tools/watch_menu_camera.gd -- <out dir> [real seconds]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var seconds := float(args[1]) if args.size() > 1 else 44.0
	await process_frame
	get_root().size = Vector2i(960, 540)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await process_frame
	await process_frame
	Engine.time_scale = 4.0
	var anim := current_scene.find_child("MovementAnimation", true, false)
	var t := 0.0
	var shot := 0
	while t < seconds:
		await create_timer(2.0, true, false, true).timeout
		t += 2.0
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out_dir + "/menucam_%02d.png" % shot)
		print("%02d game t=%.0f shot=%d pos=%s" % [shot, t * 4.0, anim.current_index, anim._node.global_position.snapped(Vector3.ONE * 0.1)])
		shot += 1
	quit()
