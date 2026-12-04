extends SceneTree
## Headless crowd check: lots of people spawned at once at every spawner, half
## heading into the restaurant and half walking across town. Fails if anybody
## who should be walking stays put for a long time.
## usage: godot --headless --path . --script res://tools/test_crowd.gd

const SAMPLE_EVERY := 6.0  ## game seconds
const STUCK_SAMPLES := 3  ## this many samples in a row without moving = stuck
const DURATION := 120.0

var level: Node3D


func _init() -> void:
	level = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	SpawnNPC.reset()
	var npcs: Array[NPC] = []
	for s in level.find_children("SpawnNPC", "Node", true, false):
		for i in 4:
			npcs.append((s as SpawnNPC).spawn_npc(NPC.Wants.TO_ENTER if i < 2 else NPC.Wants.TO_EXIT_SCENE, 2 if i < 2 else 1))
	print("spawned %d" % npcs.size())

	var last := {}
	var still := {}
	var worst := 0
	var t := 0.0
	while t < DURATION:
		await create_timer(SAMPLE_EVERY).timeout
		t += SAMPLE_EVERY
		var walking := 0
		for n in npcs:
			if not is_instance_valid(n) or not is_instance_valid(n.body):
				continue
			var w := n.currently_wants
			if w != NPC.Wants.TO_ENTER and w != NPC.Wants.TO_EXIT_SCENE:
				still.erase(n)
				continue
			walking += 1
			var p := n.body.global_position
			if last.has(n) and p.distance_to(last[n]) < 1.0:
				still[n] = still.get(n, 0) + 1
				worst = maxi(worst, still[n])
				if still[n] == STUCK_SAMPLES:
					print("  stuck: %s at %s wants=%s path=%d ghost=%s next=%s" % [n.body.name, p.snapped(Vector3.ONE * 0.1), NPC.Wants.keys()[w], n.path_to_follow.size(), n._ghost_until >= 0.0, n.path_to_follow[0].global_position.snapped(Vector3.ONE * 0.1) if not n.path_to_follow.is_empty() else null])
			else:
				still.erase(n)
			last[n] = p
		var alive := npcs.filter(func(n): return is_instance_valid(n)).size()
		print("t=%3.0f alive=%d walking=%d" % [t, alive, walking])
	var ok := worst < STUCK_SAMPLES
	print(("PASS" if ok else "FAIL") + " nobody stuck for %ds (worst %d samples)" % [STUCK_SAMPLES * SAMPLE_EVERY, worst])
	quit(0 if ok else 1)
