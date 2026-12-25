class_name SharedWorld
extends Node
## Keeps the loose things (food, plates, boxes, tips, extinguishers, the
## notepad), the customers, the rats, the delivery truck, fire, the kitchen's
## fixtures (the register, the monitor, the tables, the clock) and what is
## drawn the same in every game of an online match.
##
## The host's game is the real one: only there things fall, stick together,
## cook, and are made and removed. The guests' things are pictures, moved
## along the way they went in the host's game, a moment ago
## (Net.shown_time), and changed to look the way they look there
## (UnityComponent.look). What the host tells is of two kinds:
##   - where things are that move, 30 times a second; some of it may get lost;
##   - what happened (Happening), which always arrives, in the right order.
##
## A guest's own hands do not wait for the host: what they pick up comes
## along at once, and what they let go of falls at once, while the host is
## asked (_ask_grab, _ask_let_go). When somebody else was first, the hand
## lets go again. What a guest draws shows at once too.

enum Happening { NEW, GONE, HELD, LET_GO, STUCK, REST, LOOK, FIXTURE, ARMS, DRAWN, TORN, PICTURE }

const TELL_EVERY := 2  ## physics steps between telling where things are
const PEOPLE_EVERY := 4  ## (people walk steadily, and there are many)
const LOOK_EVERY := 6  ## physics steps between looking whether a thing has changed
const MOVED := 0.002  ## less than this (or this many radians) is lying still
const TURNED := 0.004
const STILL_FOR := 4  ## times in a row a thing is still before it is told to rest
const PACKET_THINGS := 50  ## in one packet, so it is not cut in pieces on the way
const REACH := 14.0  ## how far from a player their hands can be believed to be
const GUESS_AT_MOST := 2.5  ## seconds a guest lets a thing it let go of fall by itself
const SMOOTH := 0.12  ## seconds in which a thing that is off slides to its place
const OPENED_BOX := "opened box"  ## (these two are put together by scripts, not scenes)
const BIG_FIRE := "big fire"
const WHITEBOARD := 0  ## in place of the id of a thing that is drawn on


## One loose thing, or a customer, a rat, a truck or a big fire.
class Thing:
	var id := 0
	var body: Node3D
	var what := ""  ## the scene it is made of; "" when it came with the level
	var stuck := false  ## to another thing, which it goes along with
	var stays := false  ## where it is, for good (a big fire)
	var parts: Array[UnityComponent] = []  ## those with a look()
	# The host's:
	var told := Transform3D()  ## where the guests think it is
	var still := 0
	var looks: Array = []  ## of its parts, as the guests know them
	# The guests':
	var trail := BodyTrail.new()
	var off := Vector3.ZERO  ## how far from its place it is shown
	var off_turn := Quaternion.IDENTITY
	var guess := -1.0  ## seconds it has been falling by itself, -1: it is not
	var host_let_go := false  ## and the host's has begun to fall as well


## A line drawn by the player here.
class Stroke:
	var on := 0  ## the thing, or WHITEBOARD
	var ink := 0
	var points := PackedInt32Array()  ## (Drawing.to_int)


static var me: SharedWorld

var game: Node  ## Game: has the players
var things := {}  ## id -> Thing
var fixtures: Array[UnityComponent] = []  ## parts of the level itself with a look()
var board: Whiteboard
var synced := false  ## guest: has got the host's world

var _next_id := 1
var _from_level := 0
var _step := 0
var _drawn: Array[Stroke] = []  ## here, and not told yet
# The host's:
var _guests: Array[int] = []  ## who has their level ready to follow this one
var _news: Array = []
var _untold := {}  ## guest -> [[time, news], ...] to be told, once they can be heard
var _fixture_looks: Array = []
var _arms_on_fire := {}  ## player id -> [left, right] (also what a guest was told)
var _appeared: Array[Node3D] = []
var _stuck: Array = []  ## every STUCK happening so far, for who comes later
# The guests':
var _coming: Array = []  ## [[time, happening], ...] not shown yet
var _moving := {}  ## id -> Thing that is not at rest
var _noticing := {}  ## the areas that go on noticing what comes in, for sounds and bubbles
var _empty_handed: Array = []  ## [[id, player, side], ...]: held by who is not in sight yet
var _unsure := {}  ## id -> [Stroke, ...] drawn here, that the host has not told back yet
var _new_pages: Array = []  ## [[page, side], ...] torn off here, without an id from the host yet


func _enter_tree() -> void:
	me = self


func _exit_tree() -> void:
	if me == self:
		me = null


## Call once the level is as it starts, before anything is picked up. The
## things in it are numbered in the order they are in: the same everywhere.
func begin(in_game: Node, level: Node) -> void:
	game = in_game
	board = level.find_child("Whiteboard", false, false) as Whiteboard
	for body: RigidBody3D in level.find_children("*", "RigidBody3D", true, false):
		if _is_loose_thing(body):
			_add(body, "")
	_from_level = _next_id - 1
	for part in _parts_of(level):
		if not things.values().any(func(thing): return thing.parts.has(part)):
			fixtures.append(part)
			_fixture_looks.append(part.look())
	get_tree().node_added.connect(_on_node_added)
	if Net.is_guest():
		var nodes := game.find_children("*", "", true, false)
		for node in nodes:
			if node is UnityComponent and node.notices_for_show() and node.trigger_area():
				_noticing[node.trigger_area()] = true
		for node in nodes:
			_make_picture(node)
		_ready_for_world.rpc_id(1)
	else:
		Net.me.roster_changed.connect(_on_roster_changed)


func _on_roster_changed() -> void:
	_guests = _guests.filter(func(id): return Net.me.roster.has(id))
	for id in _untold.keys():
		if not _guests.has(id):
			_untold.erase(id)


static func _is_loose_thing(node: Node) -> bool:
	return node is RigidBody3D and Player.PICKUP_GROUPS.any(func(g): return node.is_in_group(g))


## What is shared as a thing: what can be picked up (rats too), people,
## trucks and big fires. (A small fire goes with what burns: Flamable.look.)
static func _is_shared(node: Node) -> bool:
	return _is_loose_thing(node) or FireAnimate.is_big_fire(node) \
		or node is Node3D and node.scene_file_path in [SpawnNPC.NPC_SCENE, Computer.TRUCK]


static func _parts_of(node: Node) -> Array[UnityComponent]:
	var parts: Array[UnityComponent] = []
	for child in node.find_children("*", "Node", true, false):
		if child is UnityComponent and child.look() != null:
			parts.append(child)
	return parts


static func thing_of(body: Node) -> int:
	return body.get_meta("thing", 0)


func _add(body: Node3D, what: String) -> Thing:
	var thing := Thing.new()
	thing.id = _next_id
	_next_id += 1
	thing.body = body
	thing.what = what
	thing.stays = what == BIG_FIRE
	thing.told = _place(body)
	thing.parts = _parts_of(body)
	for part in thing.parts:
		# (What is new is told about once, whatever it looks like.)
		thing.looks.append(part.look() if what == "" else null)
	body.set_meta("thing", thing.id)
	things[thing.id] = thing
	return thing


static func _place(body: Node3D) -> Transform3D:
	return Transform3D(body.global_basis.orthonormalized(), body.global_position)


func _on_node_added(node: Node) -> void:
	if Net.is_guest():
		_make_picture(node)
	elif _is_shared(node) and not node.has_meta("thing"):
		_appeared.append(node)  # (who made it still has to put it in its place)


## A guest's level only shows: nothing in it falls, cooks or notices anything.
func _make_picture(node: Node) -> void:
	if node is UnityComponent and not node.is_for_show():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	elif node is Area3D and not _noticing.has(node):
		node.set_deferred("monitoring", false)
	elif node is RigidBody3D and _is_shared(node):
		node.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		node.freeze = true


func _physics_process(delta: float) -> void:
	_step += 1
	if _step % TELL_EVERY == 0 and (Net.hosting() or synced and not Net.is_silent(1)):
		_tell_drawn()
	if Net.hosting():
		_look_for_changes()
		_tell_happenings()
		if _step % TELL_EVERY == 0:
			_tell_places()
	elif Net.is_guest() and synced:
		_show(delta)


# --- the host tells -----------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _ready_for_world() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not Net.hosting() or not Net.me.roster.has(id) or _guests.has(id):
		return
	_tell_drawn()
	_tell_happenings()  # (what is new so far is in the world already)
	var gone: Array[int] = []
	var made: Array = []
	var held: Array = []
	var places := {}
	var looks := {}
	var pictures := {}
	if board:
		pictures[WHITEBOARD] = board.drawing.packed()
	for i in range(1, _from_level + 1):
		if not things.has(i):
			gone.append(i)
	for thing: Thing in things.values():
		if thing.what != "":
			made.append([thing.id, thing.what])
		if not thing.stuck:
			places[thing.id] = _place(thing.body)
		if not thing.looks.is_empty():
			looks[thing.id] = thing.looks
		if _drawing(thing.id):
			pictures[thing.id] = _drawing(thing.id).packed()
		var arm := _arm_holding(thing.body)
		if arm:
			held.append([thing.id, _player_id(arm.player), arm.side])
	_stuck = _stuck.filter(func(s): return things.has(s[1]) and things.has(s[2]))
	_receive_world.rpc_id(id, Net.now(), {"from_level": _from_level, "gone": gone, "made": made, "stuck": _stuck,
			"places": places, "held": held, "looks": looks, "fixtures": _fixture_looks, "arms": _arms_on_fire, "pictures": pictures})
	_guests.append(id)


func _tell_happenings() -> void:
	for body in _appeared:
		if is_instance_valid(body) and body.is_inside_tree() and not body.has_meta("thing"):
			_announce(body)
	_appeared.clear()
	for thing: Thing in things.values():
		if not is_instance_valid(thing.body) or thing.body.is_queued_for_deletion():
			things.erase(thing.id)
			_news.append([Happening.GONE, thing.id])
	if not _news.is_empty():
		for id in _guests:
			_untold.get_or_add(id, []).append([Net.now(), _news])
		_news = []
	for id in _untold.keys():
		if not Net.is_silent(id):
			_receive_happenings.rpc_id(id, _untold[id])
			_untold.erase(id)


## What has cooked, got dirty, earned money... since it was last told. Not
## everything every time.
func _look_for_changes() -> void:
	for thing: Thing in things.values():
		if (thing.id + _step) % LOOK_EVERY != 0 or not is_instance_valid(thing.body):
			continue
		for i in thing.parts.size():
			var now: Variant = thing.parts[i].look() if is_instance_valid(thing.parts[i]) else thing.looks[i]
			if now != thing.looks[i]:
				thing.looks[i] = now
				_news.append([Happening.LOOK, thing.id, i, now])
	if _step % LOOK_EVERY == 0:
		for i in fixtures.size():
			var now: Variant = fixtures[i].look()
			if now != _fixture_looks[i]:
				_fixture_looks[i] = now
				_news.append([Happening.FIXTURE, i, now])
		var arms := {}
		for id in game.players:
			arms[id] = [game.players[id].left_arm, game.players[id].right_arm].map(func(arm): return arm.fire().is_on_fire)
		if arms != _arms_on_fire:
			_arms_on_fire = arms
			_news.append([Happening.ARMS, arms])


func _announce(body: Node3D) -> void:
	var thing := _add(body, BIG_FIRE if FireAnimate.is_big_fire(body) else body.scene_file_path if body.scene_file_path != "" else OPENED_BOX)
	_news.append([Happening.NEW, thing.id, thing.what, thing.told])


func _tell_places() -> void:
	var packet := StreamPeerBuffer.new()
	var count := 0
	for thing: Thing in things.values():
		if thing.what == SpawnNPC.NPC_SCENE and _step % PEOPLE_EVERY != 0:
			continue
		if thing.stuck or thing.stays or (thing.still > STILL_FOR and thing.body is RigidBody3D and thing.body.sleeping) or thing.body.has_meta("held_by"):
			continue
		var place := _place(thing.body)
		if place.origin.distance_to(thing.told.origin) < MOVED \
				and place.basis.get_rotation_quaternion().angle_to(thing.told.basis.get_rotation_quaternion()) < TURNED:
			thing.still += 1
			if thing.still == STILL_FOR:
				thing.told = place
				_news.append([Happening.REST, thing.id, place])
			continue
		thing.still = 0
		thing.told = place
		if count == 0:
			packet.put_u32(Net.now())
		_put_place(packet, thing.id, place)
		count += 1
		if count == PACKET_THINGS:
			_send_places(packet)
			packet = StreamPeerBuffer.new()
			count = 0
	if count > 0:
		_send_places(packet)


func _send_places(packet: StreamPeerBuffer) -> void:
	for id in _guests:
		_receive_places.rpc_id(id, packet.data_array)


static func _put_place(packet: StreamPeerBuffer, id: int, place: Transform3D) -> void:
	var turn := place.basis.get_rotation_quaternion()
	packet.put_u16(id)
	for i in 3:
		packet.put_float(place.origin[i])
	for part in [turn.x, turn.y, turn.z, turn.w]:
		packet.put_16(roundi(part * 32767.0))


static func _get_place(packet: StreamPeerBuffer) -> Transform3D:
	var origin := Vector3(packet.get_float(), packet.get_float(), packet.get_float())
	var turn := Quaternion(packet.get_16(), packet.get_16(), packet.get_16(), packet.get_16())
	return Transform3D(Basis(turn.normalized()) if turn.length_squared() > 0.0 else Basis(), origin)


# --- hands --------------------------------------------------------------------

## An arm took hold of its `held`.
static func grabbed(arm: PlayerArm) -> void:
	if me == null:
		return
	if Net.hosting():
		if not arm.held.has_meta("thing"):
			me._announce(arm.held)
		me._news.append([Happening.HELD, thing_of(arm.held), me._player_id(arm.player), arm.side])
	elif arm.player.is_local:
		var thing: Thing = me.things.get(thing_of(arm.held))
		if thing:
			thing.guess = -1.0
			me._ask_grab.rpc_id(1, thing.id, arm.side)


## An arm put `body` down where it is now.
static func let_go(arm: PlayerArm, body: RigidBody3D) -> void:
	if me == null or not me.things.has(thing_of(body)):
		return
	var thing: Thing = me.things[thing_of(body)]
	if Net.hosting():
		thing.told = _place(body)
		thing.still = 0
		me._news.append([Happening.LET_GO, thing.id, thing.told])
	elif arm.player.is_local:
		me._let_fall(thing, arm.side)


## Guest: this player's hand on this side let go of the thing.
func _let_fall(thing: Thing, side: int) -> void:
	_ask_let_go.rpc_id(1, thing.id, side, _place(thing.body))
	thing.guess = 0.0
	thing.host_let_go = false
	thing.off = Vector3.ZERO
	thing.off_turn = Quaternion.IDENTITY
	_moving[thing.id] = thing
	thing.body.freeze = false
	# (A page that waited for its id still has the speed of its way to the hand.)
	thing.body.linear_velocity = Vector3.ZERO
	thing.body.angular_velocity = Vector3.ZERO


## `body` became a fixed part of `owner` (UnityComponent.attach_body_to).
static func stuck_to(body: RigidBody3D, owner: RigidBody3D, visual_parent: Node3D) -> void:
	if me == null or not Net.hosting():
		return
	for b in [owner, body]:
		if not b.has_meta("thing"):
			me._announce(b)
	var thing: Thing = me.things[thing_of(body)]
	thing.stuck = true
	var news := [Happening.STUCK, thing.id, thing_of(owner), str(owner.get_path_to(visual_parent)),
			_place(owner).affine_inverse() * _place(body)]
	me._stuck.append(news)
	me._news.append(news)


@rpc("any_peer", "call_remote", "reliable")
func _ask_grab(id: int, side: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	var arm := _arm_of(from, side)
	var thing: Thing = things.get(id)
	if not Net.hosting():
		return
	if arm == null or arm.held or thing == null or thing.stuck or not is_instance_valid(thing.body) \
			or thing.body.is_queued_for_deletion() or thing.body.has_meta("held_by") or not _can_be_picked_up(thing.body) \
			or thing.body.global_position.distance_to(arm.player.global_position) > REACH:
		_refuse_grab.rpc_id(from, id)
		return
	arm.grab(thing.body)


@rpc("any_peer", "call_remote", "reliable")
func _ask_let_go(id: int, side: int, place: Transform3D) -> void:
	var arm := _arm_of(multiplayer.get_remote_sender_id(), side)
	if not Net.hosting() or arm == null or not is_instance_valid(arm.held) or thing_of(arm.held) != id:
		return
	if place.is_finite() and place.origin.distance_to(arm.player.global_position) < REACH:
		arm.put_down(Transform3D(place.basis.orthonormalized(), place.origin))
	else:
		arm.drop()


## (What a rat runs off with cannot be: it has no layer for a hand to find.)
static func _can_be_picked_up(body: Node3D) -> bool:
	return _is_loose_thing(body) and body.collision_layer != 0


## A guest's hand pushed a button of a fixture (the monitor).
static func ask_press(fixture: UnityComponent, button: String) -> void:
	if me:
		me._ask_press.rpc_id(1, me.fixtures.find(fixture), button)


@rpc("any_peer", "call_remote", "reliable")
func _ask_press(fixture: int, button: String) -> void:
	var player: Player = game.players.get(multiplayer.get_remote_sender_id())
	var computer := fixtures[fixture] as Computer if fixture >= 0 and fixture < fixtures.size() else null
	if Net.hosting() and player and computer and computer.has_button(button) \
			and player.global_position.distance_to(computer.monitor.global_position) < REACH:
		computer.press(button)


## Somebody else was first, or it is not there any more.
@rpc("authority", "call_remote", "reliable")
func _refuse_grab(id: int) -> void:
	var thing: Thing = things.get(id)
	if thing == null or not is_instance_valid(thing.body):
		return
	var arm := _arm_holding(thing.body)
	if arm and not arm.player.is_local:
		return  # (there is the one who was first)
	if arm:
		arm.lose_hold()
	_follow_host(thing)


func _player_id(player: Player) -> int:
	return game.players.find_key(player) if game.players.values().has(player) else 0


func _arm_of(player_id: int, side: int) -> PlayerArm:
	var player: Player = game.players.get(player_id)
	return null if player == null else player.left_arm if side < 0 else player.right_arm


static func _arm_holding(body: Node) -> PlayerArm:
	var arm: Variant = body.get_meta("held_by") if body.has_meta("held_by") else null
	return arm if is_instance_valid(arm) and arm is PlayerArm else null


# --- drawings -----------------------------------------------------------------
# All games draw the same strokes in the order the host got them in, so the
# pictures are the same to the pixel. A guest's own strokes are there before
# their turn: when somebody else's come first, they are drawn over them again
# (_unsure), as they will be in the host's game.

## The player here drew a line on `drawing`.
static func drew(drawing: Drawing, ink: int, from: Vector2i, to: Vector2i) -> void:
	if me == null or me._drawing(thing_of(drawing.on)) != drawing:
		return
	var stroke: Stroke = null if me._drawn.is_empty() else me._drawn[-1]
	if stroke == null or stroke.on != thing_of(drawing.on) or stroke.ink != ink or stroke.points[-1] != Drawing.to_int(from) \
			or stroke.points.size() >= Drawing.MOST_POINTS:
		stroke = me._begin_stroke(thing_of(drawing.on), ink)
		me._drawn.append(stroke)
		stroke.points.append(Drawing.to_int(from))
	if to != from:
		stroke.points.append(Drawing.to_int(to))


func _begin_stroke(on: int, ink: int) -> Stroke:
	var stroke := Stroke.new()
	stroke.on = on
	stroke.ink = ink
	if Net.is_guest():
		_unsure.get_or_add(on, []).append(stroke)
	return stroke


## The sink washed `drawing` clean.
static func wiped(drawing: Drawing) -> void:
	if me and Net.hosting():
		me._tell_drawn()
		me._news.append([Happening.DRAWN, thing_of(drawing.on), 1, Drawing.WIPE, PackedInt32Array()])


## The page of `pad` was torn off and is now `page`, which `arm` takes next.
## (A guest's page is there at once; the host makes it as well, and tells its id.)
static func tore(pad: RigidBody3D, page: RigidBody3D, arm: PlayerArm) -> void:
	if me == null:
		return
	me._tell_drawn()
	if Net.hosting():
		me._announce(page)
		me._news.append([Happening.TORN, thing_of(page), thing_of(pad), me._player_id(arm.player)])
	else:
		me._begin_stroke(thing_of(pad), Drawing.WIPE)
		me._new_pages.append([page, arm.side])
		me._ask_tear.rpc_id(1, thing_of(pad), arm.side, _place(page))


func _tell_drawn() -> void:
	for stroke in _drawn:
		if Net.hosting():
			_news.append([Happening.DRAWN, stroke.on, 1, stroke.ink, stroke.points])
		else:
			_ask_draw.rpc_id(1, stroke.on, stroke.ink, stroke.points)
	_drawn.clear()


@rpc("any_peer", "call_remote", "reliable")
func _ask_draw(on: int, ink: int, points: PackedInt32Array) -> void:
	var drawing := _drawing(on)
	if not Net.hosting() or drawing == null or ink < 0 or ink >= drawing.inks.size() \
			or points.is_empty() or points.size() > Drawing.MOST_POINTS:
		return
	_tell_drawn()  # (what was drawn here before)
	_draw(on, ink, points)
	_news.append([Happening.DRAWN, on, multiplayer.get_remote_sender_id(), ink, points])


## `side` is the free hand, that takes the page.
@rpc("any_peer", "call_remote", "reliable")
func _ask_tear(pad: int, side: int, place: Transform3D) -> void:
	var from := multiplayer.get_remote_sender_id()
	var arm := _arm_of(from, side)
	if not Net.hosting() or arm == null:
		return
	var holder := _arm_holding(things[pad].body) if things.has(pad) and _drawing(pad) else null
	if holder and holder.player == arm.player and arm.held == null and ObjectUsable.of(holder.held) \
			and place.is_finite() and place.origin.distance_to(arm.player.global_position) < REACH:
		var page := DrawTexture.of(holder.held).tear_page(Transform3D(place.basis.orthonormalized(), place.origin))
		tore(holder.held, page, arm)
		_number_page.rpc_id(from, thing_of(page))
		arm.grab(page)
		return
	_number_page.rpc_id(from, 0)
	if _drawing(pad):
		_tell_drawn()
		_tell_happenings()
		_untold.get_or_add(from, []).append([Net.now(), [[Happening.PICTURE, pad, _drawing(pad).packed()]]])


## Guest: the page torn off here is this thing in the host's game (0: there it
## could not be torn off).
@rpc("authority", "call_remote", "reliable")
func _number_page(id: int) -> void:
	var page: RigidBody3D = _new_pages[0][0]
	var side: int = _new_pages[0][1]
	_new_pages.pop_front()
	var arm := _arm_holding(page)
	if id == 0:
		if arm:
			arm.lose_hold()
		page.queue_free()
		return
	var thing := Thing.new()
	thing.id = id
	thing.what = page.scene_file_path
	thing.body = page
	thing.trail.add(int(Net.me.shown_time()), _place(page), true)
	things[id] = thing
	page.set_meta("thing", id)
	# What became of it in the meantime:
	if arm == null:
		_let_fall(thing, side)
	elif arm.side != side:
		_ask_let_go.rpc_id(1, id, side, _place(page))
		grabbed(arm)


func _drawing(on: int) -> Drawing:
	if on == WHITEBOARD:
		return board.drawing if board else null
	var thing: Thing = things.get(on)
	var paper := DrawTexture.of(thing.body) if thing and is_instance_valid(thing.body) else null
	return paper.drawing if paper else null


## Draws what another player drew.
func _draw(on: int, ink: int, points: PackedInt32Array) -> void:
	var drawing := _drawing(on)
	drawing.stroke(ink, points)
	if on == WHITEBOARD:
		board.used_by_other(ink, drawing.to_point(points[-1]))


## Guest: something happened to a drawing in the host's game.
func _show_drawing(news: Array) -> void:
	var on: int = news[2] if news[0] == Happening.TORN else news[1]
	var drawing := _drawing(on)
	if drawing == null:
		return
	match news[0]:
		Happening.DRAWN when news[2] != Net.my_id():
			_draw(on, news[3], news[4])
		Happening.TORN when news[3] != Net.my_id():
			DrawTexture.of(things[on].body).move_page_to(things[news[1]].body)
		Happening.PICTURE:
			drawing.unpack(news[2])
			_unsure.get(on, []).pop_front()
		_:
			_unsure.get(on, []).pop_front()
			return
	for stroke: Stroke in _unsure.get(on, []):
		drawing.stroke(stroke.ink, stroke.points)


# --- the guests show ----------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _receive_world(time: int, world: Dictionary) -> void:
	if world["from_level"] != _from_level:
		Net.me.quit_because("The host's restaurant is not the same as this one.")
		return
	Net.me.heard_host(time)
	for id in world["gone"]:
		_happen([Happening.GONE, id], time)
	for new in world["made"]:
		_happen([Happening.NEW, new[0], new[1], world["places"].get(new[0], Transform3D())], time)
	for id in world["places"]:
		if things.has(id) and not things[id].stays:
			things[id].trail.add(time, world["places"][id], true)
			things[id].body.global_transform = world["places"][id]
	for news in world["stuck"]:
		_happen(news, time)
	for id in world["looks"]:
		for i in world["looks"][id].size():
			_happen([Happening.LOOK, id, i, world["looks"][id][i]], time)
	for i in world["fixtures"].size():
		_happen([Happening.FIXTURE, i, world["fixtures"][i]], time)
	_happen([Happening.ARMS, world["arms"]], time)
	for on in world["pictures"]:
		_happen([Happening.PICTURE, on, world["pictures"][on]], time)
	for hold in world["held"]:
		_happen([Happening.HELD] + hold, time)
	synced = true


@rpc("authority", "call_remote", "reliable")
func _receive_happenings(told: Array) -> void:
	for at_once in told:
		_expect(at_once[0], at_once[1])


func _expect(time: int, news: Array) -> void:
	Net.me.heard_host(time)
	for happening in news:
		_coming.append([time, happening])
		# Where it goes from here may be told before this is shown.
		if happening[0] == Happening.REST:
			_on_place(happening[1], time, happening[2], true)
		elif happening[0] == Happening.NEW and not things.has(happening[1]):
			var thing := Thing.new()
			thing.id = happening[1]
			thing.what = happening[2]
			thing.trail.add(time, happening[3], true)
			things[thing.id] = thing


@rpc("authority", "call_remote", "unreliable", 2)
func _receive_places(bytes: PackedByteArray) -> void:
	if not synced:
		return
	var packet := StreamPeerBuffer.new()
	packet.data_array = bytes
	var time := packet.get_u32()
	Net.me.heard_host(time, true)
	while packet.get_available_bytes() >= 22:
		var id := packet.get_u16()
		_on_place(id, time, _get_place(packet), false)


func _on_place(id: int, time: int, place: Transform3D, final: bool) -> void:
	var thing: Thing = things.get(id)
	if thing:
		thing.trail.add(time, place, final)
		_moving[id] = thing


func _show(delta: float) -> void:
	var now := Net.me.shown_time()
	while not _coming.is_empty() and _coming[0][0] <= now:
		var next: Array = _coming.pop_front()
		_happen(next[1], next[0])
	for hold in _empty_handed.duplicate():
		if _arm_of(hold[1], hold[2]):
			_empty_handed.erase(hold)
			_happen([Happening.HELD] + hold, 0)
	# (Again and again, as players come into sight at any time.)
	for id in _arms_on_fire:
		if game.players.has(id):
			game.players[id].left_arm.fire().show_look(_arms_on_fire[id][0])
			game.players[id].right_arm.fire().show_look(_arms_on_fire[id][1])
	for thing: Thing in _moving.values():
		if not is_instance_valid(thing.body) or thing.stuck or thing.stays or thing.body.has_meta("held_by"):
			_moving.erase(thing.id)
		elif thing.guess >= 0.0:
			_guess(thing, now, delta)
		else:
			_show_place(thing, now, delta)


## Moves a thing along its way in the host's game.
func _show_place(thing: Thing, now: float, delta: float) -> void:
	if thing.trail.is_empty():
		return
	var place := thing.trail.at(now)
	var rest := thing.trail.is_over(now)
	var left := exp(-delta / SMOOTH)
	thing.off *= left
	thing.off_turn = Quaternion.IDENTITY.slerp(thing.off_turn, left)
	if rest and thing.off.length() < 0.01 and thing.off_turn.get_angle() < 0.02:
		_moving.erase(thing.id)
	else:
		place = Transform3D(Basis(thing.off_turn) * place.basis, place.origin + thing.off)
	thing.body.global_transform = place


## A thing this player let go of falls by itself until the host's, which
## began a little later, lies still too: at about the same place.
func _guess(thing: Thing, now: float, delta: float) -> void:
	thing.guess += delta
	if thing.host_let_go and (thing.guess > GUESS_AT_MOST or thing.trail.is_over(now)):
		_follow_host(thing)


## From where it is shown now, the thing slides over to its place in the
## host's game.
func _follow_host(thing: Thing) -> void:
	thing.guess = -1.0
	if thing.body is RigidBody3D:
		thing.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		thing.body.freeze = true
	if thing.trail.is_empty():
		return
	var shown := _place(thing.body)
	var place := thing.trail.at(Net.me.shown_time())
	thing.off = shown.origin - place.origin
	thing.off_turn = (shown.basis * place.basis.inverse()).get_rotation_quaternion()
	_moving[thing.id] = thing


## Makes something that happened in the host's game at `time` happen here.
func _happen(news: Array, time: int) -> void:
	if news[0] == Happening.FIXTURE:
		if news[1] < fixtures.size() and news[2] != null:
			fixtures[news[1]].show_look(news[2])
		return
	if news[0] == Happening.ARMS:
		_arms_on_fire = news[1]
		return
	if news[0] in [Happening.DRAWN, Happening.TORN, Happening.PICTURE]:
		_show_drawing(news)
		return
	var thing: Thing = things.get(news[1])
	if news[0] == Happening.NEW:
		_make(news[1], news[2], news[3], time)
		return
	if news[0] == Happening.GONE:
		things.erase(news[1])
		_moving.erase(news[1])
		_unsure.erase(news[1])
	if thing == null or not is_instance_valid(thing.body):
		return
	match news[0]:
		Happening.GONE:
			_forget_hold(thing)
			if thing.stays:
				FireAnimate.of(thing.body).put_out()  # (its smoke drifts away)
			else:
				UnityComponent.destroy_attached(thing.body)
		Happening.LOOK:
			if news[2] < thing.parts.size() and news[3] != null:
				thing.parts[news[2]].show_look(news[3])
		Happening.HELD:
			_show_held(thing, news[2], news[3])
		Happening.LET_GO:
			_forget_hold(thing)
			thing.trail.start(time, news[2])
			thing.host_let_go = true
			var arm := _arm_holding(thing.body)
			if arm and arm.player.is_local:
				return  # (picked up again already)
			if arm:
				arm.lose_hold()
			if thing.guess < 0.0:
				_follow_host(thing)
		Happening.STUCK:
			var owner: Thing = things.get(news[2])
			var arm := _arm_holding(thing.body)
			if owner == null or not is_instance_valid(owner.body) or thing.stuck:
				return
			if arm:
				arm.lose_hold()
			thing.stuck = true
			thing.guess = -1.0
			thing.body.global_transform = _place(owner.body) * (news[4] as Transform3D)
			var parent := owner.body.get_node_or_null(NodePath(news[3])) as Node3D
			UnityComponent.attach_body_to(thing.body, owner.body, parent if parent else owner.body as Node3D)


func _show_held(thing: Thing, player_id: int, side: int) -> void:
	_forget_hold(thing)
	if player_id == Net.my_id():
		thing.host_let_go = false
		return  # (these hands did not wait to be told)
	var arm := _arm_of(player_id, side)
	if arm == null:
		_empty_handed.append([thing.id, player_id, side])
		return
	var before := _arm_holding(thing.body)
	if before == arm:
		return
	if before:
		before.lose_hold()
	if arm.held:
		arm.lose_hold()
	thing.guess = -1.0
	thing.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	thing.body.freeze = true
	arm.grab(thing.body)


func _forget_hold(thing: Thing) -> void:
	_empty_handed = _empty_handed.filter(func(hold): return hold[0] != thing.id)


func _make(id: int, what: String, place: Transform3D, time: int) -> void:
	var thing: Thing = things.get(id)
	if thing and is_instance_valid(thing.body):
		return  # (a page torn off here)
	if thing == null:
		thing = Thing.new()
		thing.id = id
		thing.what = what
		thing.trail.add(time, place, true)
		things[id] = thing
	var body: Node3D
	if what == OPENED_BOX:
		body = Box.make_opened_box()
	elif what == BIG_FIRE:
		thing.stays = true
		body = FireAnimate.make_big_fire()
	elif what.begins_with("res://assets/") and ResourceLoader.exists(what, "PackedScene"):
		body = (load(what) as PackedScene).instantiate() as Node3D
	if body == null:
		push_warning("The host has something this game does not know: %s" % what)
		return
	body.set_meta("thing", id)
	thing.body = body
	_moving[id] = thing
	if thing.stays:
		body.position = place.origin
	else:
		body.transform = place
	game.add_child(body, true)
	thing.parts = _parts_of(body)
	if what == OPENED_BOX:
		Box.start_opening(body)
