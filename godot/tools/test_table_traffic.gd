extends SceneTree
## Headless check that nobody gets caught on the tables: a few rounds of a
## full restaurant (a group of four and three of two) walking in, sitting
## down and walking out again. Every time someone who should be walking
## stays put for STUCK_TIME seconds it is reported (where, doing what); the
## check fails if that happens, or if somebody has not sat down or left in
## time.
## usage: godot --headless --path . --script res://tools/test_table_traffic.gd

const ROUNDS := 3
const STUCK_TIME := 3.0  ## game seconds without moving STUCK_MOVE
const STUCK_MOVE := 0.5
const SEAT_LIMIT := 120.0
const LEAVE_LIMIT := 60.0  ## to get out of the restaurant once standing up
const SAMPLE := 0.5

var level: Node3D
var stuck_events := 0
var _last := {}
var _since := {}
var _reported := {}


func _init() -> void:
	level = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	SpawnNPC.reset()
	var spawners := level.find_children("SpawnNPC", "Node", true, false)
	var entrance := GraphScript.named("!NavigationGraph").entrance.global_position
	var failures := 0
	for round in ROUNDS:
		var npcs: Array[NPC] = []
		var k := round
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
		var t := await _run(npcs, SEAT_LIMIT, func(): return npcs.all(func(n): return n.currently_wants == NPC.Wants.TO_EAT))
		var seated := npcs.filter(func(n): return n.currently_wants == NPC.Wants.TO_EAT).size()
		print("round %d: %d/%d seated after %.0f s" % [round + 1, seated, npcs.size(), t])
		if seated < npcs.size():
			failures += 1
		# Everybody gets up and leaves.
		for n in npcs:
			if n.currently_wants == NPC.Wants.TO_EAT:
				n._head_out()
		var inside := func(n: NPC) -> bool:
			return is_instance_valid(n) and is_instance_valid(n.body) \
					and n.body.global_position.distance_to(entrance) < 40.0
		t = await _run(npcs, LEAVE_LIMIT, func(): return not npcs.any(inside))
		var left := npcs.filter(func(n): return not inside.call(n)).size()
		print("round %d: %d/%d out of the restaurant after %.0f s" % [round + 1, left, npcs.size(), t])
		if left < npcs.size():
			failures += 1
			for n in npcs:
				if inside.call(n):
					print("    still inside: %s %s at %s path=%d" % [n.body.name, NPC.Wants.keys()[n.currently_wants],
							n.body.global_position.snapped(Vector3.ONE * 0.1), n.path_to_follow.size()])
		for n in npcs:  # clear the street for the next round
			if is_instance_valid(n) and is_instance_valid(n.body):
				n.body.queue_free()
		SpawnNPC.reset()
		await physics_frame
	if stuck_events > 0:
		failures += 1
	print("%d stuck events" % stuck_events)
	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


## Steps the game until `done` or `limit` game seconds, watching for people
## stuck on the way. Returns the game time it took.
func _run(npcs: Array[NPC], limit: float, done: Callable) -> float:
	var t := 0.0
	var next_sample := 0.0
	while t < limit and not done.call():
		await physics_frame
		t += Engine.time_scale / float(Engine.physics_ticks_per_second)
		if t < next_sample:
			continue
		next_sample = t + SAMPLE
		for n in npcs:
			if not is_instance_valid(n) or not is_instance_valid(n.body):
				continue
			var w := n.currently_wants
			if w != NPC.Wants.TO_GET_TO_SEAT and w != NPC.Wants.TO_EXIT_SCENE and w != NPC.Wants.TO_ENTER:
				_last.erase(n)
				continue
			var p := n.body.global_position
			if not _last.has(n) or p.distance_to(_last[n]) > STUCK_MOVE:
				_last[n] = p
				_since[n] = t
				_reported.erase(n)
			elif t - _since[n] > STUCK_TIME and not _reported.has(n):
				_reported[n] = true
				stuck_events += 1
				var wp = n.path_to_follow[0].snapped(Vector3.ONE * 0.1) if not n.path_to_follow.is_empty() else null
				var touching := []
				var st := PhysicsServer3D.body_get_direct_state(n.body.get_rid())
				for ci in st.get_contact_count():
					var o: Object = st.get_contact_collider_object(ci)
					if o is Node and not touching.has(o.name):
						touching.append(o.name)
				print("  STUCK %s %s at %s next=%s path=%d seat=%s touching=%s" % [n.body.name, NPC.Wants.keys()[w],
						p.snapped(Vector3.ONE * 0.1), wp, n.path_to_follow.size(),
						n.target_seat.seat_position().snapped(Vector3.ONE * 0.1) if n.target_seat else null, touching])
	return t
