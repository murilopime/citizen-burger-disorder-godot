extends SceneTree
## Bakes the two navigation meshes (NPCs and rats) of the level from its
## static colliders and saves them under res://assets/nav/. Run it again after
## changing the level.
## usage: godot --headless --path . --script res://tools/bake_navmesh.gd
##
## Every static body on a blocking layer is put in a group and parsed
## explicitly: scanning the level from its root left out most walls (the
## invisible walls and the buildings among them).
const GROUP := "_nav_source"


func _init():
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	var bodies := 0
	for b in level.find_children("*", "StaticBody3D", true, false):
		if (b as StaticBody3D).collision_layer & Nav.BLOCKING_MASK:
			b.add_to_group(GROUP)
			bodies += 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Nav.DIR))
	for kind in [Nav.Kind.NPC, Nav.Kind.RAT]:
		var t := Time.get_ticks_msec()
		var mesh := Nav.new_mesh(kind)
		mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
		mesh.geometry_source_group_name = GROUP
		var source := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(mesh, source, level)
		NavigationServer3D.bake_from_source_geometry_data(mesh, source)
		var err := ResourceSaver.save(mesh, Nav.mesh_path(kind), ResourceSaver.FLAG_COMPRESS)
		print("%s: %d bodies, %d source vertices, %d polygons, %d ms, save=%s" % [Nav.Kind.keys()[kind], bodies,
				source.get_vertices().size() / 3, mesh.get_polygon_count(), Time.get_ticks_msec() - t, error_string(err)])
	quit(0)
