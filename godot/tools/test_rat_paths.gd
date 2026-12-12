extends SceneTree
## Headless check that rats never stay stuck: 24 rats are sent at once to a
## grid of spots over the kitchen floor (some out of reach, next to walls);
## each must keep moving (or give up and leave) instead of standing still.
## usage: godot --headless --path . --script res://tools/test_rat_paths.gd
func _init():
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	var ft: FloorTrigger = level.get_node("!FloorTrigger/FloorTrigger")
	var area: Area3D = level.get_node("!FloorTrigger")
	var c := area.global_position
	var sx := area.global_basis.get_scale().x * 0.5
	var sz := area.global_basis.get_scale().z * 0.5
	var floor_y: float = level.get_node("Spawn").global_position.y
	var rats: Array[Rat] = []
	var targets := []
	for ix in 6:
		for iz in 4:
			var p := Vector3(c.x - sx + (ix + 0.5) * 2.0 * sx / 6.0, floor_y, c.z - sz + (iz + 0.5) * 2.0 * sz / 4.0)
			targets.append(p)
			rats.append(ft.spawn_rat(p))
	var last := {}
	var still := {}
	var reported := {}
	for step in 30:
		await create_timer(3.0).timeout
		for i in rats.size():
			var r := rats[i]
			if not is_instance_valid(r) or not r.is_physics_processing():
				continue
			var p := r.body.global_position
			if last.has(r) and p.distance_to(last[r]) < 0.5:
				still[r] = still.get(r, 0) + 1
				if still[r] == 3 and not reported.has(r):
					reported[r] = true
					var nxt = r.path_to_follow[0].name + str(r.path_to_follow[0].global_position.snapped(Vector3.ONE*0.1)) if not r.path_to_follow.is_empty() else "-"
					print("STUCK %s at %s target=%s path=%d next=%s stuckcount=%d def=%s" % [r.body.name, p.snapped(Vector3.ONE*0.1), str(targets[i].snapped(Vector3.ONE*0.1)), r.path_to_follow.size(), nxt, r._stuck_count, r.defeated])
			else:
				still[r] = 0
			last[r] = p
	var alive := rats.filter(func(r): return is_instance_valid(r)).size()
	print("%s %d rats, %d still around, %d got stuck" % ["PASS" if reported.is_empty() else "FAIL", rats.size(), alive, reported.size()])
	quit(0 if reported.is_empty() else 1)
