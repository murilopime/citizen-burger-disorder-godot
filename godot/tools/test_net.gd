extends SceneTree
## Headless check of online play: this game hosts, and starts others that
## join it (on this computer only, and without asking the router).
##  1. everybody sees everybody where they are, looking where they look, with
##     the arms they have out, in a uniform of their own, with their name;
##  2. a player walking looks smooth to the others, also when the poses come
##     in unevenly, late or not at all (parts);
##  3. who joins later sees everybody as well;
##  4. a full game, another version and an address nobody answers at are
##     turned down with the reason, back in the menu;
##  5. who leaves, or whose game dies, is gone for everybody, and there is
##     room again;
##  6. when the host stops, the others are back in the main menu and told why.
## usage: godot --headless --path . --script res://tools/test_net.gd -- <parts|see|leave|end>
## (about 25 s each; they can run at the same time)

const PORTS := {"parts": 0, "see": 25101, "leave": 25103, "end": 25105}
const PLACES := {"Ann": Vector3(-8, 60, 4), "Bob": Vector3(7, 60, -5), "Cat": Vector3(2, 60, 9), "Dan": Vector3(-3, 60, -9)}

var failures := 0
var port := 0
var dir := ""
var pids := {}
var walk: Array[float] = []  ## guest: how far the host's player went each step
var _last_x := INF


func _init() -> void:
	Net.use_router = false
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not PORTS.has(args[0]):
		print("which one? %s" % ", ".join(PORTS.keys()))
		quit(1)
		return
	port = PORTS[args[0]]
	dir = "user://test_net_" + args[0]
	if args[0] == "parts":
		_test_parts()
	elif args.size() > 1:
		_guest(args[1], args[2] if args.size() > 2 else "")
	else:
		_host(args[0])


# --- the game that hosts ------------------------------------------------------

func _host(scenario: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var problem := Net.of(self).host("Hosty", port, "127.0.0.1")
	_check(problem == "", "hosts a game %s" % problem)
	change_scene_to_file("res://scenes/game.tscn")
	await create_timer(1.0).timeout
	var me: Player = current_scene.players[1]
	me.gravity = 0.0
	me.global_position = Vector3(0, 60, 0)
	me.rotation.y = 1.0
	me.pitch = 20.0
	Input.action_press("left_hand")
	match scenario:
		"see": await _test_see(me)
		"leave": await _test_leave()
		"end": await _test_end()
	Input.action_release("left_hand")
	for who in pids:
		_tell(who, "quit")
	await create_timer(1.0).timeout
	for who in pids:
		if OS.is_process_running(pids[who]):
			OS.kill(pids[who])
	print("%s FAILED: %d" % [scenario, failures] if failures else "%s ALL OK" % scenario)
	quit(1 if failures else 0)


func _test_see(me: Player) -> void:
	_start("Ann")
	_start("Bob", "right_hand")
	await _until(func(): return current_scene.players.size() == 3, 15.0)
	await create_timer(1.5).timeout
	_compare(["Hosty", "Ann", "Bob"])

	# 2. Along at a steady pace.
	_tell("Ann", "watch")
	await create_timer(0.5).timeout
	for i in 180:
		await physics_frame
		me.global_position.x += 0.2
	await create_timer(0.5).timeout
	_tell("Ann", "watched")
	await create_timer(0.5).timeout
	var steps: Array = _seen("Ann").get("walk", [])
	steps = steps.filter(func(s): return absf(s) > 0.0001)
	var longest: float = steps.max() if not steps.is_empty() else INF
	var back: float = steps.min() if not steps.is_empty() else -INF
	var far: float = steps.reduce(func(a, b): return a + b, 0.0)
	# (A busy computer may hold a game up for a moment.)
	var jumps := steps.filter(func(s): return s > 0.5).size()
	_check(absf(far - 36.0) < 0.1 and jumps <= 3 and back > -0.01,
			"walks smoothly (%.1f of 36.0 in %d steps of 0.2, longest %.2f, %d jumps)" % [far, steps.size(), longest, jumps])

	# 3 and 4.
	_start("Cat")
	await _until(func(): return current_scene.players.size() == 4, 15.0)
	await create_timer(1.5).timeout
	_compare(["Hosty", "Ann", "Bob", "Cat"])
	_start("Dan")
	await _until(func(): return _seen("Dan").get("why", "") != "", 15.0)
	_check(_seen("Dan").get("why", "") == "The game is full (4 players).", "a fifth player is told: %s" % _seen("Dan").get("why"))


func _test_leave() -> void:
	for who in ["Ann", "Bob", "Cat"]:
		_start(who)
	await _until(func(): return current_scene.players.size() == 4, 15.0)
	await create_timer(1.0).timeout
	_tell("Bob", "leave")
	await _until(func(): return current_scene.players.size() == 3, 5.0)
	_check(current_scene.players.size() == 3 and Net.me.roster.size() == 3, "who leaves is gone")
	OS.kill(pids["Cat"])
	var from := Time.get_ticks_msec()
	await _until(func(): return current_scene.players.size() == 2, 20.0)
	_check(current_scene.players.size() == 2, "whose game dies is gone, after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	await create_timer(1.0).timeout
	_compare(["Hosty", "Ann"])
	_tell("Bob", "again")
	await _until(func(): return current_scene.players.size() == 3, 10.0)
	await create_timer(1.5).timeout
	_compare(["Hosty", "Ann", "Bob"])


func _test_end() -> void:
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
	_start("Bob", "version")
	await _until(func(): return current_scene.players.size() == 2, 15.0)
	await _until(func(): return _seen("Bob").get("why", "") != "", 10.0)
	_check(_seen("Bob").get("why", "") == "The host has another version of the game.", "another version is told: %s" % _seen("Bob").get("why"))
	await create_timer(1.0).timeout
	Net.me.leave()
	await _until(func(): return _seen("Ann").get("scene") == "MainMenu", 15.0)
	await create_timer(0.5).timeout
	var there := _seen("Ann")
	_check(there.get("scene") == "MainMenu" and "host closed" in there.get("status", ""), "back in the menu: %s" % there.get("status"))
	_tell("Ann", "nobody")
	await create_timer(1.0).timeout
	await _until(func(): return "No answer" in _seen("Ann").get("why", ""), 15.0)
	_check("No answer" in _seen("Ann").get("why", ""), "nobody at the address: %s" % _seen("Ann").get("why"))


## Steady walking at 12 a second for a minute, told 30 times a second with 40
## to 100 ms on the way and one in twenty lost; the clocks are far apart.
func _test_parts() -> void:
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
	print("parts FAILED: %d" % failures if failures else "parts ALL OK")
	quit(1 if failures else 0)


func _start(who: String, how := "") -> void:
	pids[who] = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", ProjectSettings.globalize_path(dir.path_join(who + ".log")),
			"--script", "res://tools/test_net.gd", "--", dir.trim_prefix("user://test_net_"), who, how])


func _tell(who: String, what: String) -> void:
	FileAccess.open(dir.path_join(who + ".do"), FileAccess.WRITE).store_string(what)


## What a guest last wrote down that it sees.
func _seen(who: String) -> Dictionary:
	var f := FileAccess.open(dir.path_join(who + ".seen"), FileAccess.READ)
	var what: Variant = bytes_to_var(f.get_buffer(f.get_length())) if f and f.get_length() > 0 else null
	return what if what is Dictionary else {}


## Everybody in `names` sees all of them, in the same place and pose.
func _compare(names: Array) -> void:
	var views := {"Hosty": _look()}
	for who in names:
		if who != "Hosty":
			views[who] = _seen(who)
	var skins := {}
	for who in names:
		var own: Dictionary = views[who].get("players", {}).get(who, {})
		skins[own.get("skin")] = true
		for other in names:
			var there: Dictionary = views[other].get("players", {})
			var it: Dictionary = there.get(who, {})
			var same: bool = not it.is_empty() and not own.is_empty() and there.size() == names.size() \
				and it["at"].distance_to(own["at"]) < 0.05 and absf(angle_difference(it["yaw"], own["yaw"])) < 0.01 \
				and absf(it["pitch"] - own["pitch"]) < 0.1 and it["arms"] == own["arms"] and it["skin"] == own["skin"] \
				and it["hands"][0].distance_to(own["hands"][0]) < 0.1 and it["hands"][1].distance_to(own["hands"][1]) < 0.1
			if other != who:
				_check(same, "%s sees %s as they are%s" % [other, who, "" if same else ": %s, not %s" % [it, own]])
	_check(skins.size() == names.size(), "uniforms: %s" % ", ".join(skins.keys()))


func _until(done: Callable, longest: float) -> void:
	var end := Time.get_ticks_msec() + longest * 1000.0
	while not done.call() and Time.get_ticks_msec() < end:
		await create_timer(0.1).timeout


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		failures += 1


# --- the games that join ------------------------------------------------------

## `how`: the arm to hold out, or "version" to pretend to be another version.
func _guest(who: String, how: String) -> void:
	var net := Net.of(self)
	if how == "version":
		net.protocol = -1
	var why := [""]
	net.ended.connect(func(text): why[0] = text)
	_join(who, how)
	var watching := false
	while true:
		await physics_frame
		if watching and current_scene and "players" in current_scene and current_scene.players.has(1):
			var x: float = current_scene.players[1].global_position.x
			if _last_x != INF:
				walk.append(x - _last_x)
			_last_x = x
		var order := dir.path_join(who + ".do")
		if FileAccess.file_exists(order):
			var what := FileAccess.get_file_as_string(order)
			if what != "":
				DirAccess.remove_absolute(order)
				match what:
					"watch": watching = true
					"watched": watching = false
					"leave":
						current_scene.find_children("*", "PauseMenu", true, false)[0]._quit_to_menu()
					"again":
						why[0] = ""
						_join(who, how)
					"nobody":
						why[0] = ""
						net.join(who, "127.0.0.1", port + 1)
					"quit":
						quit()
						return
		if Engine.get_physics_frames() % 10 == 0:
			var look := _look()
			look["why"] = why[0]
			look["walk"] = walk
			var f := FileAccess.open(dir.path_join(who + ".part"), FileAccess.WRITE)
			f.store_buffer(var_to_bytes(look))
			f.close()
			DirAccess.rename_absolute(dir.path_join(who + ".part"), dir.path_join(who + ".seen"))


func _join(who: String, how: String) -> void:
	var net := Net.of(self)
	var problem := net.join(who, "127.0.0.1:%d" % port, 1)
	if problem != "":
		push_error(problem)
		return
	while net.state == Net.State.JOINING:
		await process_frame
	if net.state != Net.State.GUEST:
		return
	change_scene_to_file("res://scenes/game.tscn")
	await create_timer(0.5).timeout
	var player: Player = current_scene.players[Net.my_id()]
	player.gravity = 0.0
	player.velocity = Vector3.ZERO
	player.global_position = PLACES[who]
	player.rotation.y = PLACES[who].x
	player.pitch = PLACES[who].z * 5.0
	player.head.rotation.x = deg_to_rad(player.pitch)
	if how != "":
		Input.action_press(how)


## What there is to see in this game.
func _look() -> Dictionary:
	var out := {"scene": str(current_scene.name) if current_scene else "", "players": {}, "status": ""}
	if current_scene and "players" in current_scene:
		for id in current_scene.players:
			var p: Player = current_scene.players[id]
			out["players"][p.username] = {"at": p.global_position, "yaw": p.rotation.y, "pitch": p.pitch, "skin": p.skin,
				"arms": [p.left_arm.visible, p.right_arm.visible], "hands": [p.left_arm.hand.global_position, p.right_arm.hand.global_position]}
	elif current_scene and "_online" in current_scene:
		out["status"] = current_scene._online._status.text
	return out
