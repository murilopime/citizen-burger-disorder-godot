extends SceneTree
## Headless check of the serving loop: build a burger (bun + patty + top bun),
## serve it on a plate, wash the plate in the sink, drop a tip on the register.
## usage: godot --headless --path . --script res://tools/test_burger.gd

var level: Node3D
var failures := 0


func _init() -> void:
	level = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	Engine.time_scale = 4.0

	var bun: RigidBody3D = level.get_node("bun-bottom")
	var patty: RigidBody3D = level.get_node("Patty")
	var top: RigidBody3D = level.get_node("bun-top")
	var plate: RigidBody3D = level.get_node("Plate")
	var stack := BurgerStacking.of(bun)
	check(stack != null, "bun-bottom has BurgerStacking")

	# Patty dropped on the bun by a player.
	await drop_on(patty, bun.global_position + Vector3.UP * 1.0)
	check(stack.food_on_burger.size() == 1, "patty stacked (stack=%d)" % stack.food_on_burger.size())
	check(patty.get_parent() != level, "patty is now part of the burger")
	check(patty.is_visible_in_tree(), "stacked patty is still visible")

	# Top bun closes it.
	await drop_on(top, bun.global_position + Vector3.UP * 1.5)
	check(stack.complete, "burger complete after top bun (stack=%d)" % stack.food_on_burger.size())

	# Serve: put the whole burger on a plate.
	var p := Plate.of(plate)
	check(p != null, "Plate has Plate component")
	print("plate material: ", p._material, " mesh: ", plate.get_node_or_null("Mesh"))
	# Plates sit in stacks on the counter: take this one to a free spot first.
	plate.global_transform = Transform3D(Basis(), level.get_node("Spawn").global_position + Vector3(0, -2, 0))
	await wait(1.5)
	print("plate at ", plate.global_position, " bun at ", bun.global_position)
	await drop_on(bun, plate.global_position + Vector3.UP * 1.0)
	check(p.food_on_plate.size() == 1, "burger served on plate")
	check(is_equal_approx(p.get_dirt(), Plate.DIRTY_AFTER_SERVING), "plate got dirty (%.2f)" % p.get_dirt())

	# Wash: the plate in the sink water loses dirt.
	var water: Area3D = level.get_node("Sink/Cube")
	plate.freeze = true
	plate.global_position = water.global_position
	var before := p.get_dirt()
	await wait(3.0)
	check(p.get_dirt() < before, "sink washes the plate (%.2f -> %.2f)" % [before, p.get_dirt()])

	# Tip on the register.
	var tip: RigidBody3D = level.get_node("Tip")
	var register_area: Area3D = level.get_node("!Register/RegisterTrigger")
	var display: Label3D = level.get_node("!Register/Display")
	await drop_on(tip, register_area.global_position)
	check(not is_instance_valid(tip) or tip.is_queued_for_deletion(), "tip consumed by the register")
	check(display.text == "$102", "register shows $102 (got %s)" % display.text)

	print("RESULT failures=%d" % failures)
	quit(failures)


func drop_on(body: RigidBody3D, pos: Vector3) -> void:
	body.set_meta("last_held_by", true)
	body.global_transform = Transform3D(Basis(), pos)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	await wait(1.5)


func wait(game_seconds: float) -> void:
	await create_timer(game_seconds).timeout


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
