extends SceneTree
## Headless check of phase 4 (fire):
##  1. a patty left on the grill gets hot enough to catch fire, and the flame follows it;
##  2. the fire spreads to a box lying next to it;
##  3. the fire extinguisher puts both out;
##  4. a burning box dropped in the sink goes out;
##  5. many fires close together start a big fire, which water puts out.
## usage: godot --headless --path . --script res://tools/test_fire.gd

var failures := 0


func _init() -> void:
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 8.0

	var grill: Area3D = level.get_node("~triggerGrill")
	var patty: RigidBody3D = level.get_node("Patty")
	var box: RigidBody3D = level.get_node("Box")
	var ext: RigidBody3D = level.get_node("FireExtinguisher")
	var sink: Area3D = level.get_node("Sink/Cube")
	var pf := Flamable.of(patty)
	var bf := Flamable.of(box)
	var spray := ext.get_node("_Scaled/FireInputController") as FireInputController
	_check(pf != null and bf != null and spray != null, "patty, box and extinguisher have their components")
	_check(pf.food != null, "patty Flamable found its Food")

	# 1. Patty on the grill until it burns.
	patty.global_position = grill.global_position + Vector3(0, 0.5, 0)
	var t := 0.0
	while not pf.is_on_fire and t < 120.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	print("patty caught fire=%s after %.0f s, temp=%.1f (ignites over %.0f)" % [pf.is_on_fire, t, pf.current_temp, pf.temp_until_ignite])
	_check(pf.is_on_fire, "patty on the grill catches fire")
	_check(is_instance_valid(pf.fire_animate), "a flame was spawned")
	await _wait(0.5)
	var flame: Node3D = pf.fire_animate.game_object()
	var dist := flame.global_position.distance_to(patty.global_position + pf.fire_offset)
	_check(dist < 0.2, "flame follows the patty (%.2f away)" % dist)

	# 2. Spread to a box right next to it.
	box.freeze = true
	box.global_position = patty.global_position + Vector3(1.2, 0, 0)
	t = 0.0
	while not bf.is_on_fire and t < 60.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	print("box caught fire=%s after %.0f s (health %.1f)" % [bf.is_on_fire, t, bf.current_burn_health])
	_check(bf.is_on_fire, "fire spreads to the box next to the patty")

	# 3. Extinguisher pointed at both flames.
	ext.freeze = true
	var target := patty.global_position.lerp(box.global_position, 0.5) + Vector3(0, 0.6, 0)
	ext.global_position = target + Vector3(0, 1.0, 5.0)
	ext.look_at(target)
	await physics_frame
	var hits := spray.spray(spray.spray_origin().direction_to(target))
	await physics_frame
	if hits == 0:
		var block := UnityComponent.linecast(level.get_world_3d(), spray.spray_origin(), target)
		print("spray from %s dir %s blocked by %s" % [spray.spray_origin(), spray.spray_direction(),
			block.get("collider", null)])
		for f in [pf, bf]:
			if is_instance_valid(f.fire_animate):
				var a := f.fire_animate.game_object() as Area3D
				print("flame at %s layer=%d monitorable=%s in_tree=%s" % [a.global_position, a.collision_layer, a.monitorable, a.is_inside_tree()])
	print("extinguisher put out %d flames; patty=%s box=%s" % [hits, pf.is_on_fire, bf.is_on_fire])
	_check(not pf.is_on_fire and not bf.is_on_fire, "extinguisher puts out the patty and the box")

	# 4. A burning box dropped into the sink.
	var box2: RigidBody3D = level.get_node("Box_2")
	var bf2 := Flamable.of(box2)
	bf2.fire_ignite()
	box2.global_position = sink.global_position + Vector3(0, 3, 0)
	box2.linear_velocity = Vector3.ZERO
	t = 0.0
	while bf2.is_on_fire and t < 10.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	_check(not bf2.is_on_fire, "the sink puts out a burning box (%.1f s)" % t)

	# 5. Big fire from many fires together.
	var spot := Vector3(-8, 0, 0)
	var floor_hit := level.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(level.get_node("Spawn").global_position + Vector3(0, 5, 0), level.get_node("Spawn").global_position + Vector3(0, -20, 0)))
	if not floor_hit.is_empty():
		spot = floor_hit.position + Vector3(0, 0.5, 0)
	var burning: Array[Flamable] = []
	for n in ["Box_3", "Plate", "Plate_2", "Tip", "Tip_2"]:
		var b: RigidBody3D = level.get_node(n)
		b.freeze = true
		b.global_position = spot + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		var f := Flamable.of(b)
		f.fire_ignite()
		burning.append(f)
	t = 0.0
	while FireAnimate.all_big_fires.is_empty() and t < 20.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
	print("big fires: %d after %.1f s" % [FireAnimate.all_big_fires.size(), t])
	_check(not FireAnimate.all_big_fires.is_empty(), "five fires together start a big fire")
	if not FireAnimate.all_big_fires.is_empty():
		var big: Node3D = FireAnimate.all_big_fires[0]
		ext.global_position = big.global_position + Vector3(0, 1.5, 5.0)
		ext.look_at(big.global_position)
		await physics_frame
		spray.spray(spray.spray_origin().direction_to(big.global_position))
		await _wait(0.2)
		_check(not is_instance_valid(big) or big.is_queued_for_deletion(), "water puts out the big fire")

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
