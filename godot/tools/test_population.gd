extends SceneTree
## Headless count of how many NPCs and rats are around: the town runs with
## its spawners on (as in the game) for a while, sampling how many NPCs are
## alive and how long each one lived; then rat waves are sent at floor food
## and timed until they leave. Run it with and without the navigation mesh to
## compare (`-- graph` uses the original waypoint graphs).
## usage: godot --headless --path . --script res://tools/test_population.gd [-- graph]

const NPC_SECONDS := 600.0
const SAMPLE := 10.0
const RAT_WAVES := 4
const NEAR := 50.0  ## "in view of the restaurant": this close to its door


func _init() -> void:
	Nav.enabled = not OS.get_cmdline_user_args().has("graph")
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 4.0
	SpawnNPC.reset()
	for s in level.find_children("SpawnNPC", "Node", true, false):
		s.process_mode = Node.PROCESS_MODE_INHERIT
	var born := {}  # NPC -> game time
	var lifetimes: Array[float] = []
	var instant := 0  # gone within 3 s of spawning
	var counts: Array[int] = []
	var near: Array[int] = []  # alive within NEAR of the restaurant door
	var entrance := GraphScript.named("!NavigationGraph").entrance.global_position
	var t := 0.0
	var next_sample := 0.0
	while t < NPC_SECONDS:
		await physics_frame
		t += Engine.time_scale / float(Engine.physics_ticks_per_second)
		for n in NPC.all:
			if not born.has(n):
				born[n] = t
		for n in born.keys():
			if not is_instance_valid(n) or not is_instance_valid(n.body) or n.body.is_queued_for_deletion():
				var life: float = t - born[n]
				lifetimes.append(life)
				if life < 3.0:
					instant += 1
				born.erase(n)
		if t >= next_sample:
			next_sample = t + SAMPLE
			counts.append(NPC.all.filter(func(n): return is_instance_valid(n) and is_instance_valid(n.body)).size())
			near.append(NPC.all.filter(func(n): return is_instance_valid(n) and is_instance_valid(n.body) \
					and n.body.global_position.distance_to(entrance) < NEAR).size())
	var avg_count := 0.0
	for c in counts:
		avg_count += c
	avg_count /= maxf(1, counts.size())
	var avg_life := 0.0
	for l in lifetimes:
		avg_life += l
	avg_life /= maxf(1, lifetimes.size())
	var avg_near := 0.0
	for c in near:
		avg_near += c
	avg_near /= maxf(1, near.size())
	print("NPCs near the restaurant: %.1f on average" % avg_near)
	print("NPCs (%s): %d spawned, %d gone, %.1f alive on average (max %d), average life %.0f s, %d gone within 3 s" % [
			"mesh" if Nav.enabled else "graph", born.size() + lifetimes.size(), lifetimes.size(), avg_count, counts.max(), avg_life, instant])

	# Rats: a wave of three at a spot on the kitchen floor, timed until gone.
	for s in level.find_children("SpawnNPC", "Node", true, false):
		s.process_mode = Node.PROCESS_MODE_DISABLED
	var ft: FloorTrigger = level.get_node("!FloorTrigger/FloorTrigger")
	var area: Area3D = level.get_node("!FloorTrigger")
	var floor_y: float = level.get_node("Spawn").global_position.y
	var rat_lives: Array[float] = []
	for w in RAT_WAVES:
		var target := area.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		target.y = floor_y
		var rats: Array[Rat] = []
		for i in 3:
			rats.append(ft.spawn_rat(target))
		var start := t
		while t - start < 120.0 and rats.any(func(r): return is_instance_valid(r) and r.is_physics_processing()):
			await physics_frame
			t += Engine.time_scale / float(Engine.physics_ticks_per_second)
		rat_lives.append(t - start)
	var avg_rat := 0.0
	for l in rat_lives:
		avg_rat += l
	print("rats (%s): %d waves, average %.0f s until the wave is gone" % ["mesh" if Nav.enabled else "graph", RAT_WAVES, avg_rat / maxf(1, rat_lives.size())])
	quit(0)
