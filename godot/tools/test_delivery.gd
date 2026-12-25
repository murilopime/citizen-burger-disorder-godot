extends SceneTree
## Headless check of phase 5 deliveries:
##  1. the kitchen monitor shows the tables' orders;
##  2. a ray at a screen button finds that button (how a hand presses it);
##  3. ordering from a supplier costs $20 and sends a truck; a second order
##     within a minute is refused;
##  4. the truck reaches the stop and leaves boxes of that supplier;
##  5. touching a box with the hand opens it: the right ingredients pop out;
##  6. after 30 s the truck takes the boxes nobody took and drives away.
## usage: godot --headless --path . --script res://tools/test_delivery.gd

var failures := 0


func _init() -> void:
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var monitor: Node3D = game.get_node("Level/!Monitor")
	var computer := monitor.get_node("Computer") as Computer
	_check(computer != null and computer.cash_register != null, "monitor and register found")

	# 1. Orders on the screen.
	var seat: Table
	for s in get_nodes_in_group("table_seat"):
		if s.table_number == 2:
			seat = s
			break
	seat.food_order.append("Boss")
	await physics_frame
	var slot: TextureRect = computer._table_slots[1][0]
	_check(slot.texture != null, "table 2's order picture is on the screen")
	seat.food_order.clear()
	await physics_frame
	_check(slot.texture == null, "the picture goes when the order is cleared")

	# 2. Pointing at a button.
	var btn: Control = computer._buttons["DELIVERY"]
	var centre := btn.get_global_rect().get_center()
	var local := Vector3(centre.x / Computer.RES.x - 0.5, 0.5 - centre.y / Computer.RES.y, 0.51)
	var world: Vector3 = (computer._screen.get_parent() as Node3D).global_transform * local
	var normal := monitor.global_basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(world + normal * 3.0, world - normal * 1.0)
	var hit := monitor.get_world_3d().direct_space_state.intersect_ray(q)
	_check(not hit.is_empty() and hit.collider == computer._screen_body, "a ray hits the screen")
	_check(not hit.is_empty() and computer.button_at(computer.screen_pixel(hit.position)) == "DELIVERY",
		"the screen point is the DELIVERY button")
	computer.press("DELIVERY")
	_check(computer._delivery_view.visible and not computer._orders_view.visible, "DELIVERY tab opens")

	# 3. Ordering a truck.
	var money_before := computer.cash_register.money
	computer.press("Green Grace")
	await physics_frame
	_check(TruckDriving.trucks.size() == 1, "a truck was sent")
	_check(is_equal_approx(computer.cash_register.money, money_before - 20.0), "the order cost $20")
	computer.press("Patt Paddington")
	await physics_frame
	_check(TruckDriving.trucks.size() == 1 and is_equal_approx(computer.cash_register.money, money_before - 20.0),
		"a second order within a minute is refused")
	var truck: TruckDriving = TruckDriving.trucks[0]
	_check(truck.contents == Box.Contents.GREEN_GRACE, "the truck brings Green Grace")

	# 4. Arriving.
	Engine.time_scale = 4.0
	var t := 0.0
	while not truck.reached_stop and t < 30.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	_check(truck.reached_stop, "the truck reached the stop (%.1f s)" % t)
	await _wait(2.0)
	var boxes: Array[Box] = []
	for n in get_root().find_children("*", "RigidBody3D", true, false):
		var b := Box.of(n)
		if b and n.name.begins_with("box"):
			boxes.append(b)
	print("boxes delivered: %d" % boxes.size())
	_check(boxes.size() >= 1 and boxes.size() <= 8, "1-8 boxes delivered (%d)" % boxes.size())
	var all_green := true
	for b in boxes:
		all_green = all_green and b.contents == Box.Contents.GREEN_GRACE
	_check(all_green, "all boxes are Green Grace")

	# 5. Opening one with the hand.
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var opened := boxes[0]
	var opened_body := opened.body
	var food_before := get_nodes_in_group("food").size()
	player.set_physics_process(false)  # (it would pull in an arm whose key is up)
	player.left_arm.visible = true
	player.left_arm.hand.global_position = opened.body.global_position
	await physics_frame
	await physics_frame
	player.left_arm.visible = false
	player.set_physics_process(true)
	var kinds := {}
	for f in get_nodes_in_group("food"):
		kinds[f.type] = kinds.get(f.type, 0) + 1
	var new_food := get_nodes_in_group("food").size() - food_before
	var gone := not is_instance_valid(opened_body) or opened_body.is_queued_for_deletion()
	print("box opened: %s, %d new food" % [gone, new_food])
	_check(gone, "the box opened")
	_check(new_food >= 8 and new_food <= 14, "Green Grace gives 8-14 ingredients (%d)" % new_food)

	# 6. Leaving.
	var left := boxes.size() - 1
	t = 0.0
	while is_instance_valid(truck) and t < 60.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	_check(not is_instance_valid(truck), "the truck drove away and is gone (%.0f s)" % t)
	var still := 0
	for b in boxes:
		if is_instance_valid(b) and b != opened and is_instance_valid(b.body) and not b.body.is_queued_for_deletion():
			still += 1
	_check(still < left or left == 0, "boxes left in the truck went with it (%d of %d stayed)" % [still, left])

	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
