class_name NPC
extends UnityComponent
## Port of NPC.cs: a customer (or a passer-by). It walks to the restaurant
## entrance (routes come from the navigation mesh, see Nav; the original
## waypoint graph is the fallback), gathers a group, finds a free table, sits at
## its seat and orders; once served (or after waiting too long) the group
## leaves through one of the exits and despawns.

enum Wants { TO_EXIT_SCENE, TO_ENTER, TO_FIND_SEAT, TO_GET_TO_SEAT, TO_GET_MENU, TO_LEAVE, TO_EAT, TO_IDLE }

const NODE_REACHED := 10.0  ## waypoint reached (outside)
const SEAT_NODE_REACHED := 3.0  ## waypoint reached on the way to the seat
const CORNER_REACHED := 3.0  ## navigation mesh corner reached, if the way on is clear
const CORNER_CLOSE := 0.75  ## navigation mesh corner reached, whatever
## Passers-by go down the street in front of the restaurant (as the original
## waypoints led them), through a random point of it, unless that makes the
## walk more than STREET_DETOUR times longer. The street, from the original
## "!NavigationGraph" nodes there: x -60..60, z -80..-70.
const STREET_MIN := Vector2(-60.0, -80.0)
const STREET_MAX := Vector2(60.0, -70.0)
const STREET_DETOUR := 1.5
const STREET_REACHED := 6.0
const SEAT_REACHED := 1.0
const MAX_WAITING := 6  ## customers queueing at the entrance at most
const UNSAFE_DISTANCE := 7.0  ## keep this far from "!AvoidNodes"
const FOLLOW_WEIGHT := 1.0
const AVOID_NODES_WEIGHT := 0.6
const STUCK_CHECK_DELAY := 5.0
const MENU_WAIT := 120.0
const FOOD_WAIT := 400.0
const GROUP_RADIUS := 40.0
const BASE_SPEED := 7.0  ## walking speed in units/s, before the random factor (x0.9-1.5)
## Unity layer of NPCs. As in the original collision matrix, NPCs do not
## collide with each other (bumping made crowds jam in the street); the soft
## push in _separate_npcs keeps them from overlapping much.
const NPC_LAYER := 13
const STEER_GAIN := 6.0  ## how fast the velocity follows the wanted velocity
const TURN_SPEED := 8.0
const SIT_ANYWAY_DISTANCE := 5.0  ## sit if this close and not getting closer...
const SIT_ANYWAY_AFTER := 1.5  ## ...for this many seconds
const GROUP_WAIT_MIN := 2.0
const GROUP_WAIT_MAX := 4.0
## Keep this far from other NPCs (SeparateFlock in the original, unused there).
const NPC_SEPARATION_DISTANCE := 3.0
const NPC_SEPARATION_WEIGHT := 0.8
## Stuck in a crowd for this long: walk through other NPCs for a moment, like
## the original moving a stuck NPC to the "NPCnoCollisions" layer (16).
const CROWD_STUCK_AFTER := 2.0
const GHOST_TIME := 3.0
const GHOST_LAYER := 16
## A served customer waits this long for the rest of the group, then leaves.
const GROUP_LEAVE_WAIT := 20.0
## Still stuck after walking through people, this close to the seat: sit.
const SIT_WHEN_STUCK_DISTANCE := 12.0
## Radius used to check that the body fits a way (the capsule is 1 wide).
const BODY_CLEARANCE := 0.9
## Not getting any closer to the seat for this long: sit down anyway.
const SIT_FALLBACK_AFTER := 8.0
const SKIN := "res://assets/Resources/skins/materials/%s.tres"
## Unity layers the NPC raycasts see through (NPC.layerMask and
## NPC.pathfindLayerMask): Player, InvisibleWall, NPC, Node, NodeBlockingWall.
const SIGHT_LAYERS_IGNORED: Array[int] = [8, 12, 13, 14, 16]
const PATHFIND_LAYERS_IGNORED: Array[int] = [8, 12, 14, 15, 16]
## (16 = NPCnoCollisions: NPCs passing through others, or seated.)

static var npcs_waiting := 0  ## Enterance.npcsWaiting
static var current_npcs := 0  ## SpawnNPC.currentNPCs
static var all: Array[NPC] = []

var currently_wants := Wants.TO_EXIT_SCENE
var previously_wanted := Wants.TO_EXIT_SCENE
var desired_group_size := 2
var my_npc_group: Array[NPC] = []
var my_npc_group_leader: NPC
var target_seat: TableNodes
var inside := false
var exit_node: Node3D
var path_to_follow: Array[Vector3] = []  ## corners still to walk through
var idle_time_min := 2.0
var idle_time_rand := 0.0
var idle_start_time := 0.0
var menu_wait_start_time := 0.0
var food_wait_start_time := 0.0

var body: RigidBody3D

var _graph: GraphScript
var _avoid_nodes: Array[Node3D] = []
var _bias := Vector3.ZERO  ## random offset from waypoints, so crowds spread out
var _on_mesh := false  ## path_to_follow comes from the navigation mesh
var _street_via = null  ## Vector3: the point of the front street still to pass
var _street_planned := false
var walk_speed := BASE_SPEED  ## units/s; groups share one pace
var _now := 0.0
var _last_stuck_check := 0.0
var _times_stuck := 0
var _closest_to_seat := INF
var _closest_to_seat_time := 0.0
var _stand_position := Vector3.ZERO
var _closest_to_waypoint := INF
var _closest_to_waypoint_time := 0.0
var _no_progress_count := 0
var _ghost_until := -1.0
var _leave_since := -1.0
var _seat_stuck_count := 0
var _seated_layer := 0
var _last_seat_progress := 0.0
var _seated_mask := 0
var _solid_layer := 0
var _solid_mask := 0


func _ready() -> void:
	body = owner_body()
	if body == null:
		set_physics_process(false)
		return
	all.append(self)
	body.set_meta("npc", self)
	idle_time_min = float(field("idleTimeMin", 2.0))
	desired_group_size = int(field("desiredGroupSize", desired_group_size))
	# Turning is done by the script; physics only moves the body.
	body.axis_lock_angular_x = true
	body.axis_lock_angular_z = true
	body.can_sleep = false  # forces alone do not wake a sleeping body
	# Contacts are read to slide along walls (_slide_along_walls).
	body.contact_monitor = true
	body.max_contacts_reported = 6
	_graph = GraphScript.named("!NavigationGraph")
	Nav.map(Nav.Kind.NPC)  # made now, so it has synced by the first route
	var avoid := _world_root().find_child("!AvoidNodes", true, false)
	if avoid:
		for c in avoid.get_children():
			if c is Node3D:
				_avoid_nodes.append(c)
	_new_bias(5.0)
	walk_speed = BASE_SPEED * randf_range(0.9, 1.5)
	find_exit(true)


func _exit_tree() -> void:
	all.erase(self)


static func of(node: Node) -> NPC:
	if node and node.has_meta("npc"):
		return node.get_meta("npc") as NPC
	return null


func _world_root() -> Node:
	var tree := get_tree()
	return tree.current_scene if tree.current_scene else tree.root


func set_wants(w: Wants) -> void:
	previously_wanted = currently_wants
	currently_wants = w


func set_skin(skin_name: String) -> void:
	var path := SKIN % skin_name
	var mesh := renderer()
	if mesh and ResourceLoader.exists(path):
		mesh.set_surface_override_material(0, load(path))


# ---------------------------------------------------------------- update ----

func _physics_process(delta: float) -> void:
	_now += delta
	if _ghost_until >= 0.0 and _now > _ghost_until:
		_set_ghost(false)
	if _graph == null:
		return
	match currently_wants:
		Wants.TO_ENTER:
			_walk_path(_graph.entrance, false)
		Wants.TO_EXIT_SCENE:
			_walk_path(exit_node, true)
		Wants.TO_IDLE:
			_brake()
			if _now > idle_time_min + idle_time_rand + idle_start_time:
				currently_wants = previously_wanted
				if currently_wants == Wants.TO_EXIT_SCENE:
					find_exit(false)
					_create_path(exit_node.global_position)
		Wants.TO_FIND_SEAT:
			_brake()
			_find_seat()
		Wants.TO_GET_TO_SEAT:
			_get_to_seat()
		Wants.TO_LEAVE:
			_brake()
			_leave()
		Wants.TO_GET_MENU:
			_brake()
			if _now > menu_wait_start_time + MENU_WAIT:
				currently_wants = Wants.TO_LEAVE
		Wants.TO_EAT:
			_brake()
			if _now > food_wait_start_time + FOOD_WAIT:
				currently_wants = Wants.TO_LEAVE


## toEnter / toExitScene: follow the path towards `goal`, then queue up at
## the entrance (entering) or despawn (exiting).
func _walk_path(goal: Node3D, exiting: bool) -> void:
	if goal == null:
		return
	# Planned on the waypoint graph while the mesh was still loading: plan
	# again on the mesh.
	if not _on_mesh and not path_to_follow.is_empty() and Nav.available(Nav.Kind.NPC):
		path_to_follow.clear()
	if path_to_follow.is_empty():
		_create_path(goal.global_position)
		if path_to_follow.is_empty():
			_arrived(exiting)  # no route at all: give up on this leg
		return
	var pos := body.global_position
	if _street_via != null and flat_distance(_street_via, pos) < STREET_REACHED:
		_street_via = null  # passed the restaurant: plans from here go straight on
	if _waypoint_reached(pos):
		if exiting or npcs_waiting < MAX_WAITING:
			path_to_follow.remove_at(0)
		else:
			# Too many people waiting: walk away instead.
			set_wants(Wants.TO_EXIT_SCENE)
			find_exit(false)
			_create_path(exit_node.global_position)
			return
		if randf() > 0.5:
			_new_bias(5.0)
		_closest_to_waypoint = INF
		_closest_to_waypoint_time = _now
	if path_to_follow.is_empty():
		_arrived(exiting)
		return
	if _now > _last_stuck_check + STUCK_CHECK_DELAY:
		_last_stuck_check = _now
		var mask := mask_without(SIGHT_LAYERS_IGNORED if exiting else PATHFIND_LAYERS_IGNORED)
		var hit := linecast(body.get_world_3d(), pos, path_to_follow[0], mask)
		if not hit.is_empty() and pos.distance_to(hit.position) < 3.0:
			_new_bias(0.2)
			_create_path(goal.global_position)
			_times_stuck += 1
			return
	var to_go := flat_distance(_waypoint(), pos)
	if to_go < _closest_to_waypoint - 0.5:
		_closest_to_waypoint = to_go
		_closest_to_waypoint_time = _now
		_no_progress_count = 0
	elif _now - _closest_to_waypoint_time > CROWD_STUCK_AFTER:
		_closest_to_waypoint_time = _now
		_no_progress_count += 1
		_set_ghost(true)
		if _no_progress_count >= 3:
			# Walking through people did not help: something solid is in the
			# way. Aim at the next waypoint, or plan again from here.
			_no_progress_count = 0
			_closest_to_waypoint = INF
			_new_bias(2.0)
			if path_to_follow.size() > 1:
				path_to_follow.remove_at(0)
			else:
				_create_path(goal.global_position)
			return
	# The mesh already keeps the route off posts and corners; the "!AvoidNodes"
	# push would only shove the body off the corner it has to go round.
	_steer(_waypoint(), 0.0 if _on_mesh else AVOID_NODES_WEIGHT)


func _arrived(exiting: bool) -> void:
	if exiting:
		current_npcs -= 1
		body.queue_free()
		set_physics_process(false)
	else:
		npcs_waiting += 1
		inside = true
		set_wants(Wants.TO_FIND_SEAT)


## toFindSeat: gather a group of the wanted size and look for a table.
func _find_seat() -> void:
	var tg := TableGraph.instance
	if tg == null:
		return
	var group: Array[NPC] = [self]
	if desired_group_size > 1:
		for other in all:
			if group.size() >= desired_group_size:
				break
			if other == self or not is_instance_valid(other.body):
				continue
			if other.body.global_position.distance_to(body.global_position) < GROUP_RADIUS \
					and (other.currently_wants == Wants.TO_FIND_SEAT or other.currently_wants == Wants.TO_IDLE) \
					and other.desired_group_size == desired_group_size:
				group.append(other)
	if group.size() > 1 and group.size() == desired_group_size:
		var table := tg.find_unoccupied_table_for_group(group.size())
		if table >= 0:
			my_npc_group = group
			for m in group:
				if m != self:
					m.my_npc_group_leader = self
				m._take_free_seat(tg.seats_of(table))
			return
		if desired_group_size == 4 and randf() > 0.8:
			desired_group_size = 2  # a big group splits up when there is no room
		my_npc_group = []
		my_npc_group_leader = null
		_go_idle(randf_range(20, 40))
	elif desired_group_size == 1:
		var table := tg.find_unoccupied_table_for_group(1)
		if table >= 0 and _take_free_seat(tg.seats_of(table)):
			return  # (the original went idle here too, delaying solo customers)
		_go_idle(randf_range(20, 40))
	else:
		my_npc_group = []
		my_npc_group_leader = null
		# The rest of the group is still on its way: look again soon (the
		# original waited 10-30 s, leaving people standing at the door).
		_go_idle(randf_range(GROUP_WAIT_MIN, GROUP_WAIT_MAX))


func _take_free_seat(seats: Array) -> bool:
	for s in seats:
		var seat := s as TableNodes
		if not seat.occupied:
			target_seat = seat
			seat.set_occupied(true)
			_closest_to_seat = INF
			_closest_to_seat_time = _now
			_last_seat_progress = _now
			_seat_stuck_count = 0
			set_wants(Wants.TO_GET_TO_SEAT)
			_create_seat_path()
			npcs_waiting -= 1
			return true
	push_warning("%s: no free seat found" % body.name)
	return false


func _go_idle(seconds: float) -> void:
	set_wants(Wants.TO_IDLE)
	idle_start_time = _now
	idle_time_rand = seconds


## toGetToSeat: follow the path while the seat is out of sight, then walk
## straight to it and sit down.
func _get_to_seat() -> void:
	if target_seat == null:
		set_wants(Wants.TO_LEAVE)
		return
	var pos := body.global_position
	var seat := target_seat.seat_position()
	if not _on_mesh and not path_to_follow.is_empty() and Nav.available(Nav.Kind.NPC):
		_create_seat_path()  # (planned before the mesh was ready)
	if not path_to_follow.is_empty() and flat_distance(path_to_follow[0], pos) < SEAT_NODE_REACHED:
		path_to_follow.remove_at(0)
	var dist := flat_distance(seat, pos)
	if dist < _closest_to_seat - 0.3:
		_closest_to_seat = dist
		_closest_to_seat_time = _now
		_seat_stuck_count = 0
		_last_seat_progress = _now
	# Last resort: nothing worked for a while (something low on the floor the
	# checks cannot see). Go and sit down rather than stand there for ever.
	if _now - _last_seat_progress > SIT_FALLBACK_AFTER:
		_sit()
		return
	# Close by but blocked by the table or the bench (the body is wide): sit
	# down anyway instead of pushing against the furniture forever.
	var stuck := dist < SIT_ANYWAY_DISTANCE and _now - _closest_to_seat_time > SIT_ANYWAY_AFTER
	if dist < SEAT_REACHED or stuck:
		_sit()
		return
	# Further away and not getting closer. First assume people are in the way
	# (someone already sitting) and walk through them; if that does not help,
	# it is furniture: sit down when the seat is near enough, otherwise plan
	# the route to the seat again from here.
	if _now - _closest_to_seat_time > CROWD_STUCK_AFTER:
		_closest_to_seat_time = _now
		_seat_stuck_count += 1
		if _seat_stuck_count == 1:
			_set_ghost(true)
		elif dist < SIT_WHEN_STUCK_DISTANCE:
			_sit()
			return
		else:
			_seat_stuck_count = 0
			_create_seat_path()
	# Walk straight to the seat only if the whole body fits the way there (a
	# thin ray slips past table corners the body then gets caught on).
	var blocked := not GraphScript.body_clear(body.get_world_3d(), pos, Vector3(seat.x, pos.y, seat.z),
			BODY_CLEARANCE, mask_without(SIGHT_LAYERS_IGNORED), GraphScript.SEAT_MARGIN)
	if blocked and not path_to_follow.is_empty():
		_steer(path_to_follow[0], 0.0 if _on_mesh else AVOID_NODES_WEIGHT, 0.8)
		return
	var avoid := AVOID_NODES_WEIGHT * (0.2 if dist < 6.0 else 1.0)
	# Slow down on the last few units so they do not overshoot the chair.
	_steer(seat, avoid, clampf(dist / 4.0, 0.25, 1.0))


func _sit() -> void:
	var table := target_seat.get_table()
	# Sit on the seat, facing the table, and stay put while eating.
	_stand_position = body.global_position
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	# Seated people do not block the others (in the original NPCs never
	# collided with each other): move to the no-collision layer while seated.
	_set_ghost(false)
	_seated_layer = body.collision_layer
	_seated_mask = body.collision_mask
	body.collision_layer = 1 << GHOST_LAYER
	body.collision_mask = _seated_mask & ~(1 << NPC_LAYER)
	var seat := target_seat.seat_position()
	var look := (table.game_object().global_position if table else _stand_position) - seat
	look.y = 0.0
	var b := body.global_basis if look.length_squared() < 1e-4 else Basis.looking_at(look, Vector3.UP)
	body.global_transform = Transform3D(b, Vector3(seat.x, body.global_position.y, seat.z))
	set_wants(Wants.TO_EAT)
	food_wait_start_time = _now
	if table:
		table.npc_at_table = self
		table.generate_food_order()


## toLeave: the group leader waits until everybody wants to go, then the
## whole group frees its seats and heads for an exit.
func _leave() -> void:
	if _leave_since < 0.0:
		_leave_since = _now
	# Served, but the rest of the group is still waiting for food: do not sit
	# there for minutes (the original waited for the whole group).
	if _now - _leave_since > GROUP_LEAVE_WAIT:
		if is_instance_valid(my_npc_group_leader):
			my_npc_group_leader.my_npc_group.erase(self)
		_head_out()
		return
	if my_npc_group_leader != null and is_instance_valid(my_npc_group_leader):
		return
	for m in my_npc_group:
		if is_instance_valid(m) and m.currently_wants != Wants.TO_LEAVE:
			return
	var members: Array[NPC] = [self]
	if desired_group_size > 1 and not my_npc_group.is_empty():
		members = my_npc_group
	for m in members:
		if is_instance_valid(m):
			m._head_out()


func _head_out() -> void:
	_leave_since = -1.0
	if body.freeze:
		body.collision_layer = _seated_layer
		body.collision_mask = _seated_mask
		body.global_position = _stand_position
		body.freeze = false
	if target_seat:
		var table := target_seat.get_table()
		if table and table.npc_at_table == self:
			table.npc_at_table = null
			table.clear_order()
		target_seat.set_occupied(false)
		target_seat = null
	find_exit(false)
	_create_path(exit_node.global_position)
	set_wants(Wants.TO_EXIT_SCENE)


# ---------------------------------------------------------- navigation ----

## NPC.FindExit: a random "Despawner", optionally not the nearest one (so new
## people do not leave where they came from).
func find_exit(exclude_nearest: bool) -> void:
	var exits := get_tree().get_nodes_in_group("Despawner")
	if exits.is_empty():
		return
	if exclude_nearest and exits.size() > 1:
		var nearest := 0
		for i in exits.size():
			if (exits[i] as Node3D).global_position.distance_to(body.global_position) \
					< (exits[nearest] as Node3D).global_position.distance_to(body.global_position):
				nearest = i
		exits.remove_at(nearest)
	exit_node = exits[randi() % exits.size()]


## Plans the route to `target` on the navigation mesh, or on the original
## waypoint graph when there is no mesh.
func _create_path(target: Vector3) -> void:
	_on_mesh = Nav.available(Nav.Kind.NPC)
	if _on_mesh:
		var pos := body.global_position
		if currently_wants == Wants.TO_EXIT_SCENE and not inside and not _street_planned:
			_street_planned = true
			_street_via = _pick_street_point(target)
		if _street_via != null:
			path_to_follow = Nav.path(Nav.Kind.NPC, pos, _street_via)
			path_to_follow.append_array(Nav.path(Nav.Kind.NPC, _street_via, target))
			return
		path_to_follow = Nav.path(Nav.Kind.NPC, pos, target)
		return
	var start := _graph.closest_visible_node(body.global_position, body.global_position)
	var goal := _graph.closest_node(target, start)
	if start == -1:
		start = _graph.closest_node(body.global_position)
	path_to_follow = _graph_positions(_graph.find_path(start, goal))


## Route to the target seat: up to the floor next to it (the last bit, round
## the table, is walked straight in _get_to_seat).
func _create_seat_path() -> void:
	var seat := _seat_at_body_height(target_seat)
	_on_mesh = Nav.available(Nav.Kind.NPC)
	if _on_mesh:
		path_to_follow = Nav.path(Nav.Kind.NPC, body.global_position, seat)
		return
	var pos := body.global_position
	var start := _graph.closest_visible_node(pos, pos)
	if start == -1:
		start = _graph.closest_node(pos)
	var goal := _graph.closest_visible_node(seat, pos, BODY_CLEARANCE)
	path_to_follow = _graph_positions(_graph.find_path(start, goal))


static func _graph_positions(nodes: Array[Node3D]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for n in nodes:
		result.append(n.global_position)
	return result


## The point to walk to now. Graph waypoints (and the end of a mesh route)
## get the random offset, so crowds spread out; mesh corners do not, as they
## hug walls and an offset would push the body into the wall.
func _waypoint() -> Vector3:
	if _on_mesh and path_to_follow.size() > 1:
		return path_to_follow[0]
	return path_to_follow[0] + _bias


## Graph waypoints count as reached from far (as in the original). A mesh
## corner only once the body is right at it, or close to it with a clear way
## (for the whole body) straight on to the next point: turning early is what
## drove bodies into the wall round the corner.
func _waypoint_reached(pos: Vector3) -> bool:
	var d := flat_distance(_waypoint(), pos)
	if not _on_mesh or path_to_follow.size() == 1:
		return d < NODE_REACHED
	if d < CORNER_CLOSE:
		return true
	if d >= CORNER_REACHED:
		return false
	var next := path_to_follow[1] + (_bias if path_to_follow.size() == 2 else Vector3.ZERO)
	return GraphScript.body_clear(body.get_world_3d(), pos, Vector3(next.x, pos.y, next.z),
			BODY_CLEARANCE, mask_without(SIGHT_LAYERS_IGNORED))


func _new_bias(radius: float) -> void:
	var v := Vector2.from_angle(randf() * TAU) * radius * sqrt(randf())
	_bias = Vector3(v.x, 0.0, v.y)


## Seek(target) + SeparateAvoidNodes(): turn towards the target and push the
## body there at walking speed (scaled by `speed_scale`).
func _steer(target: Vector3, avoid_weight: float, speed_scale := 1.0) -> void:
	var pos := body.global_position
	var seek := target - pos
	seek.y = 0.0
	if seek.length_squared() < 1e-6:
		_brake()
		return
	seek = seek.normalized() * FOLLOW_WEIGHT
	var dir := seek + _separate_avoid_nodes(pos, seek) * avoid_weight
	if _ghost_until < 0.0:
		dir += _separate_npcs(pos) * NPC_SEPARATION_WEIGHT
	dir.y = 0.0
	if dir.length_squared() < 1e-6:
		_brake()
		return
	_face(seek)
	_drive(dir.normalized() * walk_speed * speed_scale)


## SeparateAvoidNodes: pushed away from the "!AvoidNodes" markers (posts and
## corners). A marker straight ahead would only push back, cancelling the seek
## and pinning the NPC against the post, so the push also slides sideways
## (to whichever side the NPC already is), steering it round.
func _separate_avoid_nodes(pos: Vector3, seek: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var side := Vector3(-seek.z, 0.0, seek.x).normalized()
	for n in _avoid_nodes:
		var away := pos - n.global_position
		away.y = 0.0
		if away.length() < UNSAFE_DISTANCE and away.length_squared() > 1e-6:
			push += away.normalized()
			if away.dot(seek) < 0.0:  # the marker is ahead
				push += side * (1.0 if away.dot(side) >= 0.0 else -1.0)
	return push


func _separate_npcs(pos: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other in all:
		if other == self or not is_instance_valid(other.body) or other.body.freeze:
			continue  # (seated people are walked past)
		var away := pos - other.body.global_position
		away.y = 0.0
		var d := away.length()
		if d < NPC_SEPARATION_DISTANCE and d > 1e-3:
			push += away / d * (1.0 - d / NPC_SEPARATION_DISTANCE)
	return push


## Walk through other NPCs (on) or bump into them again (off).
func _set_ghost(on: bool) -> void:
	if on:
		if _ghost_until < 0.0:
			_solid_layer = body.collision_layer
			_solid_mask = body.collision_mask
			body.collision_layer = 1 << GHOST_LAYER
			body.collision_mask = _solid_mask & ~(1 << NPC_LAYER)
		_ghost_until = _now + GHOST_TIME
	elif _ghost_until >= 0.0:
		body.collision_layer = _solid_layer
		body.collision_mask = _solid_mask
		_ghost_until = -1.0


## Pushes the body towards the velocity `wanted`. Against a wall (or a
## table) the part of `wanted` going into it is dropped, so the body slides
## along instead of pressing into a corner and sticking there by friction.
func _drive(wanted: Vector3) -> void:
	wanted = _slide_along_walls(wanted)
	var v := body.linear_velocity
	var dv := wanted - Vector3(v.x, 0.0, v.z)
	body.apply_central_force(dv * STEER_GAIN * body.mass)


func _slide_along_walls(wanted: Vector3) -> Vector3:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state == null:
		return wanted
	var speed := wanted.length()
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)  # points away from what is touched
		n.y = 0.0
		if n.length_squared() < 0.25:
			continue  # the floor
		n = n.normalized()
		var into := wanted.dot(n)
		if into < 0.0:
			wanted -= n * into
	if wanted.length_squared() > 1e-6:
		wanted = wanted.normalized() * speed
	return wanted


func _brake() -> void:
	_drive(Vector3.ZERO)
	body.angular_velocity = Vector3.ZERO


## Turns the body so its front (-Z, Unity's forward after mirroring) faces
## `dir`, through angular velocity so physics stays in charge.
func _face(dir: Vector3) -> void:
	var fwd := -body.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(Vector2(dir.x, dir.z))
	body.angular_velocity = Vector3(0.0, -err * TURN_SPEED, 0.0)


## Where the body centre would be when standing on the seat.
func _seat_at_body_height(seat: TableNodes) -> Vector3:
	var p := seat.seat_position()
	return Vector3(p.x, body.global_position.y, p.z)


## A random point of the street in front of the restaurant to walk through on
## the way to `target`, or null when every one tried is too long a detour.
func _pick_street_point(target: Vector3) -> Variant:
	var pos := body.global_position
	var direct := Nav.path_length(Nav.Kind.NPC, pos, target)
	for i in 4:
		var p := Vector3(randf_range(STREET_MIN.x, STREET_MAX.x), pos.y, randf_range(STREET_MIN.y, STREET_MAX.y))
		p = Nav.closest_point(Nav.Kind.NPC, p)
		var via := Nav.path_length(Nav.Kind.NPC, pos, p) + Nav.path_length(Nav.Kind.NPC, p, target)
		if via <= direct * STREET_DETOUR:
			return p
	return null
