extends SceneTree
## Bakes the two navigation meshes (NPCs and rats) of the level from its
## static colliders and saves them under res://assets/nav/. Run it again after
## changing the level.
## usage: godot --headless --path . --script res://tools/bake_navmesh.gd
##
## The walls go in as the physics engine sees them: every collider of the
## level is a box, and 33 of them have a sheared transform (non-uniform scale
## under a rotated parent, from the Unity scene). Jolt straightens a box out
## (rotation times scale), so the mesh is built from the straightened boxes;
## parsed as they are, routes ran into walls that stand elsewhere.


func _init():
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	var source := NavigationMeshSourceGeometryData3D.new()
	var boxes := 0
	for b in level.find_children("*", "StaticBody3D", true, false):
		if not ((b as StaticBody3D).collision_layer & Nav.BLOCKING_MASK):
			continue
		for s in b.find_children("*", "CollisionShape3D", false, false):
			var shape := s as CollisionShape3D
			if shape.disabled or shape.shape == null:
				continue
			if not (shape.shape is BoxShape3D):
				push_error("%s: only boxes are handled, not %s" % [level.get_path_to(shape), shape.shape.get_class()])
				continue
			var box := BoxMesh.new()
			box.size = (shape.shape as BoxShape3D).size
			var t := shape.global_transform
			var basis := t.basis.orthonormalized() * Basis.from_scale(t.basis.get_scale())
			source.add_mesh(box, Transform3D(basis, t.origin))
			boxes += 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Nav.DIR))
	for kind in [Nav.Kind.NPC, Nav.Kind.RAT]:
		var t := Time.get_ticks_msec()
		var mesh := Nav.new_mesh(kind)
		NavigationServer3D.bake_from_source_geometry_data(mesh, source)
		var err := ResourceSaver.save(mesh, Nav.mesh_path(kind), ResourceSaver.FLAG_COMPRESS)
		print("%s: %d boxes, %d source vertices, %d polygons, %d ms, save=%s" % [Nav.Kind.keys()[kind], boxes,
				source.get_vertices().size() / 3, mesh.get_polygon_count(), Time.get_ticks_msec() - t, error_string(err)])
	quit(0)
