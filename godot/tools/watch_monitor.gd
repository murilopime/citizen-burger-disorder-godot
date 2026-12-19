extends SceneTree
## Visual check of the kitchen monitor (needs a window): a fixed camera looks
## at the screen; two tables get orders, then the DELIVERY tab is opened and
## a truck is ordered; more pictures follow the truck to the restaurant.
## usage: godot --path . --script res://tools/watch_monitor.gd -- <out dir>

var out_dir := ""


func _init() -> void:
	out_dir = OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await physics_frame
	TimeOfDay.instance._elapsed = 4.0 * 60.0
	var monitor: Node3D = game.get_node("Level/!Monitor")
	var computer := monitor.get_node("Computer") as Computer
	var normal := monitor.global_basis.z.normalized()
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.global_position = monitor.global_position + normal * 9.0
	cam.look_at(monitor.global_position)
	cam.current = true
	var seats := get_nodes_in_group("table_seat")
	for s in seats:
		if s.table_number == 1 or (s.table_number == 4 and s.food_order.is_empty()):
			s.food_order.append(BurgerMenu.random_order())
	await create_timer(0.5).timeout
	await _snap("orders")
	computer.press("DELIVERY")
	await create_timer(0.3).timeout
	await _snap("delivery")
	var truck := computer.order_truck(1)
	print("truck ordered: %s, cooldown %.0f s, register $%s" % [truck != null, computer.truck_cooldown(),
		computer.cash_register.money if computer.cash_register else -1.0])
	var spawn: Node3D = game.get_node("Level/!TruckGoalSTOP")
	cam.global_position = spawn.global_position + Vector3(25, 18, 25)
	cam.look_at(spawn.global_position)
	for i in 8:
		await create_timer(1.0).timeout
		print("t=%d truck at %s goal=%s" % [i + 1, truck.root.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(truck) else "gone",
			truck._current_goal.name if is_instance_valid(truck) and truck._current_goal else "-"])
		await _snap("truck_%d" % (i + 1))
	var boxes: Array = []
	for n in game.find_children("box*", "RigidBody3D", true, false):
		if Box.of(n):
			boxes.append(n)
	print("boxes in the truck: %d" % boxes.size())
	for b in boxes:
		print("  box at %s contents=%d" % [b.global_position.snapped(Vector3.ONE * 0.1), Box.of(b).contents])
	if is_instance_valid(truck):
		var r := truck.root
		for m in r.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = m.global_transform * m.get_aabb()
			print("  mesh %s: %s .. %s" % [r.get_path_to(m), bb.position.snapped(Vector3.ONE * 0.1), bb.end.snapped(Vector3.ONE * 0.1)])
		print("  root %s basis x=%s z=%s" % [r.global_position.snapped(Vector3.ONE * 0.1), r.global_basis.x.snapped(Vector3.ONE * 0.01), r.global_basis.z.snapped(Vector3.ONE * 0.01)])
		# Look into the back of the truck (Unity forward is -Z here).
		var back := r.global_basis.z.normalized()
		for side in [["back", back], ["left", r.global_basis.x.normalized()], ["front", -back]]:
			cam.global_position = r.global_position + side[1] * 18.0 + Vector3(0, 9, 0)
			cam.look_at(r.global_position + Vector3(0, 5, 0))
			await create_timer(0.2).timeout
			await _snap("truck_" + side[0])
	quit()


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out_dir + "/monitor_%s.png" % what)
