extends SceneTree
## Windowed: draws the baked navigation meshes over the level, seen from
## above (NPC mesh green, rat mesh red), and saves screenshots: the whole play
## area and the restaurant.
## usage: godot --path . --script res://tools/watch_navmesh.gd -- <output dir>
func _init():
	var out := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://"
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	for kind in [Nav.Kind.RAT, Nav.Kind.NPC]:
		var nm: NavigationMesh = load(Nav.mesh_path(kind))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lift := Vector3.UP * (0.15 if kind == Nav.Kind.NPC else 0.1)
		for i in nm.get_polygon_count():
			var poly := nm.get_polygon(i)
			for j in range(1, poly.size() - 1):
				for k in [poly[0], poly[j], poly[j + 1]]:
					st.add_vertex(nm.vertices[k] + lift)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		mat.albedo_color = Color(0, 1, 0, 0.45) if kind == Nav.Kind.NPC else Color(1, 0, 0, 0.55)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		level.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	level.add_child(cam)
	cam.current = true
	cam.far = 9.0  # a slice above the street: roofs and ceilings are left out
	get_root().size = Vector2i(1600, 1000)
	var shots := {"all": [Vector3(0, 5, -75), 270.0], "restaurant": [Vector3(-5, 5, -45), 70.0]}
	for name in shots:
		cam.global_position = shots[name][0]
		cam.rotation_degrees = Vector3(-90, 0, 0)
		cam.size = shots[name][1]
		for i in 10:
			await process_frame
		var img := get_root().get_texture().get_image()
		img.save_png(out.path_join("navmesh_%s.png" % name))
	quit(0)
