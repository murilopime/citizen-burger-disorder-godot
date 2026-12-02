extends SceneTree
## Headless check: drop a patty on the grill and watch it cook.
## usage: godot --headless --path . --script res://tools/test_cooking.gd

func _init() -> void:
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	var grill: Area3D = level.get_node("~triggerGrill")
	var patty: RigidBody3D = level.get_node("Patty")
	var food := Food.of(patty)
	assert(food != null, "Patty has no Food component")
	var mat: ShaderMaterial = food._material
	print("patty type=", food.type, " ideal=", food.cook_time_ideal, " blend material=", mat != null)
	patty.global_position = grill.global_position + Vector3(0, 1.0, 0)
	patty.linear_velocity = Vector3.ZERO
	# With a window (not --headless), also save snapshots: raw, cooked, burnt.
	var shots_dir := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	var cam: Camera3D
	if shots_dir != "" and DisplayServer.get_name() != "headless":
		cam = Camera3D.new()
		get_root().add_child(cam)
		cam.global_transform = Transform3D(Basis(), patty.global_position + Vector3(0, 6, 8)).looking_at(patty.global_position)
		cam.current = true
	var shots := {"raw": false, "cooked": false, "burnt": false}
	Engine.time_scale = 4.0
	var t0 := Time.get_ticks_msec()
	var last_report := -1
	var in_grill := false
	while Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
		in_grill = grill.overlaps_body(patty)
		var game_s := int((Time.get_ticks_msec() - t0) / 1000.0 * Engine.time_scale)
		if game_s / 5 != last_report:
			last_report = game_s / 5
			print("t=%3ds in_grill=%s cooked=%.2f delay=%.2f overcooked=%.2f blend=%.2f temp=%.1f" % [
				game_s, in_grill, food.cooked, food.cooked_delay, food.overcooked,
				_num(mat.get_shader_parameter("blend")) if mat else -1.0, food.food_temp])
		if cam:
			cam.look_at(patty.global_position)
			for stage in shots:
				var due: bool = {"raw": true, "cooked": food.cooked >= 1.0, "burnt": food.overcooked >= 1.0}[stage]
				if due and not shots[stage]:
					shots[stage] = true
					print("snapshot %s: blend=%s albedo=%s mesh_mat_is_ours=%s" % [stage, mat.get_shader_parameter("blend"),
						mat.get_shader_parameter("albedo"), food.renderer().get_surface_override_material(0) == mat])
					await RenderingServer.frame_post_draw
					get_root().get_texture().get_image().save_png(shots_dir.path_join("patty_%s.png" % stage))
		if food.overcooked >= 1.0:
			break
	print("RESULT cooked=%.2f overcooked=%.2f" % [food.cooked, food.overcooked])
	quit(0 if food.cooked > 0.5 else 1)


func _num(v: Variant) -> float:
	return float(v) if v is float or v is int else 0.0
