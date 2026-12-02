extends SceneTree
## Debug helper: renders a scene and saves screenshots.
## usage: godot --path . --script res://tools/screenshot.gd -- <scene.tscn> <out_dir> [cam_x cam_y cam_z look_x look_y look_z]
## Without a camera position it frames the whole scene from above at an angle,
## plus one shot from each Camera3D found in the scene.

func _init():
	var args := OS.get_cmdline_user_args()
	var scene_path: String = args[0]
	var out_dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var root: Node = load(scene_path).instantiate()
	get_root().add_child(root)
	get_root().size = Vector2i(1280, 720)
	await process_frame

	var shots := []  # [name, Transform3D or Camera3D]
	if args.size() >= 3 and args[2].begins_with("@"):
		# frame a named node: @NodeName [distance]
		var target: Node3D = root.find_child(args[2].substr(1), true, false)
		var c := target.global_position
		var d := float(args[3]) if args.size() >= 4 else 6.0
		for i in 4:
			var ang := PI / 4 + i * PI / 2
			var eye := c + Vector3(cos(ang) * d, d * 0.7, sin(ang) * d)
			shots.append(["%s_%d" % [target.name, i], Transform3D(Basis(), eye).looking_at(c, Vector3.UP)])
	elif args.size() >= 8:
		var eye := Vector3(float(args[2]), float(args[3]), float(args[4]))
		var at := Vector3(float(args[5]), float(args[6]), float(args[7]))
		shots.append(["custom", Transform3D().looking_at(at - eye, Vector3.UP).translated(eye)])
	else:
		var aabb := _scene_aabb(root)
		var c := aabb.get_center()
		var r := aabb.size.length() * 0.55
		print("scene aabb: ", aabb)
		for i in 4:
			var ang := PI / 4 + i * PI / 2
			var eye := c + Vector3(cos(ang) * r, r * 0.8, sin(ang) * r)
			shots.append(["overview_%d" % i, Transform3D(Basis(), eye).looking_at(c, Vector3.UP)])
		shots.append(["top", Transform3D(Basis(), c + Vector3(0, r * 1.6, 0.01)).looking_at(c, Vector3.UP)])
		for cam in root.find_children("*", "Camera3D", true, false):
			shots.append(["cam_" + cam.name, cam])

	var cam := Camera3D.new()
	cam.far = 4000
	get_root().add_child(cam)
	for s in shots:
		if s[1] is Camera3D:
			s[1].current = true
		else:
			cam.global_transform = s[1]
			cam.current = true
		for f in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		var p: String = out_dir.path_join(s[0] + ".png")
		img.save_png(p)
		print("saved ", p)
	quit()

func _scene_aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for v in n.find_children("*", "VisualInstance3D", true, false):
		if not (v is MeshInstance3D) or not v.is_visible_in_tree():
			continue
		var b: AABB = v.global_transform * v.get_aabb()
		if b.size.length() > 500:
			continue
		box = b if first else box.merge(b)
		first = false
	return box
