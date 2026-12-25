extends "res://tools/net_test.gd"
## Headless check of online play, the loose things (see net_test.gd):
##   carry: all things lie in the same places for everybody; what the host or
##     a guest picks up is in that hand for all, falls at once for who lets
##     go of it, and ends up in one place; two who grab the same thing at the
##     same time: one of them gets it, the same one for everybody;
##   make: boxes opened, burgers put together, served and eaten, tips made and
##     taken away are the same for everybody, also for who joins later; what
##     is in the hand of who leaves falls down;
##   bad: carrying and grabbing at the same time over a bad connection.
## usage: godot --headless --path . --script res://tools/test_net_things.gd -- <carry|make|bad>
## (about 40 s each; they can run at the same time)

const PLACES := {"Ann": Vector3(2, 3.68, 5), "Bob": Vector3(6, 3.68, 5), "Cat": Vector3(4, 60, 9)}
const FOOD := "res://assets/Resources/prefabs/food/%s.tscn"
const ON_FLOOR := Vector3(4, 1.2, 1.5)  ## in the open, in front of all three

var _heights: Array = []  ## guest: of a thing let go of, each step


func _scenarios() -> Dictionary:
	return {"carry": 25111, "make": 25113, "bad": 25115}


## Nobody walks about: only what the checks do moves.
func _host() -> void:
	await super()
	for spawner in current_scene.level.find_children("SpawnNPC", "Node", true, false):
		spawner.process_mode = Node.PROCESS_MODE_DISABLED


func carry() -> void:
	await _everybody(["Ann", "Bob"])
	await _wait(1.0)
	await _same(["Ann", "Bob"], "the level's things")
	_check(_look()["things"].size() >= 130, "%d things" % _look()["things"].size())
	await _carry_about()
	await _race(5)
	_check_logs()


func bad() -> void:
	await _everybody(["Ann", "Bob"])
	await _wait(1.5)
	await _same(["Ann", "Bob"], "the level's things")
	await _carry_about()
	await _race(5)
	_check_logs()


func _everybody(names: Array) -> void:
	_stand(Vector3(4, 3.68, 6))
	for who in names:
		_start(who)
	await _until(func(): return current_scene.players.size() == names.size() + 1, 20.0)
	await _until(func(): return names.all(func(who): return _seen(who).get("synced", false)), 5.0)


func _carry_about() -> void:
	# The host's hand.
	var patty := _put("patty", ON_FLOOR)
	var id := 0
	await _wait(1.2)
	id = SharedWorld.thing_of(patty)
	await _same(["Ann", "Bob"], "a new patty")
	_press("right_hand")
	_press("grab_right")
	await _wait(0.2)
	if _me().right_arm.held != patty:
		_me().right_arm.drop()
		_me().right_arm.grab(patty)
	await _wait(0.8)
	await _in_hand(id, 1, 1, ["Ann", "Bob"], "the host's hand")
	for i in 60:
		await physics_frame
		_me().rotation.y += 0.02
	await _wait(0.8)
	await _in_hand(id, 1, 1, ["Ann", "Bob"], "the host's hand, turned")
	_me().rotation.y = 0.0
	await _wait(0.4)
	_release("grab_right")
	await _wait(2.5)
	await _same(["Ann", "Bob"], "after the host let go of it")
	_check(not patty.has_meta("held_by") and patty.global_position.y < 1.5, "it lies on the floor (%s)" % patty.global_position)
	_release("right_hand")

	# A guest's hand.
	patty.global_position = ON_FLOOR
	patty.linear_velocity = Vector3.ZERO
	patty.sleeping = false
	await _wait(1.0)
	_tell("Ann", "_take", [id])
	await _until(func(): return patty.has_meta("held_by"), 3.0)
	await _wait(0.8)
	var ann: int = current_scene.players.find_key(_player("Ann"))
	await _in_hand(id, ann, 1, ["Ann", "Bob"], "Ann's hand")
	_check(_seen("Ann")["wait"] < 80, "it came along at once (%d ms)" % _seen("Ann")["wait"])
	_tell("Bob", "_record", [id])
	_tell("Ann", "_let_go")
	await _wait(3.0)
	await _same(["Ann", "Bob"], "after Ann let go of it")
	_check(not patty.has_meta("held_by") and patty.global_position.y < 1.5, "it lies on the floor (%s)" % patty.global_position)
	var heights: Array = _seen("Ann")["heights"]
	_check(heights.size() > 20 and heights[0] - heights[9] > 0.05, "it falls at once for Ann (%.2f in 9 steps)" % (heights[0] - heights[9]))
	for who in ["Ann", "Bob"]:
		heights = _seen(who)["heights"]
		var up := 0.0
		var down := 0.0
		for i in range(1, heights.size()):
			up = maxf(up, heights[i] - heights[i - 1])
			down = maxf(down, heights[i - 1] - heights[i])
		_check(up < 0.12 and down < 0.8, "and falls smoothly for %s (steps of %.2f up and %.2f down at most)" % [who, up, down])

	# What another one holds.
	_press("right_hand")
	_press("grab_right")
	_me().right_arm.grab(patty)
	await _wait(0.5)
	_tell("Ann", "_ask_anyway", [id])
	await _wait(0.6)
	await _in_hand(id, 1, 1, ["Ann", "Bob"], "the host's hand still, though Ann went for it")
	_release("grab_right")
	_release("right_hand")
	await _wait(1.0)

	# A guest's real click, with the thing in front of the hand.
	_tell("Ann", "_press", ["right_hand"])
	await _wait(0.6)
	var hand := _player("Ann").right_arm
	patty.gravity_scale = 0.0
	patty.global_position = hand.hand.global_position + hand._hand_forward() * 1.5
	patty.linear_velocity = Vector3.ZERO
	await _wait(0.5)
	_tell("Ann", "_press", ["grab_right"])
	await _wait(1.0)
	await _in_hand(id, ann, 1, ["Ann", "Bob"], "Ann's hand after a click")
	_tell("Ann", "_let_go")
	await _wait(0.5)
	patty.queue_free()
	await _wait(0.7)
	await _same(["Ann", "Bob"], "after the patty is gone")


## Both guests go for the same thing at the same moment.
func _race(times: int) -> void:
	for i in times:
		var patty := _put("patty", ON_FLOOR)
		await _wait(0.8)
		var id := SharedWorld.thing_of(patty)
		for who in ["Ann", "Bob"] if i % 2 else ["Bob", "Ann"]:
			_tell(who, "_take", [id])
			await _wait(0.02)
		await _wait(1.0)
		await _until(func(): return _agree_on(id), 1.0)
		_check(_agree_on(id), "both grab it: %s has it, for everybody" % ", ".join(["Ann", "Bob"].filter(func(who): return _seen(who)["mine"] == id)))
		for who in ["Ann", "Bob"]:
			_tell(who, "_let_go")
		await _wait(0.7)
		patty.queue_free()
		await _wait(0.3)
	await _wait(1.0)
	await _same(["Ann", "Bob"], "after all the grabbing")


## One of the two has the thing, and everybody knows who.
func _agree_on(id: int) -> bool:
	var holder := _look()["things"][id][2] as int
	var hands := ["Ann", "Bob"].filter(func(who): return _seen(who)["mine"] == id)
	return holder > 1 and hands == [current_scene.players[holder].username] \
		and hands.size() == 1 and ["Ann", "Bob"].all(func(who): return _seen(who)["things"].get(id, [0, 0, 0])[2] == holder)


func make() -> void:
	await _everybody(["Ann", "Bob"])
	# A guest's hand touches a box: it opens.
	var box: RigidBody3D = current_scene.level.find_children("Box*", "RigidBody3D", true, false)[0]
	_tell("Ann", "_press", ["left_hand"])
	await _until(func(): return _player("Ann").left_arm.visible, 3.0)
	await _wait(0.3)
	box.global_position = _player("Ann").left_arm.hand.global_position
	await _until(func(): return not is_instance_valid(box), 1.0)
	_check(not is_instance_valid(box), "a guest's touch opens a box")
	_tell("Ann", "_release", ["left_hand"])
	await _wait(3.0)
	await _same(["Ann", "Bob"], "after a box was opened")
	# A burger is put together and served.
	var plate: RigidBody3D = current_scene.level.find_children("Plate*", "RigidBody3D", true, false)[0]
	plate.global_transform = Transform3D(Basis(), ON_FLOOR)
	plate.linear_velocity = Vector3.ZERO
	await _wait(0.8)
	var bun := _put("bun-bottom", ON_FLOOR + Vector3(2.5, 0, 0))
	await _wait(0.5)
	for food in ["patty", "cheese", "bun-top"]:
		var body := _put(food, bun.global_position + Vector3.UP * 0.8)
		body.set_meta("last_held_by", _me())
		await _wait(1.0)
	_check(BurgerStacking.of(bun).complete, "a burger of %d" % BurgerStacking.of(bun).food_on_burger.size())
	await _wait(0.3)
	await _same(["Ann", "Bob"], "a burger")
	bun.global_position = plate.global_position + Vector3.UP * 0.5
	await _wait(1.2)
	_check(not Plate.of(plate).food_on_plate.is_empty(), "is served")
	await _same(["Ann", "Bob"], "a burger on a plate")
	# A guest carries it all; somebody joins meanwhile.
	var id := SharedWorld.thing_of(plate)
	_tell("Ann", "_take", [id])
	await _until(func(): return plate.has_meta("held_by"), 3.0)
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _wait(1.0)
	var ann: int = current_scene.players.find_key(_player("Ann"))
	await _in_hand(id, ann, 1, ["Ann", "Bob", "Cat"], "Ann's hand, with the burger")
	await _same(["Ann", "Bob", "Cat"], "for who came later")
	_check(_calm(), "nothing is thrown about by who comes in")
	# Who holds it leaves.
	OS.kill(pids["Bob"])
	_tell("Ann", "_quit_to_menu")
	await _until(func(): return not plate.has_meta("held_by"), 5.0)
	await _wait(2.5)
	_check(not plate.has_meta("held_by") and plate.global_position.y < 1.5, "it falls when Ann leaves (%s)" % plate.global_position)
	await _same(["Cat"], "after Ann left")
	# Eaten.
	var count: int = _look()["things"].size()
	for food in Plate.of(plate).food_on_plate:
		UnityComponent.destroy_attached(food.body)
	Plate.of(plate).food_on_plate.clear()
	await _wait(1.0)
	_check(_look()["things"].size() == count - 4, "the burger is eaten (%d things, then %d)" % [count, _look()["things"].size()])
	await _same(["Cat"], "after it is eaten")
	_check_logs()


## Nothing is on the move.
func _calm() -> bool:
	return SharedWorld.me.things.values().all(func(t): return not is_instance_valid(t.body) or t.body.freeze or t.body.linear_velocity.length() < 1.0)


func _put(food: String, at: Vector3) -> RigidBody3D:
	var body := (load(FOOD % food) as PackedScene).instantiate() as RigidBody3D
	current_scene.add_child(body, true)
	body.global_position = at
	return body


func _player(username: String) -> Player:
	for player: Player in current_scene.players.values():
		if player.username == username:
			return player
	return null


## The guests in `names` see the host's things, all of them, where they are,
## once everything has come to lie still.
func _same(names: Array, when: String) -> void:
	var end := Time.get_ticks_msec() + int(4000 * patience)
	var all := {}
	while true:
		for who in names:
			all[who] = _differences(who)
		if all.values().all(func(found): return found[0].is_empty()) or Time.get_ticks_msec() > end:
			break
		await _wait(0.2)
	for who in names:
		var found: Array = all[who]
		var wrong: Array = found[0]
		_check(wrong.is_empty(), "%s: %s sees the same %d things (%.3f off at most)%s" % [when, who, _look()["things"].size(), found[1],
				"" if wrong.is_empty() else " %d WRONG: %s" % [wrong.size(), "; ".join(wrong.slice(0, 3))]])


## [what `who` sees differently, how far things are off at most].
func _differences(who: String) -> Array:
	var here: Dictionary = _look()["things"]
	var there: Dictionary = _seen(who).get("things", {})
	var wrong: Array = []
	var furthest := 0.0
	for id in here:
		if not there.has(id):
			wrong.append("%d is not there" % id)
			continue
		var off: float = here[id][0].distance_to(there[id][0])
		furthest = maxf(furthest, off)
		if off > 0.05 or here[id][1].angle_to(there[id][1]) > 0.05 or here[id][2] != there[id][2] or here[id][3] != there[id][3]:
			wrong.append("%d (%s) is %s, not %s" % [id, SharedWorld.me.things[id].body.name, there[id], here[id]])
	for id in there:
		if not here.has(id):
			wrong.append("%d should not be there" % id)
	return [wrong, furthest]


## A thing is in a player's hand for everybody (soon: a busy computer may
## hold one of the games up for a moment).
func _in_hand(id: int, player: int, side: int, names: Array, whose: String) -> void:
	var end := Time.get_ticks_msec() + int(1500 * patience)
	while Time.get_ticks_msec() < end and not (["Hosty"] + names).all(func(who): return _is_in_hand(id, player, side, who)[0]):
		await _wait(0.1)
	for who in ["Hosty"] + names:
		var found := _is_in_hand(id, player, side, who)
		_check(found[0], "%s sees it in %s (%.2f off)%s" % [who, whose, found[1], "" if found[0] else " NOT: %s" % [found[2]]])


func _is_in_hand(id: int, player: int, side: int, who: String) -> Array:
	var here: Array = _look()["things"][id]
	var it: Array = here if who == "Hosty" else _seen(who).get("things", {}).get(id, [])
	var off: float = it[0].distance_to(here[0]) if not it.is_empty() else INF
	return [not it.is_empty() and it[2] == player and it[3] == side and off < 0.25, off, it]


# --- the games that join ------------------------------------------------------

var _waited := 0


func _arrived() -> void:
	_stand(PLACES[_name])


## Picks up a thing, as a click with the hand on it does.
func _take(id: int) -> void:
	_press("right_hand")
	_press("grab_right")
	var arm := _me().right_arm
	while not SharedWorld.me.things.has(id) or SharedWorld.me.things[id].body == null:
		await physics_frame  # (this game has not heard of it yet)
	await physics_frame
	var body: RigidBody3D = SharedWorld.me.things[id].body
	if arm.held != body:
		arm.drop()
		if body.has_meta("held_by"):
			return
		var from := Time.get_ticks_msec()
		var lay := body.global_position
		arm.grab(body)
		while arm.held == body and body.global_position.distance_to(lay) < 0.3:
			await physics_frame
		_waited = Time.get_ticks_msec() - from


func _ask_anyway(id: int) -> void:
	SharedWorld.me._ask_grab.rpc_id(1, id, 1)


func _let_go() -> void:
	var id := SharedWorld.thing_of(_me().right_arm.held) if _me().right_arm.held else 0
	_release("grab_right")
	await _record(id)
	_release("right_hand")


func _record(id: int) -> void:
	_heights.clear()
	for i in 90:
		await physics_frame
		if SharedWorld.me.things.has(id):
			_heights.append(SharedWorld.me.things[id].body.global_position.y)


func _quit_to_menu() -> void:
	get_nodes_in_group("pause_menu")[0]._quit_to_menu()


## Each thing: [place, turn, who holds it (0: nobody), with which arm].
func _look() -> Dictionary:
	var out := {"things": {}, "synced": false, "heights": _heights, "mine": 0, "wait": _waited}
	var world := SharedWorld.me
	if world == null:
		return out
	out["synced"] = world.synced
	for thing: SharedWorld.Thing in world.things.values():
		if not is_instance_valid(thing.body):
			continue
		var arm := SharedWorld._arm_holding(thing.body)
		out["things"][thing.id] = [thing.body.global_position, thing.body.global_basis.get_rotation_quaternion(),
				world._player_id(arm.player) if arm else 0, arm.side if arm else 0]
		if arm and arm.player.is_local:
			out["mine"] = thing.id
	return out
