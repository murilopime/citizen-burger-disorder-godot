extends SceneTree
## Headless check of the restaurant door, with more big groups than tables for
## them and nobody served:
##  1. nobody waits at the door for ever (NPC.DOOR_PATIENCE);
##  2. with the queue full, a pair a table is free for still comes in;
##  3. the count of people waiting stays right;
##  4. passers-by do not take the customers' places (SpawnNPC.MAX_CUSTOMERS).
## Ten times as fast, in steps as small as in the game.
## usage: godot --headless --path . --script res://tools/test_door.gd [-- seed]

const SPEED := 10
const GROUPS := [3, 4, 3, 4, 4, 3]  ## one every 8 s; only one table seats them

var failures := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() > 0 else 1)
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = 60 * SPEED
	Engine.max_physics_steps_per_frame = 100
	var level: Node3D = load(Nav.LEVEL).instantiate()
	get_root().add_child(level)
	await process_frame
	SpawnNPC.reset()
	var spawner: SpawnNPC = level.get_node("NPC_Spawn/SpawnNPC")
	var pair: Array[NPC] = []
	var clock := 0.0
	var sent := 0
	var longest := 0.0
	var fullest := 0
	var wrong := 0
	var seated := {}
	while clock < 330.0:
		await physics_frame
		clock += 1.0 / 60.0
		if sent < GROUPS.size() and clock > sent * 8.0:
			_send(spawner, GROUPS[sent])
			sent += 1
		var at_door := NPC.all.filter(func(n): return n._waited() >= 0.0)
		for n: NPC in at_door:
			longest = maxf(longest, n._waited())
		fullest = maxi(fullest, NPC.npcs_waiting)
		if at_door.size() != NPC.npcs_waiting:
			wrong += 1
		if pair.is_empty() and NPC.npcs_waiting >= NPC.MAX_WAITING \
				and TableGraph.instance.find_unoccupied_table_for_group(2) != -1:
			print("queue full after %d s: %s" % [clock, at_door.map(func(n): return n.desired_group_size)])
			pair = _send(spawner, 2)
			for n in pair:  # just outside the end of the way in, before the others split up
				var door := NPC.entrance_of(level).global_position
				n.body.global_position = Vector3(door.x + 1.5 * pair.find(n), n.body.global_position.y, door.z)
		for n in pair:
			if is_instance_valid(n) and n.target_seat != null:
				seated[n] = true
	_check(fullest >= NPC.MAX_WAITING, "the queue got full (%d people)" % fullest)
	_check(longest < NPC.DOOR_PATIENCE + 1.0, "nobody waited longer than %d s (%.0f)" % [NPC.DOOR_PATIENCE, longest])
	_check(pair.size() == 2 and seated.size() == 2, "a pair that came then got a table")
	_check(NPC.npcs_waiting == 0, "and the door is clear in the end (%d)" % NPC.npcs_waiting)
	_check(wrong == 0, "the count of people waiting is right (%d times wrong)" % wrong)

	for i in 25:
		spawner.spawn_npc(NPC.Wants.TO_EXIT_SCENE, 1)
	_check(NPC.all.size() > 20 and SpawnNPC.customers() < SpawnNPC.MAX_CUSTOMERS,
			"%d people in town, %d of them customers: room for more" % [NPC.all.size(), SpawnNPC.customers()])
	print("RESULT failures=%d" % failures)
	quit(1 if failures else 0)


func _send(spawner: SpawnNPC, size: int) -> Array[NPC]:
	var group: Array[NPC] = []
	for i in size:
		group.append(spawner.spawn_npc(NPC.Wants.TO_ENTER, size))
		group[i].walk_speed = group[0].walk_speed
	return group


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		failures += 1
