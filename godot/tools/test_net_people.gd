extends "res://tools/test_net_kitchen.gd"
## Headless check of online play, customers, rats and the clock (see
## net_test.gd):
##   eat: a group walks in, sits down and orders, is served by a guest, pays
##     and goes, for everybody, looking the same; the clock and the light of
##     day are the same, also for who comes later;
##   rats: a rat runs smoothly to food on the floor and off with it, for
##     everybody; a guest cannot take the food from it, but can pick up the
##     rat, which lets go of the food then.
## usage: godot --headless --path . --script res://tools/test_net_people.gd -- <eat|rats>
## (about 50 s each; they can run at the same time)

var _followed := 0  ## guest: the thing whose steps are written down
var _steps: Array = []


func _scenarios() -> Dictionary:
	return {"eat": 25131, "rats": 25133}


func eat() -> void:
	await _everybody(["Ann", "Bob"])
	# The clock: half past five in the afternoon.
	var clock := TimeOfDay.instance
	clock._elapsed = 9.5 * TimeOfDay.SECONDS_PER_HOUR
	await _wait(2.5)
	_clocks(["Ann", "Bob"], "at half past five")

	var spawner: SpawnNPC = current_scene.level.find_children("SpawnNPC", "Node", true, false)[0]
	var door := NPC.entrance_of(current_scene.level).global_position
	var people: Array[NPC] = []
	for i in 2:
		var npc := spawner.spawn_npc(NPC.Wants.TO_ENTER, 2)
		npc.walk_speed = 9.0
		npc.set_skin(["3", "jorji"][i])
		people.append(npc)
	await _wait(1.0)
	_tell("Ann", "_follow", [SharedWorld.thing_of(people[0].body)])
	await _wait(2.5)
	await _people(["Ann", "Bob"], 2, "on the way")
	var steps: Array = _seen("Ann")["steps"]
	var still := steps.filter(func(s): return s < 0.02).size()
	_check(steps.size() > 100 and steps.max() < (0.45 if line_kind != "awful" else 0.9) and still < steps.size() / 10, "walking smoothly (%.2f in a step at most, %d of %d steps still)" % [
			steps.max(), still, steps.size()])
	# (The rest of the street is much the same.)
	var way := Nav.path(Nav.Kind.NPC, people[0].body.global_position, door)
	for i in 2:
		people[i].body.global_position = way[maxi(way.size() - 2, 0)] + Vector3(i * 2.0, people[i].body.global_position.y - way[0].y, 0)
		people[i].path_to_follow.clear()
	await _until(func(): return people.all(func(n): return n.currently_wants == NPC.Wants.TO_EAT), 30.0)
	_check(people.all(func(n): return n.currently_wants == NPC.Wants.TO_EAT), "they sit")
	await _people(["Ann", "Bob"], 2, "at the table", 0.05)
	await _same_looks(["Ann", "Bob"], "their orders")
	_check(_seen("Ann")["cards"] == 2, "on the monitor (%d)" % _seen("Ann")["cards"])
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _people(["Ann", "Bob", "Cat"], 2, "for who came later", 0.05)
	await _wait(2.5)
	_clocks(["Ann", "Bob", "Cat"], "for who came later")

	# Ann serves a burger on a plate.
	var plate: RigidBody3D = current_scene.level.find_children("Plate*", "RigidBody3D", true, false)[0]
	plate.global_transform = Transform3D(Basis(), ON_FLOOR)
	plate.linear_velocity = Vector3.ZERO
	var bun := _put("bun-bottom", ON_FLOOR + Vector3(2.5, 0, 0))
	await _wait(0.6)
	for food in ["patty", "cheese", "bun-top"]:
		var body := _put(food, bun.global_position + Vector3.UP * 0.8)
		body.set_meta("last_held_by", _me())
		await _wait(0.6)
	bun.global_position = plate.global_position + Vector3.UP * 0.5
	await _until(func(): return not Plate.of(plate).food_on_plate.is_empty(), 3.0)
	await _wait(0.5)
	_tell("Ann", "_take", [SharedWorld.thing_of(plate)])
	await _until(func(): return plate.has_meta("held_by"), 3.0)
	var table: Table = get_nodes_in_group("table_seat").filter(func(t): return t.npc_at_table == people[0])[0]
	var mat := table.trigger_area().global_position
	_tell("Ann", "_stand", [mat + Vector3(0, 2, 5)])
	await _wait(0.8)
	var served := [false]
	table.served.connect(func(_o, _e, _p): served[0] = true)
	_tell("Ann", "_put_down", [mat + Vector3.UP * 0.3])
	await _until(func(): return served[0], 4.0)
	_check(served[0], "Ann serves them")
	people[1].set_wants(NPC.Wants.TO_LEAVE)
	await _until(func(): return people.all(func(n): return n.currently_wants == NPC.Wants.TO_EXIT_SCENE), 5.0)
	_check(people.all(func(n): return n.currently_wants == NPC.Wants.TO_EXIT_SCENE), "they go")
	await _wait(1.5)
	await _people(["Ann", "Bob", "Cat"], 2, "on the way out")
	await _same_looks(["Ann", "Bob", "Cat"], "the dirty plate")
	for npc in people:
		npc.body.queue_free()
	await _same(["Ann", "Bob", "Cat"], "and the tips")
	_check_logs()


func rats() -> void:
	await _everybody(["Ann", "Bob"])
	var floors: FloorTrigger = current_scene.level.find_children("FloorTrigger", "Node", true, false).filter(func(n): return n is FloorTrigger)[0]
	var patty := _put("patty", ON_FLOOR)
	await _wait(1.5)
	_check(FloorTrigger.food_on_floor.has(patty), "a patty lies on the floor")
	var rat := floors.spawn_rat(patty.global_position, patty)
	await _wait(0.4)
	var id := SharedWorld.thing_of(rat.body)
	_tell("Ann", "_follow", [id])
	var gone_far := 0.0
	var last := rat.body.global_position
	var end := Time.get_ticks_msec() + int(20000 * patience)
	while rat.stolen_food == null and Time.get_ticks_msec() < end:
		await physics_frame
		gone_far += rat.body.global_position.distance_to(last)
		last = rat.body.global_position
	_check(rat.stolen_food == Food.of(patty), "the rat takes it after %.0f" % gone_far)
	var steps: Array = _seen("Ann")["steps"]
	var far: float = steps.reduce(func(a, b): return a + b, 0.0)
	_check(absf(far - gone_far) < 6.0 and steps.max() < (0.8 if line_kind != "awful" else 1.6), "it ran there for Ann too (%.0f, %.2f in a step at most)" % [far, steps.max()])
	await _wait(0.5)
	var food_id := SharedWorld.thing_of(patty)
	await _until(func(): return _seen("Ann")["layers"].get(food_id, -1) == 0, 1.0)
	var there: Dictionary = _seen("Ann")["things"]
	_check(there[id][0].distance_to(there[food_id][0]) < 1.6, "and carries it (%.2f away)" % there[id][0].distance_to(there[food_id][0]))
	_check(_seen("Ann")["layers"].get(food_id, -1) == 0, "Ann's hand cannot take it")
	_tell("Ann", "_ask_anyway", [food_id])
	await _wait(0.4)
	_check(not patty.has_meta("held_by") and rat.stolen_food != null, "not even when she asks for it")
	# The rat itself can be picked up.
	_tell("Ann", "_stand", [rat.body.global_position + Vector3(0, 4, 5)])
	await _wait(0.3)
	_tell("Ann", "_take", [id])
	await _until(func(): return rat.body.has_meta("held_by"), 3.0)
	await _wait(0.6)
	var ann: int = current_scene.players.find_key(_player("Ann"))
	await _in_hand(id, ann, 1, ["Ann", "Bob"], "Ann's hand, the rat,")
	_tell("Ann", "_let_go")
	await _until(func(): return rat.defeated, 3.0)
	await _wait(0.3)
	await _until(func(): return _seen("Bob")["layers"].get(food_id, 0) != 0, 1.0)
	_check(rat.defeated and rat.stolen_food == null and patty.collision_layer != 0, "it lets go of the patty")
	_check(_seen("Bob")["layers"].get(food_id, 0) != 0, "which hands can take again")
	rat.body.queue_free()
	await _same(["Ann", "Bob"], "after the rat")
	_check_logs()


## The guests see `count` people: where they are (walking, a moment behind),
## and looking the same.
func _people(names: Array, count: int, when: String, apart := 3.0) -> void:
	var end := Time.get_ticks_msec() + int(3000 * patience)
	while Time.get_ticks_msec() < end and not names.all(func(who): return _wrong_people(who, count, apart) == ""):
		await _wait(0.1)
	for who in names:
		var wrong := _wrong_people(who, count, apart)
		_check(wrong == "", "%s: %s sees the same %d people%s" % [when, who, count, "" if wrong == "" else " WRONG: " + wrong])


func _wrong_people(who: String, count: int, apart: float) -> String:
	var here: Dictionary = _look()["people"]
	var there: Dictionary = _seen(who).get("people", {})
	if here.size() != count or there.size() != count:
		return "%d here, %d there" % [here.size(), there.size()]
	for id in here:
		if not there.has(id) or there[id][1] != here[id][1] or there[id][0].distance_to(here[id][0]) > apart:
			return "%s, not %s" % [there.get(id), here[id]]
	return ""


func _clocks(names: Array, when: String) -> void:
	var here: Array = _look()["clock"]
	for who in names:
		var there: Array = _seen(who).get("clock", [0.0, 0.0])
		_check(absf(here[0] - there[0]) < 0.02 and absf(here[1] - there[1]) < 0.02,
				"%s it is %s for %s (%s), as light (%.2f, %.2f)" % [when, TimeOfDay.clock_text(there[0]), who, TimeOfDay.clock_text(here[0]), there[1], here[1]])


# --- the games that join ------------------------------------------------------

func _follow(id: int) -> void:
	_followed = id
	_steps.clear()
	var last := Vector3.INF
	while true:
		await physics_frame
		var thing: SharedWorld.Thing = SharedWorld.me.things.get(id)
		if thing == null or not is_instance_valid(thing.body):
			return
		if last != Vector3.INF:
			_steps.append(thing.body.global_position.distance_to(last))
		last = thing.body.global_position


func _look() -> Dictionary:
	var out := super()
	out.merge({"people": {}, "steps": _steps, "layers": {}, "clock": [0.0, 0.0]})
	if TimeOfDay.instance:
		out["clock"] = [TimeOfDay.current_time, TimeOfDay.instance._env.background_energy_multiplier]
	if SharedWorld.me == null:
		return out
	for thing: SharedWorld.Thing in SharedWorld.me.things.values():
		if not is_instance_valid(thing.body):
			continue
		if NPC.of(thing.body):
			out["people"][thing.id] = [thing.body.global_position, NPC.of(thing.body).skin]
		elif thing.body is RigidBody3D:
			out["layers"][thing.id] = thing.body.collision_layer
	return out
