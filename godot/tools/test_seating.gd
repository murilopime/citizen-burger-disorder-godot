extends SceneTree
## Headless check that a full restaurant seats everybody: one group of four
## and three groups of two (all 10 seats) walk in together; every one of them
## must reach a seat instead of getting stuck on tables, benches or people.
## usage: godot --headless --path . --script res://tools/test_seating.gd

const LIMIT := 300.0  ## game seconds
const MAX_SIT_DISTANCE := 3.0  ## sitting down from further off is a jump


func _init() -> void:
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	SpawnNPC.reset()
	var spawners := level.find_children("SpawnNPC", "Node", true, false)
	var npcs: Array[NPC] = []
	var k := 0
	for size in [4, 2, 2, 2]:
		var s: SpawnNPC = spawners[k % spawners.size()]
		k += 1
		var pace := 0.0
		for i in size:
			var n := s.spawn_npc(NPC.Wants.TO_ENTER, size)
			if pace == 0.0:
				pace = n.walk_speed
			n.walk_speed = pace
			npcs.append(n)
	var t := 0.0
	var report := 0.0
	while t < LIMIT:
		if npcs.all(func(n): return n.currently_wants == NPC.Wants.TO_EAT):
			break
		await physics_frame
		var dt := Engine.time_scale / float(Engine.physics_ticks_per_second)
		t += dt
		report += dt
		if report > 30.0:
			report = 0.0
			var counts := {}
			for n in npcs:
				var w: String = NPC.Wants.keys()[n.currently_wants]
				counts[w] = counts.get(w, 0) + 1
			print("t=%3.0f %s" % [t, counts])
	var seated := npcs.filter(func(n): return n.currently_wants == NPC.Wants.TO_EAT).size()
	for n in npcs:
		if n.currently_wants != NPC.Wants.TO_EAT:
			var seat_info := ""
			if n.target_seat:
				seat_info = " seat %s d=%.1f" % [n.target_seat.seat_position().snapped(Vector3.ONE * 0.1), UnityComponent.flat_distance(n.body.global_position, n.target_seat.seat_position())]
			print("  not seated: %s %s at %s%s" % [n.body.name, NPC.Wants.keys()[n.currently_wants], n.body.global_position.snapped(Vector3.ONE * 0.1), seat_info])
			print("    vel=%s ghost=%s stuckcount=%d path=%d layer=%d mask=%d" % [n.body.linear_velocity.snapped(Vector3.ONE * 0.01), n._ghost_until >= 0.0, n._seat_stuck_count, n.path_to_follow.size(), n.body.collision_layer, n.body.collision_mask])
			for o in npcs:
				if o != n and o.body.global_position.distance_to(n.body.global_position) < 8.0:
					print("    near: %s %s at %s frozen=%s layer=%d" % [o.body.name, NPC.Wants.keys()[o.currently_wants], o.body.global_position.snapped(Vector3.ONE * 0.1), o.body.freeze, o.body.collision_layer])
	# Everybody walked up to the seat (no jump from across the room, as used to
	# happen on the way to TableNode_6).
	var jumps := 0
	for n in npcs:
		if n.currently_wants == NPC.Wants.TO_EAT:
			var d := UnityComponent.flat_distance(n._stand_position, n.target_seat.seat_position())
			if d > MAX_SIT_DISTANCE:
				jumps += 1
				print("  jumped %.1f units to %s" % [d, n.target_seat.game_object().name])
	print("%d jumped to the seat" % jumps)
	var ok := seated == npcs.size() and jumps == 0
	print(("PASS" if ok else "FAIL") + " %d/%d seated after %.0f s" % [seated, npcs.size(), t])
	quit(0 if ok else 1)
