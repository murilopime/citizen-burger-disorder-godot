extends SceneTree
## Headless checks of what brings rats: food put on the kitchen floor and
## taken away again in different ways. Every scenario runs in a fresh level.
## usage: godot --headless --path . --script res://tools/test_rat_floor.gd [-- scenario ...]

const ALL := ["removed", "held", "held_low", "stacked", "destroyed", "on_off", "taken_late", "one_patty", "three", "bun", "burger", "in_counter", "unreachable", "let_go_counter", "let_go_grill"]
const HIGH := Vector3(-9.0, 5.0, 11.0)  ## over the kitchen counter

var failures := 0
var level: Node3D
var ft: FloorTrigger
var floor_spot: Vector3
var seen := {}  ## instance id of every rat so far
var idle := 0.0  ## rat-seconds in the restaurant with no food on the floor


func _init() -> void:
	var names: Array = Array(OS.get_cmdline_user_args())
	if names.is_empty():
		names = ALL
	Engine.time_scale = 4.0
	for n: String in names:
		level = load("res://assets/testArea01.tscn").instantiate()
		get_root().add_child(level)
		await process_frame
		await physics_frame
		ft = level.get_node("!FloorTrigger/FloorTrigger")
		# (Just over the floor: from any higher, at 4 times the speed, the thin
		# buns fall into it.)
		floor_spot = level.get_node("Spawn").global_position
		floor_spot.y = 1.2
		seen.clear()
		idle = 0.0
		await run(3.0)
		print("== %s" % n)
		await call("_" + n)
		level.free()
		for c in get_root().get_children():
			if c is RigidBody3D or c is Area3D:
				c.free()
		await process_frame
	print("RESULT failures=%d" % failures)
	quit(failures)


func _removed() -> void:
	var p := put("Patty")
	await run(20.0)
	check(on_floor(p), "food on the floor is noticed")
	p.global_position = HIGH
	await run(50.0)
	none_came("put back on the counter after 20 s")


func _held() -> void:
	var p := put("Patty")
	await run(20.0)
	p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	p.freeze = true
	p.set_meta("held_by", true)
	p.global_position = floor_spot + Vector3.UP * 4.0
	await run(50.0)
	none_came("picked up and held")


func _held_low() -> void:
	var p := put("Patty")
	p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	p.freeze = true
	p.set_meta("held_by", true)
	p.global_position = Vector3(floor_spot.x, 0.8, floor_spot.z)
	await run(50.0)
	check(seen.is_empty(), "held just over the floor: no rats (%d came)" % seen.size())


func _stacked() -> void:
	var p := put("Patty")
	var bun: RigidBody3D = level.get_node("bun-bottom")
	await run(20.0)
	p.set_meta("last_held_by", true)
	p.global_position = bun.global_position + Vector3.UP * 0.6
	p.linear_velocity = Vector3.ZERO
	await run(50.0)
	check(Food.of(p).in_food, "the patty is on the burger")
	none_came("put on a burger")


func _destroyed() -> void:
	var p := put("Patty")
	await run(20.0)
	p.queue_free()
	await run(50.0)
	none_came("destroyed")


func _on_off() -> void:
	var p := put("Patty")
	for i in 6:
		await run(12.0)
		p.global_position = HIGH
		await run(3.0)
		p.global_position = floor_spot
	p.global_position = HIGH
	await run(20.0)
	none_came("dropped 6 times for 12 s")


func _taken_late() -> void:
	var p := put("Patty")
	await run_until(func(): return not rats().is_empty(), 45.0)
	check(not rats().is_empty(), "rats set out for food left lying")
	await run(2.0)
	p.global_position = HIGH
	idle = 0.0
	await run(5.0)
	var closest := INF
	var t := 0.0
	while t < 60.0:
		await run(0.25)
		t += 0.25
		for r in rats():
			closest = minf(closest, UnityComponent.flat_distance(r.body.global_position, floor_spot))
	print("  rats=%d, idle rat-seconds in the restaurant=%.0f, closest to the spot=%.0f" % [seen.size(), idle, closest])
	check(rats().is_empty(), "food taken away under way: the rats are gone a minute later")
	check(closest > 8.0, "they turn back instead of coming to the empty spot")


func _one_patty() -> void:
	put("Patty")
	await run(150.0)
	print("  rats=%d, idle rat-seconds in the restaurant=%.0f, floor=%s" % [seen.size(), idle, floor_names()])
	check(seen.size() == 1, "one patty brings one rat")


func _three() -> void:
	put("Patty")
	put("Patty_2", Vector3(2, 0, 0))
	put("Patty_3", Vector3(-2, 0, 1))
	await run(150.0)
	print("  rats=%d, idle rat-seconds in the restaurant=%.0f, floor=%s" % [seen.size(), idle, floor_names()])
	check(seen.size() == 3, "three patties bring three rats")
	check(FloorTrigger.food_on_floor.is_empty(), "and all three are taken")


func _bun() -> void:
	put("bun-bottom")
	await run(150.0)
	print("  rats=%d, idle rat-seconds in the restaurant=%.0f, floor=%s" % [seen.size(), idle, floor_names()])
	check(FloorTrigger.food_on_floor.is_empty(), "a bottom bun on the floor gets taken")
	check(seen.size() == 1, "by one rat")


func _burger() -> void:
	var bun: RigidBody3D = put("bun-bottom")
	var p: RigidBody3D = level.get_node("Patty")
	await run(2.0)
	p.set_meta("last_held_by", true)
	p.global_position = bun.global_position + Vector3.UP * 0.6
	await run(150.0)
	print("  rats=%d, idle rat-seconds in the restaurant=%.0f, floor=%s" % [seen.size(), idle, floor_names()])
	check(FloorTrigger.food_on_floor.is_empty() and seen.size() == 1, "a burger on the floor is taken by one rat")


func _in_counter() -> void:
	var p := put("Patty")
	p.global_position = Vector3(-9.0, 1.3, 11.0)
	await run(60.0)
	check(on_floor(p), "(the patty is stuck inside the counter, at floor height)")
	check(seen.is_empty(), "food stuck inside a counter calls no rats (%d came)" % seen.size())


## Boxed in: a rat comes, cannot get at it, and no other for a good while.
func _unreachable() -> void:
	put("Patty")
	for i in 4:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(12, 4, 0.5)
		wall.add_child(shape)
		level.add_child(wall)
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		wall.global_transform = Transform3D(turn, Vector3(floor_spot.x, 2, floor_spot.z) + turn * Vector3(0, 0, 5.5))
	await run(110.0)
	print("  rats=%d" % seen.size())
	check(seen.size() == 1, "food out of reach does not bring rat after rat")


## The player lets go of food while the hand is inside a counter or grill.
func _let_go_counter() -> void:
	await _let_go(Vector3(-9, 3.7, 7.5))


func _let_go_grill() -> void:
	await _let_go(Vector3(-23, 3.7, 2.5))


func _let_go(at: Vector3) -> void:
	Engine.time_scale = 1.0  # (as in the game: sped up, thin buns fall through things)
	var player: Player = load("res://scenes/player/player.tscn").instantiate()
	level.add_child(player)
	await run(1.0)
	var foods := {}
	for n: String in ["Patty", "bun-bottom", "bun-top"]:
		foods[n] = level.get_node(n)
	var stuck := 0
	var tries := 0
	var towards := PI if at.z > 5.0 else 0.0  # facing the counter, or the grill
	for pitch: float in [-80.0, -65.0, -50.0, -35.0, -20.0]:
		for n: String in foods:
			var b: RigidBody3D = foods[n].duplicate()
			b.position = Vector3(0, 30, 0)
			level.add_child(b)
			player.global_position = at
			player.velocity = Vector3.ZERO
			player.rotation.y = towards
			player.pitch = pitch
			player.head.rotation.x = deg_to_rad(pitch)
			Input.action_press("right_hand")
			await run(0.2)
			player.right_arm.grab(b)
			Input.action_press("grab_right")
			await run(0.6)
			Input.action_release("grab_right")
			await run(0.2)
			Input.action_release("right_hand")
			await run(1.2)
			tries += 1
			if UnityComponent.inside_solid(level.get_world_3d(), b.global_position + Vector3.UP * 0.1):
				stuck += 1
				print("  stuck: %s let go at pitch %d from %s ended at %s" % [n, pitch, at, b.global_position.snapped(Vector3.ONE * 0.1)])
			b.queue_free()
	check(stuck == 0, "food let go into a counter does not stay inside (%d of %d)" % [stuck, tries])
	Engine.time_scale = 4.0


# ------------------------------------------------------------------ help ----

func put(what: String, offset := Vector3.ZERO) -> RigidBody3D:
	var b: RigidBody3D = level.get_node(what)
	b.global_position = floor_spot + offset
	b.linear_velocity = Vector3.ZERO
	return b


func on_floor(b: Node3D) -> bool:
	return FloorTrigger.food_on_floor.has(b)


func floor_names() -> Array:
	return FloorTrigger.food_on_floor.filter(func(b): return is_instance_valid(b)).map(func(b): return b.name)


func none_came(what: String) -> void:
	check(seen.is_empty() and FloorTrigger.food_on_floor.is_empty(),
			"%s: no rats (%d came, floor=%s)" % [what, seen.size(), floor_names()])


func rats() -> Array[Rat]:
	var out: Array[Rat] = []
	for b in get_root().find_children("*", "RigidBody3D", true, false):
		var r := Rat.of(b)
		if r and r._in_play:
			out.append(r)
	return out


func run(game_seconds: float) -> void:
	await run_until(func(): return false, game_seconds)


func run_until(cond: Callable, game_seconds: float) -> void:
	var t := 0.0
	var step := Engine.time_scale / float(Engine.physics_ticks_per_second)
	var area: AABB = ft._area.global_transform * AABB(Vector3.ONE * -0.5, Vector3.ONE)
	while t < game_seconds and not cond.call():
		await physics_frame
		t += step
		if FloorTrigger.current_rats == 0:
			continue
		for r in rats():
			seen[r.get_instance_id()] = true
			var at := r.body.global_position
			if r.stolen_food == null and floor_names().is_empty() \
					and area.has_point(Vector3(at.x, area.get_center().y, at.z)):
				idle += step


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
