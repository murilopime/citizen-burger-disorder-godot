extends SceneTree
## Headless check that routes never go through walls: random routes on the
## NPC and rat navigation meshes (across town and into the restaurant and the
## kitchen), each leg checked with rays at knee and chest height against the
## static walls (front walls and windows included).
## usage: godot --headless --path . --script res://tools/test_nav_walls.gd

const ROUTES := 150
## Points routes start and end at: the restaurant, the kitchen and the streets.
const SPOTS := [Vector3(-5, 3.6, -45), Vector3(-25, 3.6, -40), Vector3(10, 3.6, -40),
		Vector3(-40, 3.6, -20), Vector3(-10, 3.6, -15), Vector3(0, 3.6, -70)]


func _init() -> void:
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	while not (Nav.available(Nav.Kind.NPC) and Nav.available(Nav.Kind.RAT)):
		await physics_frame
	var space := level.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var failures := 0
	for kind in [Nav.Kind.NPC, Nav.Kind.RAT]:
		var feet: float = Nav.FEET[kind]
		var bad := 0
		for i in ROUTES:
			var a := _random_point(rng, kind, i)
			var b := _random_point(rng, kind, i + 1)
			var route := Nav.path(kind, a, b)
			var from := Nav.closest_point(kind, a)
			for p in route:
				# Above what the body can step up (curbs), and at chest height.
				for h in [float(Nav.MAX_CLIMB[kind]) + 0.15, 2.0]:
					if h > 2.0 * feet:
						continue
					var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * (h - feet), p + Vector3.UP * (h - feet), Nav.BLOCKING_MASK)
					var hit := space.intersect_ray(q)
					if not hit.is_empty() and hit.collider is StaticBody3D:
						bad += 1
						if bad <= 5:
							print("  %s leg %s -> %s goes through %s" % [Nav.Kind.keys()[kind], from.snapped(Vector3.ONE * 0.1),
									p.snapped(Vector3.ONE * 0.1), level.get_path_to(hit.collider)])
						break
				from = p
		print("%s %s: %d routes, %d legs through walls" % ["PASS" if bad == 0 else "FAIL", Nav.Kind.keys()[kind], ROUTES, bad])
		failures += 1 if bad > 0 else 0
	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


## Half the routes start or end near a fixed spot (restaurant, kitchen,
## street), the rest anywhere in the play area.
func _random_point(rng: RandomNumberGenerator, kind: Nav.Kind, i: int) -> Vector3:
	var p: Vector3
	if i % 2 == 0:
		p = SPOTS[rng.randi() % SPOTS.size()] + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8))
	else:
		var box := Nav.PLAY_AREA
		p = Vector3(rng.randf_range(box.position.x, box.end.x), 3.6, rng.randf_range(box.position.z, box.end.z))
	return Nav.closest_point(kind, p)
