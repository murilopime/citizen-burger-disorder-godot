extends SceneTree
## Headless check of the rats: food left on the kitchen floor brings rats from
## the RATSPAWN, one grabs it and runs off with it; picking a rat up makes it
## drop its loot; a rat dropped in the sink drowns.
## usage: godot --headless --path . --script res://tools/test_rats.gd

var failures := 0
var level: Node3D


func _init() -> void:
	level = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	var ft: FloorTrigger = level.get_node("!FloorTrigger/FloorTrigger")
	check(ft._rat_spawn != null, "rat spawn found")
	var graph := GraphScript.named("!RatGraph")
	check(graph != null and graph.nodes.size() > 100, "rat graph (%d nodes)" % (graph.nodes.size() if graph else 0))

	# A patty falls on the kitchen floor.
	var patty: RigidBody3D = level.get_node("Patty")
	var floor_spot: Vector3 = level.get_node("Spawn").global_position
	patty.global_position = floor_spot
	await wait(2.0)
	var food := Food.of(patty)
	check(food.food_been_on_floor and FloorTrigger.food_on_floor.has(patty), "patty is marked as floor food")
	check(FloorTrigger.current_rats == 0, "no rats yet")

	# Skip the 30 s wait.
	ft._floor_timer_start = ft._now - FloorTrigger.TIME_UNTIL_RATS - 1.0
	await wait(1.0)
	check(FloorTrigger.current_rats > 0, "rats came out (%d)" % FloorTrigger.current_rats)
	var got := await wait_until(func(): return rats().any(func(r): return r.stolen_food == food), 120.0)
	var thief: Rat = null
	for r in rats():
		if r.stolen_food == food:
			thief = r
	check(got, "a rat grabbed the patty")
	if thief:
		# Picking the rat up (and letting it go) makes it drop the patty and
		# give up, as in the original: it keeps the food while held.
		# (The rest of the pack is sent away, or one of them may have the
		# patty again before the check.)
		for r in rats():
			if r != thief:
				r.give_up()
		thief.body.set_meta("held_by", true)
		await wait(0.5)
		thief.body.remove_meta("held_by")
		await wait(0.5)
		check(thief.stolen_food == null and food.held_by_rat == null, "a rat let go by the player drops the patty")
		check(not patty.freeze and patty.collision_layer != 0, "the patty is a normal object again")
		check(thief.defeated, "the rat gives up after being grabbed")

	# A rat dropped in the sink drowns.
	var before := FloorTrigger.current_rats
	var rat := ft.spawn_rat(floor_spot)
	await physics_frame
	var water: Area3D = level.get_node("Sink/Cube")
	rat.body.global_position = water.global_position
	await wait(1.0)
	check(rat.drowned, "a rat in the sink drowns")
	check(FloorTrigger.current_rats == before, "a drowned rat no longer counts (%d -> %d)" % [before, FloorTrigger.current_rats])

	# A rat let go over a bun lands on it and becomes part of the burger.
	var bun: RigidBody3D = level.get_node("bun-bottom")
	var stack := BurgerStacking.of(bun)
	var rats_before := FloorTrigger.current_rats
	var burger_rat := ft.spawn_rat(floor_spot)
	await physics_frame
	burger_rat.body.set_meta("held_by", true)
	burger_rat.body.set_meta("last_held_by", true)
	await physics_frame
	burger_rat.body.global_position = bun.global_position + Vector3.UP * 1.0
	burger_rat.body.linear_velocity = Vector3.ZERO
	burger_rat.body.remove_meta("held_by")
	await wait(2.0)
	check(stack.food_on_burger.has(Food.of(burger_rat.body)), "a rat dropped on a bun is stacked on the burger")
	check(not burger_rat.is_physics_processing(), "the stacked rat stops moving")
	check(FloorTrigger.current_rats == rats_before, "a stacked rat no longer counts (%d -> %d)" % [rats_before, FloorTrigger.current_rats])

	# Floor food later put up on a counter: a rat sent there must not stay
	# pushing against the counter.
	var high: RigidBody3D = level.get_node("Patty_3")
	var counter_obj: Node3D = level.get_node("FireExtinguisher")
	high.freeze = true
	high.global_position = counter_obj.global_position + Vector3(0.8, 0.5, 0)
	Food.of(high).food_been_on_floor = true
	var below := Vector3(high.global_position.x, floor_spot.y, high.global_position.z)
	var climber := ft.spawn_rat(below)
	var moved_on := await wait_until(func(): return not is_instance_valid(climber) \
			or (climber.target_location == null and climber._target_food == null), 90.0)
	check(moved_on, "a rat gives up on food it cannot reach (on a counter)")

	# Rats with loot leave the level and take it with them.
	var patty2: RigidBody3D = level.get_node("Patty_2")
	patty2.global_position = floor_spot + Vector3(1, 0, 1)
	await wait(2.0)
	var runner := ft.spawn_rat(patty2.global_position)
	var gone := await wait_until(func(): return not is_instance_valid(runner) or not is_instance_valid(patty2), 400.0)
	check(gone and not is_instance_valid(patty2), "a rat ran off with the food and both are gone")
	print("RESULT failures=%d" % failures)
	quit(failures)


func rats() -> Array[Rat]:
	var out: Array[Rat] = []
	for b in get_root().find_children("*", "RigidBody3D", true, false):
		var r := Rat.of(b)
		if r and not r.drowned:
			out.append(r)
	return out


func wait(game_seconds: float) -> void:
	await create_timer(game_seconds).timeout


func wait_until(cond: Callable, game_seconds: float) -> bool:
	var t := 0.0
	while t < game_seconds:
		if cond.call():
			return true
		await physics_frame
		t += Engine.time_scale / float(Engine.physics_ticks_per_second)
	return cond.call()


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
