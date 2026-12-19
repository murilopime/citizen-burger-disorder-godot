extends SceneTree
## Headless check of a customer's visit: walk from a spawner to the
## restaurant, sit, order, get served a burger on a plate, tip and leave.
## usage: godot --headless --path . --script res://tools/test_npc.gd

var level: Node3D
var failures := 0


func _init() -> void:
	level = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	await physics_frame
	Engine.time_scale = 3.0
	SpawnNPC.reset()

	var graph := GraphScript.named("!NavigationGraph")
	check(graph != null and graph.entrance != null, "navigation graph with an entrance")
	graph._ensure_edges()
	var lonely := 0
	for e in graph.edges:
		if e.is_empty():
			lonely += 1
	print("graph: %d nodes, %d without edges" % [graph.nodes.size(), lonely])
	var spawner: SpawnNPC = level.get_node("NPC_Spawn/SpawnNPC")
	var start := graph.closest_node(spawner.game_object().global_position)
	var to_door := graph.find_path(start, graph.closest_node(graph.entrance.global_position))
	check(not to_door.is_empty(), "path from the spawner to the entrance (%d nodes)" % to_door.size())

	var npc := spawner.spawn_npc(NPC.Wants.TO_ENTER, 1)
	check(npc != null, "customer spawned")
	var ok := await wait_until(func(): return npc.currently_wants == NPC.Wants.TO_EAT, 150.0, npc)
	check(ok, "customer reached a seat and is waiting for food")
	if not ok:
		finish()
		return
	var table := npc.target_seat.get_table()
	check(table.food_order.size() == 1, "table %d has an order: %s" % [table.table_number, table.food_order])

	# Make the ordered burger exactly, stacked on a bun, served on a plate.
	var order: String = table.food_order[0]
	var plate: RigidBody3D = level.get_node("Plate")
	var bun: RigidBody3D = level.get_node("bun-bottom")
	var p := Plate.of(plate)
	plate.freeze = true
	plate.global_position = level.get_node("Spawn").global_position + Vector3(0, -2, 0)
	var stack := BurgerStacking.of(bun)
	for t in BurgerMenu.RECIPES[order]:
		var f := make_food(t)
		if f:
			stack._add(f)
	check(BurgerMenu.matches(order, Food.of(bun)), "burger matches the %s recipe (%d items)" % [order, stack.food_on_burger.size()])
	stack.complete = true
	p._serve(bun)
	check(p.food_on_plate.size() == 1, "burger on the plate")

	# Put the plate down on the customer's table mat.
	var tips_before := count_tips()
	plate.global_position = table.game_object().global_position + Vector3.UP * 0.5
	plate.freeze = false
	ok = await wait_until(func(): return table.food_order.is_empty(), 5.0, npc)
	check(ok, "customer ate the burger")
	await wait(1.0)
	check(count_tips() > tips_before, "customer left tips (%d)" % (count_tips() - tips_before))
	check(not is_instance_valid(bun), "burger is gone")
	check(is_equal_approx(p.get_dirt(), 1.0), "plate is dirty after the meal")
	ok = await wait_until(func(): return not is_instance_valid(npc), 150.0, npc)
	check(ok, "customer walked out and despawned")
	finish()


func finish() -> void:
	print("RESULT failures=%d" % failures)
	quit(failures)


## Copies an ingredient prefab from the level for each recipe item.
func make_food(t: Food.Type) -> RigidBody3D:
	var names := {
		Food.Type.PATTY: "Patty", Food.Type.CHEESE: "Cheese", Food.Type.LETTUCE: "Lettuce",
		Food.Type.TOMATO: "Tomato", Food.Type.BACON: "Bacon", Food.Type.TOP_BUN: "bun-top",
		Food.Type.BUN: "bun-bottom_2",
	}
	var src := level.find_child(names.get(t, ""), false, false) as RigidBody3D
	if src == null:
		print("no level food for type %d" % t)
		return null
	var b := src.duplicate() as RigidBody3D
	level.add_child(b)
	var f := Food.of(b)
	if t == Food.Type.PATTY or t == Food.Type.BACON:
		f.cooked = 1.0
	return b


func count_tips() -> int:
	var n := 0
	for c in get_root().find_children("Tip*", "RigidBody3D", true, false):
		n += 1
	return n


func wait_until(cond: Callable, game_seconds: float, npc: NPC) -> bool:
	var t := 0.0
	var report := 0.0
	while t < game_seconds:
		if cond.call():
			return true
		await physics_frame
		var dt := Engine.time_scale / float(Engine.physics_ticks_per_second)
		t += dt
		report += dt
		if report > 10.0 and is_instance_valid(npc):
			report = 0.0
			print("  t=%.0f wants=%s pos=%s path=%d next=%s vel=%s freeze=%s layer=%d" % [t, NPC.Wants.keys()[npc.currently_wants], npc.body.global_position.snapped(Vector3.ONE * 0.1), npc.path_to_follow.size(), npc.path_to_follow[0].snapped(Vector3.ONE * 0.1) if not npc.path_to_follow.is_empty() else null, npc.body.linear_velocity.snapped(Vector3.ONE * 0.1), npc.body.freeze, npc.body.collision_layer])
	return cond.call()


func wait(game_seconds: float) -> void:
	await create_timer(game_seconds).timeout


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
