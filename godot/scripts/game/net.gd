class_name Net
extends Node
## Online play: one player hosts, the others join by address (menu.cs with
## Unity's Network; the original also had a list of servers on its website).
##
## Lives at /root/Net from the first time it is needed, so it outlasts the
## change from the menu to the restaurant, and is at the same path in every
## game, as calls between them need. It only carries messages and knows who
## is in: Game puts the other players in the restaurant.
##
## Everybody talks to the host only, and the host passes it on.

const PORT := 25001  ## menu.cs ListenPort
const MAX_PLAYERS := 4
const PROTOCOL := 5  ## goes up when games of before and after cannot play together
const JOIN_TIMEOUT := 10.0
const LOST_AFTER := 10000  ## ms without a sign of life
const NAME_LENGTH := 20
const MAIN_MENU := "res://scenes/main_menu.tscn"

enum State { OFF, HOST, JOINING, GUEST }

static var me: Net
static var use_router := true  ## (tests leave the router alone)
static var message := ""  ## why the last game ended, for the menu

signal joined
signal ended(why: String)
signal roster_changed
signal posed(id: int, pose: Array)  ## see Player.pose()

var state := State.OFF
var roster := {}  ## player id -> {name, skin, spot}, the host (1) included
var router: RouterPort
var port := PORT
var protocol := PROTOCOL  ## (tests pretend to be another version)

var _welcome := {}  ## host: id -> name of who may come in and is on the way
var _news := false  ## host: the roster is not what the others were last told
var _poses := {}  ## host: id -> its pose since the last time they were sent
var _join_left := 0.0
var _host_clock := INF  ## guest: the least the host's clock seemed to be behind this one
var _my_name := ""
var _ending := false


## The one Net, made the first time (not while the tree is being changed).
static func of(tree: SceneTree) -> Net:
	if not is_instance_valid(me):
		me = Net.new()
		me.name = "Net"
		tree.root.add_child(me)
	return me


static func online() -> bool:
	return is_instance_valid(me) and (me.state == State.HOST or me.state == State.GUEST)


## Playing in somebody else's game: the restaurant here only shows theirs.
static func is_guest() -> bool:
	return is_instance_valid(me) and me.state == State.GUEST


static func hosting() -> bool:
	return is_instance_valid(me) and me.state == State.HOST


## This player's id: 1 for the host, and for who plays alone.
static func my_id() -> int:
	return me.multiplayer.get_unique_id() if online() else 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var api := multiplayer as SceneMultiplayer
	api.server_relay = false
	api.auth_callback = _on_auth
	api.auth_timeout = JOIN_TIMEOUT
	api.peer_authenticating.connect(_on_authenticating)
	api.peer_authentication_failed.connect(func(id): _welcome.erase(id))
	api.peer_connected.connect(_on_connected)
	api.peer_disconnected.connect(_on_disconnected)
	api.connection_failed.connect(func(): _end("Could not connect to the game."))
	api.server_disconnected.connect(func(): _end("The host closed the game, or the connection was lost."))


func _exit_tree() -> void:
	leave()


func _process(delta: float) -> void:
	if state == State.JOINING:
		_join_left -= delta
		if _join_left <= 0.0:
			_end("No answer. Check the address, and that the host's port is open.")
	elif state == State.HOST and _news:
		# (Not as soon as somebody goes: more may be going at the same time.)
		_news = false
		_send_roster.rpc(roster)


# --- starting and stopping ----------------------------------------------------

## Starts a game others can join. Returns what went wrong, or "".
func host(username: String, at_port := PORT, bind_ip := "*") -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	# (Room for a few more than play, to tell them that it is full.)
	if peer.create_server(at_port, MAX_PLAYERS + 4) != OK:
		return "Could not open port %d. Is another game using it?" % at_port
	multiplayer.multiplayer_peer = peer
	peer.refuse_new_connections = true  # until open_door()
	port = at_port
	state = State.HOST
	_add_to_roster(1, clean_name(username))
	if use_router:
		if router == null:
			router = RouterPort.new()
			add_child(router)
		router.open(port)
	return ""


## Host: the restaurant is there, others may come in.
func open_door() -> void:
	multiplayer.multiplayer_peer.refuse_new_connections = false


## Goes to somebody's game: `joined` or `ended` tells how it went. Returns
## what is wrong with the address, or "".
func join(username: String, address: String, default_port := PORT) -> String:
	leave()
	var at := split_address(address, default_port)
	if at.is_empty():
		return "Type the host's address first."
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(at[0], at[1]) != OK:
		return "Could not find \"%s\"." % at[0]
	multiplayer.multiplayer_peer = peer
	_my_name = clean_name(username)
	state = State.JOINING
	_join_left = JOIN_TIMEOUT
	_host_clock = INF
	return ""


func leave() -> void:
	if state == State.OFF:
		return
	state = State.OFF
	roster.clear()
	_welcome.clear()
	_poses.clear()
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## Leaves the game, and says why in the menu.
func quit_because(why: String) -> void:
	_end(why)


func _end(why: String) -> void:
	if state == State.OFF or _ending:
		return
	_ending = true
	# (Not from inside the network's own turn, which is still using it.)
	_finish.call_deferred(why, state == State.GUEST)


func _finish(why: String, in_game: bool) -> void:
	_ending = false
	leave()
	if in_game:
		message = why
		get_tree().change_scene_to_file(MAIN_MENU)
	ended.emit(why)


## "1.2.3.4", "1.2.3.4:25001", "name.net", "[::1]:25001" -> [host, port], or
## [] when there is nothing there.
static func split_address(address: String, default_port: int) -> Array:
	var text := address.strip_edges()
	var at := default_port
	var colon := text.rfind(":")
	if text.begins_with("["):
		var close := text.find("]")
		if colon > close and text.substr(colon + 1).is_valid_int():
			at = text.substr(colon + 1).to_int()
		text = text.substr(1, close - 1)
	elif text.count(":") == 1:
		if text.substr(colon + 1).is_valid_int():
			at = text.substr(colon + 1).to_int()
		text = text.substr(0, colon)
	if text == "" or at < 1 or at > 65535:
		return []
	return [text, at]


static func clean_name(username: String) -> String:
	var text := username.strip_escapes().strip_edges().left(NAME_LENGTH)
	return text if text != "" else "Cook"


# --- coming in ----------------------------------------------------------------
# Before a game may call anything here it says who it is and the host says
# yes or no, in plain bytes, so games of different versions understand it.

func _on_authenticating(id: int) -> void:
	var peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
	if peer:
		peer.set_timeout(0, LOST_AFTER / 2, LOST_AFTER)
		# Left alone, ENet throws unreliable packets away as soon as answers
		# take a little longer than before, up to all of them for a second:
		# players and things then stood still and jumped.
		peer.throttle_configure(1000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
	if state == State.JOINING:
		_send_auth(id, {"protocol": protocol, "name": _my_name})


func _on_auth(id: int, data: PackedByteArray) -> void:
	var said: Variant = bytes_to_var(data) if data.size() < 1000 else null
	if not said is Dictionary:
		return
	if state == State.HOST:
		if _welcome.has(id):
			return
		var no := ""
		if not said.get("protocol") is int or said["protocol"] != protocol:
			no = "The host has another version of the game."
		elif roster.size() + _welcome.size() >= MAX_PLAYERS:
			no = "The game is full (%d players)." % MAX_PLAYERS
		_send_auth(id, {"no": no})
		if no == "":
			_welcome[id] = clean_name(str(said.get("name", "")))
			(multiplayer as SceneMultiplayer).complete_auth(id)
	elif state == State.JOINING:
		var no := str(said.get("no", ""))
		if no == "":
			(multiplayer as SceneMultiplayer).complete_auth(id)
		else:
			_end(no)


func _send_auth(id: int, what: Dictionary) -> void:
	(multiplayer as SceneMultiplayer).send_auth(id, var_to_bytes(what))


func _on_connected(id: int) -> void:
	if state == State.HOST:
		var who: String = _welcome.get(id, "Cook")
		_welcome.erase(id)
		_add_to_roster(id, who)


func _on_disconnected(id: int) -> void:
	_welcome.erase(id)
	if state == State.HOST and roster.erase(id):
		_poses.erase(id)
		_news = true
		roster_changed.emit()


## Host: each player gets a uniform nobody else has, and a place to start.
func _add_to_roster(id: int, username: String) -> void:
	var skins: Array[String] = []
	var spot := 0
	for i in range(1, Player.STAFF_SKINS + 1):
		skins.append("%dstaff" % i)
	for other: Dictionary in roster.values():
		skins.erase(other["skin"])
	while roster.values().any(func(other): return other["spot"] == spot):
		spot += 1
	var skin: String = skins.pick_random() if not skins.is_empty() else Player.random_skin("")
	if Player.random_skin(username) == username:
		skin = username  # (the author's own)
	roster[id] = {"name": username, "skin": skin, "spot": spot}
	_news = true
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _send_roster(all: Dictionary) -> void:
	if state != State.JOINING and state != State.GUEST:
		return
	roster = all
	if state == State.JOINING and roster.has(multiplayer.get_unique_id()):
		state = State.GUEST
		joined.emit()
	roster_changed.emit()


# --- the time -----------------------------------------------------------------

static func now() -> int:
	return Time.get_ticks_msec()


## Guest: news came in that the host sent at `time` by its own clock.
func heard_host(time: int) -> void:
	_host_clock = minf(_host_clock + PoseTrail.CATCH_UP, now() - time)


## Guest: the time in the host's game that is shown here: a moment ago, so
## that what happened until then has arrived.
func shown_time() -> float:
	return now() - _host_clock - PoseTrail.BEHIND


# --- where everybody is -------------------------------------------------------

## Tells the others where this player is and what they are doing. The host
## sends everybody's at once.
func tell_pose(pose: Array) -> void:
	if state == State.GUEST:
		_send_pose.rpc_id(1, pose)
	elif state == State.HOST:
		_poses[1] = pose
		_send_poses.rpc(now(), _poses)
		_poses.clear()


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _send_pose(pose: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if state == State.HOST and roster.has(id) and Player.is_pose(pose):
		_poses[id] = pose
		posed.emit(id, pose)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _send_poses(time: int, all: Dictionary) -> void:
	if state != State.GUEST:
		return
	heard_host(time)
	for id in all:
		if id is int and id != multiplayer.get_unique_id() and roster.has(id) and Player.is_pose(all[id]):
			posed.emit(id, all[id])


# --- addresses ----------------------------------------------------------------

## What the host can tell friends: [[where it works, address], ...].
func addresses() -> Array:
	var list := []
	if router and router.state == RouterPort.State.OPEN:
		list.append(["Internet", _with_port(router.address)])
	for ip in IP.get_local_addresses():
		var kind := kind_of_address(ip)
		if kind != "":
			list.append([kind, _with_port(ip)])
	return list


func _with_port(ip: String) -> String:
	return ip if port == PORT else "%s:%d" % [ip, port]


## Which friends can use this address of the computer; "" for none.
static func kind_of_address(ip: String) -> String:
	if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254."):
		return ""
	if ip.begins_with("26."):
		return "Radmin VPN"
	if ip.begins_with("25."):
		return "Hamachi"
	return "Same network"
