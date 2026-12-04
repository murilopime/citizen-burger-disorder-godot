extends SceneTree
## Headless check of a group of two customers: both reach their seats, only
## one is served, and that one still leaves (alone) instead of waiting for the
## other for minutes.
## usage: godot --headless --path . --script res://tools/test_group.gd

var failures := 0


func _init() -> void:
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	SpawnNPC.reset()
	var spawner: SpawnNPC = level.get_node("NPC_Spawn/SpawnNPC")
	var a := spawner.spawn_npc(NPC.Wants.TO_ENTER, 2)
	var b := spawner.spawn_npc(NPC.Wants.TO_ENTER, 2)
	b.walk_speed = a.walk_speed
	var seated := await wait_until(func(): return a.currently_wants == NPC.Wants.TO_EAT and b.currently_wants == NPC.Wants.TO_EAT, 180.0)
	check(seated, "both group members sat down (a=%s b=%s)" % [NPC.Wants.keys()[a.currently_wants], NPC.Wants.keys()[b.currently_wants]])
	if not seated:
		finish()
		return
	# Serve one of them, as Table._serve does.
	var served := a
	var table := served.target_seat.get_table()
	table.clear_order()
	table.npc_at_table = null
	served.target_seat.set_occupied(false)
	served.set_wants(NPC.Wants.TO_LEAVE)
	var left := await wait_until(func(): return served.currently_wants == NPC.Wants.TO_EXIT_SCENE, NPC.GROUP_LEAVE_WAIT + 5.0)
	check(left, "the served one leaves within %d s" % (NPC.GROUP_LEAVE_WAIT + 5.0))
	check(b.currently_wants == NPC.Wants.TO_EAT, "the other one keeps waiting for food")
	check(not served.body.freeze, "the one leaving stood up")
	finish()


func finish() -> void:
	print("RESULT failures=%d" % failures)
	quit(failures)


func wait_until(cond: Callable, game_seconds: float) -> bool:
	var t := 0.0
	while t < game_seconds:
		if cond.call():
			return true
		await physics_frame
		t += Engine.time_scale / float(Engine.physics_ticks_per_second)
	return cond.call()


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
