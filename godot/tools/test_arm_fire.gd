extends SceneTree
## Headless check of the player's arms catching fire:
##  1. an arm held next to a burning box catches fire, and the flame follows it;
##  2. pulled in, the burning arm keeps burning at the player's side;
##  3. dipping the arm in the sink puts it out;
##  4. the fire extinguisher puts out a burning arm.
## usage: godot --headless --path . --script res://tools/test_arm_fire.gd

var failures := 0


func _init() -> void:
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var arm := player.right_arm
	var af := Flamable.of(arm.hand)
	_check(af != null and Flamable.of(player.left_arm.hand) != null, "both arms are flamable")

	# 1. Next to a burning box.
	var box: RigidBody3D = game.get_node("Level/Box")
	box.freeze = true
	box.global_position = player.global_position + player.forward() * 4.0 + Vector3(0, 1, 0)
	Flamable.of(box).fire_ignite()
	player.set_physics_process(false)  # (it would pull in an arm whose key is up)
	arm.visible = true
	arm.global_position = box.global_position + Vector3(0, 0.5, 1.5)
	Engine.time_scale = 4.0
	var t := 0.0
	while not af.is_on_fire and t < 60.0:
		await physics_frame
		arm.global_position = box.global_position + Vector3(0, 0.5, 1.5)
		t += Engine.time_scale / Engine.physics_ticks_per_second
	print("arm caught fire=%s after %.0f s (health %.1f)" % [af.is_on_fire, t, af.current_burn_health])
	_check(af.is_on_fire, "the arm next to the burning box catches fire")
	Flamable.of(box).fire_burn_out()
	box.global_position += Vector3(0, -50, 0)
	await _wait(0.3)
	var flame: Node3D = af.fire_animate.game_object() if is_instance_valid(af.fire_animate) else null
	_check(flame != null and flame.global_position.distance_to(arm.hand.global_position) < 0.3, "the flame is on the hand")

	# 2. Pulled in.
	player.set_physics_process(true)
	arm.visible = false
	await _wait(0.5)
	_check(af.is_on_fire, "the pulled-in arm keeps burning")
	_check(flame != null and flame.global_position.distance_to(player.global_position) < 4.0,
		"the flame stays at the player's side")

	# 3. Into the sink.
	var water: Area3D = game.get_node("Level/Sink/Cube")
	player.set_physics_process(false)
	arm.visible = true
	arm.global_position = water.global_position
	await _wait(0.3)
	_check(not af.is_on_fire, "dipping the arm in the sink puts it out")

	# 4. The extinguisher on the other arm.
	var other := player.left_arm
	var of := Flamable.of(other.hand)
	other.visible = true
	other.global_position = player.global_position + player.forward() * 3.0 + Vector3(0, 1.5, 0)
	of.fire_ignite()
	await _wait(0.2)
	var ext: RigidBody3D = game.get_node("Level/FireExtinguisher")
	ext.freeze = true
	ext.global_position = other.global_position + Vector3(0, 1, 4)
	await physics_frame
	var spray := ext.get_node("_Scaled/FireInputController") as FireInputController
	var hits := spray.spray(spray.spray_origin().direction_to(other.hand.global_position))
	await _wait(0.1)
	_check(hits >= 1 and not of.is_on_fire, "the extinguisher puts out a burning arm")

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
