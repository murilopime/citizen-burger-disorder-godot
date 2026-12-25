extends SceneTree
## What the checks of online play share: this game hosts, and starts others
## that join it (on this computer only, without asking the router). A check
## extends this and has a function for each scenario, called by its name.
##
## The others run the same script; they do what they are told with
## _tell(who, function, arguments) and write down what they see (_look), for
## _seen(who).
##
## Behind the name of any scenario may come the name of a bad connection (one
## of LINES), to have the others join through that.

## name -> [least and most ms late each way, how many packets of 1 are lost,
## how much longer the checks wait for what they look for]
const LINES := {"bad": [30.0, 90.0, 0.04, 1.5], "awful": [80.0, 250.0, 0.1, 4.0]}

var failures := 0
var port := 0
var dir := ""
var scenario := ""
var pids := {}
var line: BadLine  ## what the others join through, if any
var line_kind := ""
var patience := 1.0

var _orders := 0
var _why := ""  ## guest: what the last game ended with
var _name := ""


## The scenarios and the port each of them hosts at, so they can run at the
## same time. (0: needs no other games.)
func _scenarios() -> Dictionary:
	return {}


func _init() -> void:
	Net.use_router = false
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not _scenarios().has(args[0]):
		print("which one? %s" % ", ".join(_scenarios().keys()))
		quit(1)
		return
	scenario = args[0]
	port = _scenarios()[scenario]
	# (The others are told through the environment.)
	line_kind = OS.get_environment("NET_TEST_LINE")
	if args.size() > 1 and LINES.has(args[1]):
		line_kind = args[1]
	elif line_kind == "" and "bad" in scenario:
		line_kind = "bad"
	elif line_kind != "" and args.size() < 2:
		line_kind = ""
	if line_kind != "":
		OS.set_environment("NET_TEST_LINE", line_kind)
		port += 1000 * (LINES.keys().find(line_kind) + 1)
		patience = LINES[line_kind][3]
	dir = "user://net_test_%d" % port
	if args.size() > 1 and not LINES.has(args[1]):
		_name = args[1]
		_guest(args.slice(2))
		return
	if port:
		await _host()
	await call(scenario)
	for who in pids:
		_tell(who, "quit")
	await create_timer(1.0).timeout
	for who in pids:
		if OS.is_process_running(pids[who]):
			OS.kill(pids[who])
	if port:
		_clear()
	print("%s FAILED: %d" % [scenario, failures] if failures else "%s ALL OK" % scenario)
	quit(1 if failures else 0)


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		failures += 1


func _until(done: Callable, longest: float) -> void:
	var end := Time.get_ticks_msec() + longest * 1000.0 * patience
	while not done.call() and Time.get_ticks_msec() < end:
		await create_timer(0.05).timeout


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## What there is to see in this game.
func _look() -> Dictionary:
	return {}


# --- the game that hosts ------------------------------------------------------

func _host() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_clear()
	var problem := Net.of(self).host("Hosty", port, "127.0.0.1")
	_check(problem == "", "hosts a game %s" % problem)
	if line_kind != "":
		line = BadLine.new()
		get_root().add_child(line)
		line.open(port + 1, port, LINES[line_kind])
	change_scene_to_file("res://scenes/game.tscn")
	await _wait(1.0)


func _clear() -> void:
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".log"):
			DirAccess.remove_absolute(dir.path_join(f))


func _start(who: String, how: Array = []) -> void:
	pids[who] = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", ProjectSettings.globalize_path(dir.path_join(who + ".log")),
			"--script", (get_script() as Script).resource_path, "--", scenario, who] + how)


func _tell(who: String, what: String, args: Array = []) -> void:
	_orders += 1
	_put_file("%s.%05d.do" % [who, _orders], var_to_bytes([what, args]))


## Writes a file that another game reads, so that it never sees half of it.
## (Windows refuses now and then, while something else looks at the folder.)
func _put_file(file: String, bytes: PackedByteArray) -> void:
	var path := dir.path_join(file)
	for i in 100:
		var f := FileAccess.open(path + ".part", FileAccess.WRITE)
		if f and f.store_buffer(bytes):
			f.close()
			if DirAccess.rename_absolute(path + ".part", path) == OK and FileAccess.file_exists(path):
				return
		OS.delay_msec(2)
	push_error("could not write %s" % path)


## What a guest last wrote down that it sees.
func _seen(who: String) -> Dictionary:
	for i in 50:
		var f := FileAccess.open(dir.path_join(who + ".seen"), FileAccess.READ)
		var what: Variant = bytes_to_var(f.get_buffer(f.get_length())) if f and f.get_length() > 0 else null
		if what is Dictionary:
			return what
		if not pids.has(who) or not FileAccess.file_exists(dir.path_join(who + ".log")):
			break
		OS.delay_msec(5)  # (it is just being written)
	return {}


## Script errors in what the others printed.
func _check_logs() -> void:
	for who in pids:
		var log := FileAccess.get_file_as_string(dir.path_join(who + ".log"))
		var bad := Array(log.split("\n")).filter(func(l): return l.begins_with("SCRIPT ERROR") or l.contains("rpc") and l.begins_with("ERROR"))
		_check(bad.is_empty(), "%s had no script errors %s" % [who, "" if bad.is_empty() else bad[0]])


# --- the games that join ------------------------------------------------------

func _guest(how: Array) -> void:
	Net.of(self).ended.connect(func(text): _why = text)
	if "version" in how:
		Net.me.protocol = -1
	_join()
	while true:
		await physics_frame
		var orders := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.begins_with(_name + ".") and f.ends_with(".do"))
		orders.sort()
		for file: String in orders:
			var order: Variant = bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join(file)))
			if not order is Array or DirAccess.remove_absolute(dir.path_join(file)) != OK:
				break  # (try again next time)
			if order[0] == "quit":
				quit()
				return
			callv(order[0], order[1])
		if Engine.get_physics_frames() % 6 == 0:
			_write_down()


func _write_down() -> void:
	var look := _look()
	look["why"] = _why
	look["state"] = Net.me.state
	_put_file(_name + ".seen", var_to_bytes(look))


func _join(at := 0) -> void:
	var net := Net.of(self)
	_why = ""
	var problem := net.join(_name, "127.0.0.1:%d" % (at if at else port + 1 if line_kind != "" else port), 1)
	if problem != "":
		push_error(problem)
		return
	while net.state == Net.State.JOINING:
		await process_frame
	if net.state != Net.State.GUEST:
		return
	change_scene_to_file("res://scenes/game.tscn")
	while current_scene == null or not "players" in current_scene:
		await process_frame
	await process_frame
	_arrived()


## The guest's restaurant is there.
func _arrived() -> void:
	pass


func _me() -> Player:
	return current_scene.players[Net.my_id()]


## Holds still in the air at `at`, looking as told.
func _stand(at: Vector3, yaw := 0.0, pitch := 0.0) -> void:
	var player := _me()
	player.gravity = 0.0
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.rotation.y = yaw
	player.pitch = pitch
	player.head.rotation.x = deg_to_rad(pitch)


func _press(action: String) -> void:
	Input.action_press(action)


func _release(action: String) -> void:
	Input.action_release(action)


## A bad connection between the others (at port + 1) and the host: everything
## is late, by a different time each, and some of it is lost.
class BadLine:
	extends Node

	var server := UDPServer.new()
	var ways := {}  ## the guest's side -> the host's side
	var on_the_way: Array = []  ## [[when, to, packet], ...]
	var host_port := 0
	var kind: Array  ## see LINES
	var is_dead := false  ## nothing comes through

	func open(at: int, to: int, how: Array) -> void:
		host_port = to
		kind = how
		server.listen(at, "127.0.0.1")

	func _process(_delta: float) -> void:
		server.poll()
		while server.is_connection_available():
			var side := server.take_connection()
			var other := PacketPeerUDP.new()
			other.connect_to_host("127.0.0.1", host_port)
			ways[side] = other
		var now := Time.get_ticks_msec()
		for side in ways:
			_take(side, ways[side], now)
			_take(ways[side], side, now)
		for packet in on_the_way:
			if packet[0] <= now:
				packet[1].put_packet(packet[2])
		on_the_way = on_the_way.filter(func(p): return p[0] > now)

	func _take(from: PacketPeerUDP, to: PacketPeerUDP, now: int) -> void:
		while from.get_available_packet_count() > 0:
			var packet := from.get_packet()
			if randf() > kind[2] and not is_dead:
				on_the_way.append([now + randf_range(kind[0], kind[1]), to, packet])
