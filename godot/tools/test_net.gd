extends "res://tools/net_test.gd"
## Headless check of online play, the players (see net_test.gd):
##   see: everybody sees everybody where they are, looking where they look,
##     with the arms they have out, in a uniform of their own, with their
##     name; walking looks smooth; who joins later sees it all as well; a
##     fifth player is told the game is full;
##   leave: who leaves, or whose game dies, is gone for everybody, and there
##     is room again;
##   end: another version, and an address nobody answers at, are turned down
##     with the reason; when the host stops, the others are back in the main
##     menu and told why; everybody starts at a free place;
##   parts: poses that come in unevenly, late or not at all still look
##     smooth; addresses and names people may type; poses that make no sense.
## usage: godot --headless --path . --script res://tools/test_net.gd -- <see|leave|end|parts>
## (about 25 s each; they can run at the same time)

const PLACES := {"Ann": Vector3(-8, 60, 4), "Bob": Vector3(7, 60, -5), "Cat": Vector3(2, 60, 9), "Dan": Vector3(-3, 60, -9)}

var walk: Array[float] = []  ## guest: how far the host's player went each step
var _watching := false


func _scenarios() -> Dictionary:
	return {"see": 25101, "leave": 25103, "end": 25105, "parts": 0}


func _host() -> void:
	await super()
	_stand(Vector3(0, 60, 0), 1.0, 20.0)
	_press("left_hand")


func see() -> void:
	_start("Ann")
	_start("Bob", ["right_hand"])
	await _until(func(): return current_scene.players.size() == 3, 15.0)
	await _wait(1.5)
	await _compare(["Hosty", "Ann", "Bob"])

	# Along at a steady pace.
	_tell("Ann", "_watch", [true])
	await _wait(0.5)
	for i in 180:
		await physics_frame
		_me().global_position.x += 0.2
	await _wait(0.5)
	_tell("Ann", "_watch", [false])
	await _wait(0.5)
	var steps: Array = _seen("Ann").get("walk", [])
	steps = steps.filter(func(s): return absf(s) > 0.0001)
	var longest: float = steps.max() if not steps.is_empty() else INF
	var far: float = steps.reduce(func(a, b): return a + b, 0.0)
	# (A busy computer may hold a game up for a moment.)
	var jumps := steps.filter(func(s): return s > 0.5 or s < 0.0).size()
	_check(absf(far - 36.0) < 0.1 and jumps <= 4,
			"walks smoothly (%.1f of 36.0 in %d steps of 0.2, longest %.2f, %d jumps)" % [far, steps.size(), longest, jumps])

	_start("Cat")
	await _until(func(): return current_scene.players.size() == 4, 15.0)
	await _wait(1.5)
	await _compare(["Hosty", "Ann", "Bob", "Cat"])
	_start("Dan")
	await _until(func(): return _seen("Dan").get("why", "") != "", 15.0)
	_check(_seen("Dan").get("why", "") == "The game is full (4 players).", "a fifth player is told: %s" % _seen("Dan").get("why"))
	_check_logs()


func leave() -> void:
	for who in ["Ann", "Bob", "Cat"]:
		_start(who)
	await _until(func(): return current_scene.players.size() == 4, 15.0)
	await _wait(1.0)
	_tell("Bob", "_quit_to_menu")
	await _until(func(): return current_scene.players.size() == 3, 5.0)
	_check(current_scene.players.size() == 3 and Net.me.roster.size() == 3, "who leaves is gone")
	OS.kill(pids["Cat"])
	var from := Time.get_ticks_msec()
	await _until(func(): return current_scene.players.size() == 2, 20.0)
	_check(current_scene.players.size() == 2, "whose game dies is gone, after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	await _wait(1.0)
	await _compare(["Hosty", "Ann"])
	_tell("Bob", "_join")
	await _until(func(): return current_scene.players.size() == 3, 10.0)
	await _wait(1.5)
	await _compare(["Hosty", "Ann", "Bob"])
	_check_logs()


func end() -> void:
	# Everybody starts at a place of their own, and lands on the same floor.
	var spawn := current_scene.level.get_node("Spawn") as Node3D
	var shape := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	var capsule := shape.get_node("CollisionShape3D").shape as Shape3D
	for spot in current_scene.SPOTS:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = capsule
		q.transform.origin = spawn.to_global(spot)
		q.collision_mask = shape.collision_mask
		q.motion = Vector3.DOWN * 20.0
		var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
		var lands: float = q.transform.origin.y - 20.0 * space.cast_motion(q)[0]
		var inside := space.intersect_shape(q, 4).map(func(h): return h.collider).filter(
			func(c): return not c is Player and c.name != "Roof")  # (the original already dropped in through the roof)
		_check(inside.is_empty() and absf(lands - 3.68) < 0.1, "a free place to start (%s, lands at %.2f, in %s)" % [q.transform.origin, lands, inside])
	shape.free()

	_start("Ann")
	_start("Bob", ["version"])
	await _until(func(): return current_scene.players.size() == 2, 15.0)
	await _until(func(): return _seen("Bob").get("why", "") != "", 10.0)
	_check(_seen("Bob").get("why", "") == "The host has another version of the game.", "another version is told: %s" % _seen("Bob").get("why"))
	await _wait(1.0)
	Net.me.leave()
	await _until(func(): return _seen("Ann").get("scene") == "MainMenu", 15.0)
	await _wait(0.5)
	var there := _seen("Ann")
	_check(there.get("scene") == "MainMenu" and "host closed" in there.get("status", ""), "back in the menu: %s" % there.get("status"))
	_tell("Ann", "_join", [port + 1])
	await _wait(1.0)
	await _until(func(): return "No answer" in _seen("Ann").get("why", ""), 20.0)
	_check("No answer" in _seen("Ann").get("why", ""), "nobody at the address: %s" % _seen("Ann").get("why"))
	_check_logs()


## Steady walking at 12 a second for a minute, told 30 times a second with 40
## to 100 ms on the way and one in twenty lost; the clocks are far apart.
func parts() -> void:
	var trail := PoseTrail.new()
	seed(1)
	var coming := []
	for i in 1800:
		var t := i * 1000 / 30
		if randf() > 0.05:
			coming.append([t + 500000.0 + randf_range(40.0, 100.0), [t, Vector3(t * 0.012, 0, 0), 0.0, 0.0, 0]])
	coming.sort_custom(func(a, b): return a[0] < b[0])
	var last := INF
	var least := INF
	var most := -INF
	var behind := 0.0
	for step in 3600:
		var now := 500000.0 + step * 1000.0 / 60.0
		while not coming.is_empty() and coming[0][0] <= now:
			trail.add(coming[0][1], coming[0][0])
			coming.pop_front()
		if trail.is_empty() or step < 60 or step > 3590:
			continue
		var x: float = trail.at(now)[1].x
		if last != INF:
			least = minf(least, x - last)
			most = maxf(most, x - last)
			behind = maxf(behind, step * 0.2 - x)
		last = x
	_check(least > 0.15 and most < 0.35, "uneven poses still make steps of about 0.2 (%.3f to %.3f)" % [least, most])
	_check(behind / 12.0 < 0.2, "shown at most %.0f ms late" % (behind / 12.0 * 1000.0))
	trail = PoseTrail.new()
	trail.add([1000000, Vector3(500, 0, 0), 3.1, 0.0, 0], 1500100.0)
	trail.add([1000033, Vector3(500.2, 0, 0), -3.1, 0.0, 0], 1500133.0)
	var turned: float = trail.at(1500100.0 + 100.0 + 16.0)[2]
	_check(absf(angle_difference(turned, PI)) < 0.05, "turns the short way round")

	for case in [["1.2.3.4", ["1.2.3.4", 9]], [" 1.2.3.4:80 ", ["1.2.3.4", 80]], ["a.net:x", ["a.net", 9]], ["::1", ["::1", 9]],
			["[::1]:80", ["::1", 80]], ["[::1]", ["::1", 9]], ["", []], [":80", []], ["1.2.3.4:99999", []]]:
		var got := Net.split_address(case[0], 9)
		_check(got == case[1], "address \"%s\" is %s" % [case[0], got])
	_check(Net.clean_name("  A\nB\t ") == "AB" and Net.clean_name(" ") == "Cook" and Net.clean_name("x".repeat(99)).length() == 20, "names are cleaned up")
	for ip in ["10.0.0.1", "192.168.0.1", "172.20.1.1", "100.80.1.1", "", "::1"]:
		_check(not RouterPort.is_public(ip), "\"%s\" is not on the internet" % ip)
	_check(RouterPort.is_public("8.8.8.8") and RouterPort.is_public("172.32.0.1") and RouterPort.is_public("100.20.1.1"), "others are")
	for bad: Variant in [null, [], [1, 2, 3, 4, 5], [1, Vector3(NAN, 0, 0), 0.0, 0.0, 0], [1, Vector3.ZERO, INF, 0.0, 0], [1, Vector3.ZERO, 0.0, 0.0]]:
		_check(not Player.is_pose(bad), "%s is not a pose" % [bad])


## Everybody in `names` sees all of them, in the same place and pose (soon: a
## busy computer may hold one of the games up for a moment).
func _compare(names: Array) -> void:
	var end := Time.get_ticks_msec() + int(3000 * patience)
	while Time.get_ticks_msec() < end and not _strangers(names).is_empty():
		await _wait(0.1)
	var wrong := _strangers(names)
	_check(wrong.is_empty(), "%s see each other as they are%s" % [", ".join(names), "" if wrong.is_empty() else ": %d WRONG: %s" % [wrong.size(), wrong[0]]])
	var skins := {}
	for player: Dictionary in _look()["players"].values():
		skins[player["skin"]] = true
	_check(skins.size() == names.size(), "uniforms: %s" % ", ".join(skins.keys()))


func _strangers(names: Array) -> Array:
	var views := {"Hosty": _look()}
	for who in names:
		if who != "Hosty":
			views[who] = _seen(who)
	var wrong := []
	for who in names:
		var own: Dictionary = views[who].get("players", {}).get(who, {})
		for other in names:
			var there: Dictionary = views[other].get("players", {})
			var it: Dictionary = there.get(who, {})
			var same: bool = not it.is_empty() and not own.is_empty() and there.size() == names.size() \
				and it["at"].distance_to(own["at"]) < 0.05 and absf(angle_difference(it["yaw"], own["yaw"])) < 0.01 \
				and absf(it["pitch"] - own["pitch"]) < 0.1 and it["arms"] == own["arms"] and it["skin"] == own["skin"] \
				and it["hands"][0].distance_to(own["hands"][0]) < 0.1 and it["hands"][1].distance_to(own["hands"][1]) < 0.1
			if other != who and not same:
				wrong.append("%s sees %s as %s, not %s" % [other, who, it, own])
	return wrong


# --- the games that join ------------------------------------------------------

func _arrived() -> void:
	_stand(PLACES[_name], PLACES[_name].x, PLACES[_name].z * 5.0)
	for how in OS.get_cmdline_user_args().slice(2):
		if how != "version":
			_press(how)


func _watch(on: bool) -> void:
	_watching = on
	var last := INF
	while _watching:
		await physics_frame
		var x: float = current_scene.players[1].global_position.x
		if last != INF:
			walk.append(x - last)
		last = x


func _quit_to_menu() -> void:
	get_nodes_in_group("pause_menu")[0]._quit_to_menu()


func _look() -> Dictionary:
	var out := {"scene": str(current_scene.name) if current_scene else "", "players": {}, "status": "", "walk": walk}
	if current_scene and "players" in current_scene:
		for id in current_scene.players:
			var p: Player = current_scene.players[id]
			out["players"][p.username] = {"at": p.global_position, "yaw": p.rotation.y, "pitch": p.pitch, "skin": p.skin,
				"arms": [p.left_arm.visible, p.right_arm.visible], "hands": [p.left_arm.hand.global_position, p.right_arm.hand.global_position]}
	elif current_scene and "_online" in current_scene:
		out["status"] = current_scene._online._status.text
	return out
