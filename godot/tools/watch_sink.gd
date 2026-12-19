extends SceneTree
## Visual check of the sink bubbles (needs a window): a plate and a patty are
## dropped into the sink and a fixed camera takes a picture every second.
## usage: godot --path . --script res://tools/watch_sink.gd -- <out dir>

func _init() -> void:
	var out_dir := OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	current_scene = level
	await physics_frame
	TimeOfDay.instance._elapsed = 4.0 * 60.0
	var water: Area3D = level.get_node("Sink/Cube")
	var spot := water.global_position
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.global_position = spot + Vector3(0, 4, 5)
	cam.look_at(spot)
	cam.current = true
	var plate: RigidBody3D = level.get_node("Plate")
	var patty: RigidBody3D = level.get_node("Patty")
	plate.global_position = spot + Vector3(-1, 2, 0)
	patty.global_position = spot + Vector3(1, 2, 0)
	for i in 7:
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out_dir + "/sink_%d.png" % (i + 1))
	quit()
