extends "res://tools/test_net_people.gd"
## Headless check of online play, fire (see net_test.gd):
##   burn: what burns has a flame on it for everybody, that goes along with
##     it, also for who comes later; many fires make a big one; the sink puts
##     fire out; burnt out is out;
##   water: a guest sprays with the extinguisher: everybody sees the water,
##     and it puts fires out, small and big; a guest's arm catches fire at a
##     flame, for everybody, and the sink puts it out.
## usage: godot --headless --path . --script res://tools/test_net_fire.gd -- <burn|water>
## (about 40 s each; they can run at the same time)


func _scenarios() -> Dictionary:
	return {"burn": 25141, "water": 25143}


func burn() -> void:
	await _everybody(["Ann", "Bob"])
	await _same_fires(["Ann", "Bob"], 0, "at first")
	var box: RigidBody3D = current_scene.level.find_children("Box*", "RigidBody3D", true, false)[0]
	box.global_position = ON_FLOOR + Vector3.UP
	await _wait(0.5)
	Flamable.of(box).fire_ignite()
	await _same_fires(["Ann", "Bob"], 1, "a burning box")
	for i in 40:
		await physics_frame
		box.linear_velocity = Vector3(3, 1, 0)
	await _wait(1.0)
	await _same_fires(["Ann", "Bob"], 1, "the box, moved")
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _same_fires(["Ann", "Bob", "Cat"], 1, "for who came later")
	var sink: UnityComponent = current_scene.level.find_children("Sink", "Node", true, false).filter(func(n): return n is UnityComponent)[0]
	box.global_position = sink.trigger_area().global_position + Vector3.UP
	await _until(func(): return not Flamable.of(box).is_on_fire, 5.0)
	await _same_fires(["Ann", "Bob", "Cat"], 0, "in the sink")
	# Burnt out.
	var tip: RigidBody3D = current_scene.level.find_children("Tip*", "RigidBody3D", true, false)[0]
	tip.global_position = ON_FLOOR + Vector3(6, 0, 0)
	Flamable.of(tip).fire_ignite()
	await _same_fires(["Ann", "Bob", "Cat"], 1, "a burning tip")
	Flamable.of(tip).current_burn_health = Flamable.of(tip).burnout_at_health + 0.5
	await _until(func(): return not Flamable.of(tip).is_on_fire, 3.0)
	await _same_fires(["Ann", "Bob", "Cat"], 0, "burnt out")
	# A big one.
	var burning := await _campfire()
	_check(not FireAnimate.all_big_fires.is_empty(), "many fires make a big one")
	await _same_fires(["Ann", "Bob", "Cat"], burning.size(), "a big fire")
	for body in burning:
		body.queue_free()
	await _same_fires(["Ann", "Bob", "Cat"], 0, "only the big fire is left")
	FireAnimate.of(FireAnimate.all_big_fires[0]).put_out()
	await _same_fires(["Ann", "Bob", "Cat"], 0, "and that is out")
	await _same(["Ann", "Bob", "Cat"], "and the things")
	_check_logs()


func water() -> void:
	await _everybody(["Ann", "Bob"])
	var extinguisher: RigidBody3D = current_scene.level.find_children("FireExtinguisher*", "RigidBody3D", true, false)[0]
	extinguisher.global_position = ON_FLOOR + Vector3(-4, 1, 3)
	extinguisher.linear_velocity = Vector3.ZERO
	await _wait(1.0)
	var id := SharedWorld.thing_of(extinguisher)
	_tell("Ann", "_stand", [Vector3(3, 3.68, 8), 0.0, 0.0])
	_tell("Ann", "_take", [id])
	await _until(func(): return extinguisher.has_meta("held_by"), 3.0)
	await _wait(0.6)
	_check(extinguisher.has_meta("held_by"), "Ann has the extinguisher")
	_check(_seen("Bob")["water"] == [] and _look()["water"] == [], "nothing sprays")
	var burning := await _campfire()
	_check(not FireAnimate.all_big_fires.is_empty(), "a big fire")
	await _same_fires(["Ann", "Bob"], burning.size(), "it burns")
	# She aims at it: the water flies where she looks.
	_tell("Ann", "_aim_water", [ON_FLOOR + Vector3(0, -0.2, 0), id])
	await _wait(2.0)
	_tell("Ann", "_press", ["grab_left"])
	await _until(func(): return ["Ann", "Bob"].all(func(who): return _seen(who)["water"] == [id]), 1.5)
	for who in ["Ann", "Bob"]:
		_check(_seen(who)["water"] == [id], "%s sees the water" % who)
	_check(_look()["water"] == [id], "so does the host")
	await _until(func(): return burning.all(func(b): return not Flamable.of(b).is_on_fire) and FireAnimate.all_big_fires.is_empty(), 6.0)
	_check(FireAnimate.all_big_fires.is_empty(), "the water puts the big fire out")
	await _same_fires(["Ann", "Bob"], burning.filter(func(b): return Flamable.of(b).is_on_fire).size(), "after the water")
	_tell("Ann", "_release", ["grab_left"])
	await _until(func(): return _seen("Bob")["water"] == [] and _look()["water"] == [], 1.5)
	_check(_seen("Bob")["water"] == [] and _look()["water"] == [], "the water stops")
	_tell("Ann", "_let_go")
	for body in burning:
		body.queue_free()
	await _wait(2.0)

	# An arm at a flame.
	var box: RigidBody3D = current_scene.level.find_children("Box*", "RigidBody3D", true, false)[0]
	box.freeze = true
	box.global_position = Vector3(0, 40, 0)
	for part in box.find_children("Box", "Node", true, false):
		part.process_mode = Node.PROCESS_MODE_DISABLED  # (it would open)
	Flamable.of(box).fire_ignite()
	_tell("Ann", "_stand", [Vector3(-1, 38.5, 3.2), 0.0, -30.0])
	_tell("Ann", "_press", ["right_hand"])
	var arm := _player("Ann").right_arm
	await _wait(0.6)
	arm.fire().current_burn_health = 1.0  # (or it takes most of a minute)
	await _until(func(): return arm.fire().is_on_fire, 12.0)
	_check(arm.fire().is_on_fire, "Ann's arm catches fire (%.1f from the flame)" % arm.hand.global_position.distance_to(box.global_position))
	await _until(func(): return ["Ann", "Bob"].all(func(who): return _seen(who)["arms"].get("Ann") == [false, true]), 1.5)
	for who in ["Ann", "Bob"]:
		_check(_seen(who)["arms"].get("Ann") == [false, true] and _seen(who)["arms"].get("Hosty") == [false, false], "%s sees it burn (%s)" % [who, _seen(who)["arms"]])
	_start("Cat")
	await _until(func(): return _seen("Cat").get("arms", {}).size() == 4, 15.0)
	await _until(func(): return _seen("Cat")["arms"].get("Ann") == [false, true], 1.0)
	_check(_seen("Cat")["arms"].get("Ann") == [false, true], "so does who comes later")
	Flamable.of(box).fire_burn_out()
	var sink: UnityComponent = current_scene.level.find_children("Sink", "Node", true, false).filter(func(n): return n is UnityComponent)[0]
	_tell("Ann", "_dip", [sink.trigger_area().global_position])
	await _until(func(): return not arm.fire().is_on_fire, 5.0)
	_check(not arm.fire().is_on_fire, "the sink puts it out")
	await _until(func(): return ["Ann", "Bob", "Cat"].all(func(who): return _seen(who)["arms"].get("Ann") == [false, false]), 1.5)
	for who in ["Ann", "Bob", "Cat"]:
		_check(_seen(who)["arms"].get("Ann") == [false, false], "for %s too" % who)
	_check_logs()


## Five things burning close together, until there is a big fire.
func _campfire() -> Array:
	var burning := []
	for i in 5:
		var body := _put("patty", ON_FLOOR + Vector3(cos(i * 1.25), 0.2, sin(i * 1.25)) * 0.9)
		burning.append(body)
	await _wait(1.0)
	for body in burning:
		Flamable.of(body).fire_ignite()
	await _until(func(): return not FireAnimate.all_big_fires.is_empty(), 10.0)
	return burning


## The guests see flames on the same things, right on them, and the same big
## fires.
func _same_fires(names: Array, count: int, when: String) -> void:
	var end := Time.get_ticks_msec() + int(3000 * patience)
	while Time.get_ticks_msec() < end and not names.all(func(who): return _wrong_fires(who, count) == ""):
		await _wait(0.1)
	for who in names:
		var wrong := _wrong_fires(who, count)
		_check(wrong == "", "%s: %s sees the same %d flames and %d big ones%s" % [when, who, count, _look()["big"].size(), "" if wrong == "" else " WRONG: " + wrong])


func _wrong_fires(who: String, count: int) -> String:
	var here := _look()
	var there := _seen(who)
	if here["flames"].size() != count or there.get("flames", {}).keys() != here["flames"].keys():
		return "flames on %s, not %s" % [there.get("flames"), here["flames"]]
	for id in there["flames"]:
		if there["flames"][id] > 1.0:
			return "the flame is %.1f from what burns" % there["flames"][id]
	if there["big"].size() != here["big"].size():
		return "%d big fires" % there["big"].size()
	for i in here["big"].size():
		if here["big"][i].distance_to(there["big"][i]) > 0.1:
			return "the big fire is at %s, not %s" % [there["big"][i], here["big"][i]]
	return ""


# --- the games that join ------------------------------------------------------

## Looks so that the water of the extinguisher in the hand flies to `at`.
func _aim_water(at: Vector3, id: int) -> void:
	var looks := Vector3.FORWARD
	for i in 8:
		var from: Vector3 = SharedWorld.me.things[id].body.global_position
		for part in SharedWorld.me.things[id].body.find_children("FireInputController", "Node", true, false):
			from = part.spray_origin()
		# (Half of the way each time: the hand moves along with the look.)
		looks = looks.slerp(from.direction_to(at), 0.5)
		_stand(_me().global_position, atan2(-looks.x, -looks.z), rad_to_deg(asin(looks.y)))
		await create_timer(0.2).timeout


## Holds the right hand into the water.
func _dip(at: Vector3) -> void:
	_stand(at + Vector3(-1, 1.5, 4), 0.0, -60.0)
	for i in 4:
		await create_timer(0.3).timeout
		_stand(_me().global_position + at - _me().right_arm.hand.global_position, 0.0, -60.0)


func _look() -> Dictionary:
	var out := super()
	out.merge({"flames": {}, "big": [], "arms": {}, "water": []})
	if SharedWorld.me == null:
		return out
	for thing: SharedWorld.Thing in SharedWorld.me.things.values():
		if not is_instance_valid(thing.body):
			continue
		var fire := Flamable.of(thing.body)
		if fire and fire.is_on_fire:
			out["flames"][thing.id] = fire.fire_animate.game_object().global_position.distance_to(thing.body.global_position + fire.fire_offset) \
				if is_instance_valid(fire.fire_animate) else INF
		for part in thing.body.find_children("FireInputController", "Node", true, false):
			if part.water_on and part._water.emitting:
				out["water"].append(thing.id)
	for fire in FireAnimate.all_big_fires:
		out["big"].append(fire.global_position)
	for player: Player in current_scene.players.values():
		out["arms"][player.username] = [player.left_arm, player.right_arm].map(
			func(arm): return arm.fire().is_on_fire and is_instance_valid(arm.fire().fire_animate))
	return out
