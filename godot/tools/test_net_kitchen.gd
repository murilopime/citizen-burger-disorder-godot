extends "res://tools/test_net_things.gd"
## Headless check of online play, the kitchen (see net_test.gd):
##   cook: food cooks and burns, plates get dirty and are washed, tips are
##     counted, for everybody, also for who comes later; it sizzles once and
##     the sink bubbles for the guests too;
##   order: a guest pushes the monitor's buttons with the hand; the tab, the
##     orders of the tables, the money, the truck and its boxes are the same
##     for everybody; a second truck within a minute is refused.
## usage: godot --headless --path . --script res://tools/test_net_kitchen.gd -- <cook|order>
## (about 40 s each; they can run at the same time)

var _sounds := 0  ## guest: how often something began to sizzle
var _bubbles := 0


func _scenarios() -> Dictionary:
	return {"cook": 25121, "order": 25123}


func cook() -> void:
	await _everybody(["Ann", "Bob"])
	await _same_looks(["Ann", "Bob"], "at first")
	# On the grill, by a guest's hand.
	var grill := _grill()
	var over := grill.trigger_area().global_position
	var patty := _put("patty", ON_FLOOR)
	var bun := _put("bun-bottom", ON_FLOOR + Vector3(2, 0, 0))
	for body in [patty, bun]:
		Food.of(body).cook_time_ideal = 3.0
		Food.of(body).cook_time_burn_delay = 1.5
		Food.of(body).cook_time_burned = 3.0
	await _wait(1.0)
	var raw: Array = Food.of(patty).look()
	patty.global_position = over
	bun.global_position = over + Vector3(1.2, 0, 0)
	for body in [patty, bun]:
		body.linear_velocity = Vector3.ZERO
		body.sleeping = false
	await _wait(1.8)
	_check(Food.of(patty).cooked > 0.2 and Food.of(patty).look() != raw, "it cooks (%.2f, %s, was %s)" % [Food.of(patty).cooked, Food.of(patty).look(), raw])
	await _same_looks(["Ann", "Bob"], "while it cooks")
	var sounds: int = _seen("Ann")["sounds"]
	_check(sounds >= 2 and sounds <= 4, "it sizzles for Ann (%d times)" % sounds)
	await _until(func(): return Food.of(patty).overcooked >= 1.0, 12.0)
	_check(Food.of(patty).is_burnt(), "it burns")
	await _same_looks(["Ann", "Bob"], "burnt")

	# Put there by a guest's hand, which does not wait for the host.
	var bacon := _put("bacon", ON_FLOOR)
	await _wait(0.8)
	_tell("Ann", "_take", [SharedWorld.thing_of(bacon)])
	await _until(func(): return bacon.has_meta("held_by"), 3.0)
	_tell("Ann", "_stand", [over + Vector3(0, 3, 6)])
	await _wait(1.0)
	sounds = _seen("Ann")["sounds"]
	var bob_heard: int = _seen("Bob")["sounds"]
	_tell("Ann", "_put_down", [over + Vector3(-1.0, 0.3, 0)])
	await _wait(1.5)
	_check(Food.of(bacon).cooked > 0.0, "what Ann puts on the grill cooks (%.2f)" % Food.of(bacon).cooked)
	_check(_seen("Ann")["sounds"] - sounds in [1, 2] and _seen("Bob")["sounds"] - bob_heard in [1, 2], "and sizzles (%d times for her, %d for Bob)" % [
			_seen("Ann")["sounds"] - sounds, _seen("Bob")["sounds"] - bob_heard])
	await _same_looks(["Ann", "Bob"], "by Ann's hand")

	# Dirt, and the sink.
	var plates: Array = current_scene.level.find_children("Plate*", "RigidBody3D", true, false)
	Plate.of(plates[0]).set_dirt(1.0)
	Plate.of(plates[1]).set_dirt(0.4)
	await _same_looks(["Ann", "Bob"], "dirty plates")
	var sink: UnityComponent = current_scene.level.find_children("Sink", "Node", true, false).filter(func(n): return n is UnityComponent)[0]
	plates[0].global_position = sink.trigger_area().global_position
	plates[0].linear_velocity = Vector3.ZERO
	await _wait(2.0)
	_check(Plate.of(plates[0]).get_dirt() < 0.95, "the sink washes (%.2f)" % Plate.of(plates[0]).get_dirt())
	_check(_seen("Ann")["bubbles"] > 0, "it bubbles for Ann (%d)" % _seen("Ann")["bubbles"])
	await _same_looks(["Ann", "Bob"], "in the sink")

	# Money.
	var register: CashRegister = current_scene.level.find_children("CashRegister", "Node", true, false)[0]
	var money := register.money
	var tip: RigidBody3D = current_scene.level.find_children("Tip*", "RigidBody3D", true, false)[0]
	tip.global_position = register.trigger_area().global_position
	tip.linear_velocity = Vector3.ZERO
	await _until(func(): return register.money > money, 3.0)
	_check(is_equal_approx(register.money, money + 2.0), "a tip is counted ($%d)" % register.money)
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _same_looks(["Ann", "Bob", "Cat"], "for who came later")
	_check(_seen("Cat")["display"] == "$%d" % int(register.money), "the register shows it (%s)" % _seen("Cat")["display"])
	await _same(["Ann", "Bob", "Cat"], "and the things")
	_check_logs()


func order() -> void:
	await _everybody(["Ann", "Bob"])
	var computer: Computer = Computer.computers[0]
	var seat: Table = get_nodes_in_group("table_seat").filter(func(t): return t.table_number == 2)[0]
	seat.food_order.append("Boss")
	await _same_looks(["Ann", "Bob"], "an order")
	await _until(func(): return _seen("Ann")["cards"] == 1, 1.0)
	_check(_seen("Ann")["cards"] == 1 and _look()["cards"] == 1, "it is on the monitor (%d)" % _seen("Ann")["cards"])
	seat.clear_order()
	await _same_looks(["Ann", "Bob"], "no order")
	await _until(func(): return _seen("Ann")["cards"] == 0, 1.0)
	_check(_seen("Ann")["cards"] == 0, "it is off the monitor")

	var money := computer.cash_register.money
	_tell("Ann", "_push", ["DELIVERY"])
	await _until(func(): return computer.tab == "DELIVERY", 6.0)
	_check(computer.tab == "DELIVERY", "Ann opens DELIVERY")
	await _same_looks(["Ann", "Bob"], "the DELIVERY tab")
	_tell("Ann", "_push", ["Green Grace"])
	await _until(func(): return TruckDriving.trucks.size() == 1, 6.0)
	_check(TruckDriving.trucks.size() == 1 and is_equal_approx(computer.cash_register.money, money - 20.0), "Ann orders a truck for $20")
	if TruckDriving.trucks.is_empty():
		return
	var truck: TruckDriving = TruckDriving.trucks[0]
	_check(truck.contents == Box.Contents.GREEN_GRACE, "from Green Grace")
	truck.wait_time = 6.0 * patience
	await _wait(3.0)
	var apart: float = _seen("Ann")["truck"].distance_to(truck.root.global_position)
	_check(apart < (10.0 if line_kind != "awful" else 20.0), "it drives for Ann too (%.1f behind)" % apart)
	_tell("Bob", "_push", ["Seedy Cedric"])
	await _until(func(): return truck.reached_stop, 15.0)
	await _wait(1.0)
	_check(TruckDriving.trucks.size() == 1 and is_equal_approx(computer.cash_register.money, money - 20.0), "a second one within a minute is refused")
	await _same(["Ann", "Bob"], "the truck and its boxes")
	await _same_looks(["Ann", "Bob"], "the money")
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _same(["Ann", "Bob", "Cat"], "for who came later")
	truck.wait_time = 0.0
	await _until(func(): return TruckDriving.trucks.is_empty(), 30.0)
	_check(TruckDriving.trucks.is_empty(), "the truck is off")
	await _same(["Ann", "Bob", "Cat"], "after the truck")
	_check_logs()


func _grill() -> HeatSource:
	return current_scene.level.find_children("Grill", "Node", true, false).filter(func(n): return n is HeatSource)[0]


## The guests see the same looks of everything.
func _same_looks(names: Array, when: String) -> void:
	var end := Time.get_ticks_msec() + int(4000 * patience)
	while Time.get_ticks_msec() < end and not names.all(func(who): return _wrong_looks(who).is_empty()):
		await _wait(0.05)
	for who in names:
		var wrong := _wrong_looks(who)
		_check(wrong.is_empty(), "%s: everything looks the same for %s%s" % [when, who, "" if wrong.is_empty() else " %d WRONG: %s" % [wrong.size(), "; ".join(wrong.slice(0, 3))]])


func _wrong_looks(who: String) -> Array:
	var wrong := []
	for what in ["looks", "fixtures"]:
		var here: Dictionary = _look()[what]
		var there: Dictionary = _seen(who).get(what, {})
		for id in here:
			if not there.has(id) or not _alike(here[id], there[id]):
				wrong.append("%s %s is %s, not %s" % [what, id, there.get(id), here[id]])
	return wrong


## (While something cooks, the guests are a step behind.)
func _alike(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i): return _alike(a[i], b[i]))
	if a is Color and b is Color:
		return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) < 0.07
	if a is float and b is float:
		return absf(a - b) < 0.07
	return a == b


# --- the games that join ------------------------------------------------------

## Points the right hand at a button of the monitor and clicks.
func _push(text: String) -> void:
	var computer: Computer = Computer.computers[0]
	var button: Control = computer._buttons[text]
	var middle := button.get_global_rect().get_center()
	var at: Vector3 = computer._screen.global_transform * Vector3(middle.x / Computer.RES.x - 0.5, 0.5 - middle.y / Computer.RES.y, 0.0)
	var out := computer._screen.global_basis.z.normalized()
	var yaw := atan2(out.x, out.z)
	var arm := _me().right_arm
	_press("right_hand")
	_stand(at + out * 5.0, yaw, -30.0)
	for i in 3:  # (the arm is pulled along: aim, look, and move over)
		await create_timer(0.4).timeout
		var way := arm._hand_forward()
		var hits := arm.hand.global_position + way * ((at - arm.hand.global_position).dot(out) / way.dot(out))
		_stand(_me().global_position + at - hits, yaw, -30.0)
	await create_timer(0.4).timeout
	_press("grab_right")
	await create_timer(0.2).timeout
	_release("grab_right")
	await create_timer(0.2).timeout
	_release("right_hand")


func _put_down(at: Vector3) -> void:
	_me().right_arm.put_down(Transform3D(Basis(), at))
	_release("grab_right")
	_release("right_hand")


func _arrived() -> void:
	super()
	node_added.connect(func(node):
		if node is AudioStreamPlayer3D:
			_sounds += 1
		elif node is CPUParticles3D and node.name.begins_with("Bubbles"):
			_bubbles += 1)


func _look() -> Dictionary:
	var out := super()
	out.merge({"looks": {}, "fixtures": {}, "sounds": _sounds, "bubbles": _bubbles, "cards": 0, "truck": Vector3(INF, INF, INF), "display": ""})
	var world := SharedWorld.me
	if world == null:
		return out
	for thing: SharedWorld.Thing in world.things.values():
		if is_instance_valid(thing.body) and not thing.parts.is_empty():
			out["looks"][thing.id] = thing.parts.map(func(p): return p.look())
	for i in world.fixtures.size():
		# (The clocks run by themselves: see test_net_people.)
		out["fixtures"][i] = world.fixtures[i].look() if not world.fixtures[i] is TimeOfDay else 0
	if not Computer.computers.is_empty():
		for slots in Computer.computers[0]._table_slots:
			out["cards"] += slots.filter(func(s): return s.texture != null).size()
		var register := Computer.computers[0].cash_register
		out["display"] = register._display.text if register else ""
	if not TruckDriving.trucks.is_empty():
		out["truck"] = TruckDriving.trucks[0].root.global_position
	return out
