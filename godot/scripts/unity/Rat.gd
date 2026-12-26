class_name Rat
extends UnityComponent
## Port of Rat.cs. A rat comes in from the RATSPAWN (routed on the rat
## navigation mesh, see Nav, in place of the original's "!RatGraph" waypoints)
## towards food that was left on the kitchen floor (FloorTrigger),
## grabs any floor food it can see within 10 units and runs off to an exit,
## where it disappears with it. Grabbing the rat, or the food it carries, makes
## it give up; a rat dropped in the sink drowns (Sink).

const SIGHT_RADIUS := 10.0
const GRAB_DISTANCE := 4.0
const TARGET_REACHED := 3.0
const NODE_REACHED := 4.0
const NODE_REACHED_CLOSE := 1.2  ## always reached this close
const BODY_RADIUS := 0.45
## Layers that do not stop a running rat: players, invisible walls, NPCs,
## nodes, and food (it runs over crumbs).
const RUN_LAYERS_IGNORED: Array[int] = [8, 12, 13, 14, 20]
const EXIT_REACHED := 15.0
const AVOID_DISTANCE := 3.0
const STUCK_AFTER := 2.0
const SPEED_MIN := 12.0  ## units/s (the original rolled 300-500 "force")
const SPEED_MAX := 16.0
const STEER_GAIN := 8.0
const TURN_SPEED := 10.0
const STUNNED_AFTER_DROP := 1.5
const REPLAN_EVERY := 1.0  ## seconds between plans when the route runs out
const STUCK_MOVE := 1.5  ## moved less than this in STUCK_AFTER seconds: stuck
const MAX_FOOD_HEIGHT := 1.5  ## food higher above the rat than this is out of reach
const IGNORE_FOOD_FOR := 15.0  ## seconds, after failing to reach a piece of food
## Rat.pathfindLayerMask: not Player, InvisibleWall, NPC, Node.
const SIGHT_LAYERS_IGNORED: Array[int] = [8, 12, 13, 14]

static var _all: Array[Rat] = []

var body: RigidBody3D
var path_to_follow: Array[Vector3] = []  ## corners still to run through
var exit_node: Node3D
var target_location = null  ## Vector3 or null: where the food was dropped
var sent_for: Node3D  ## the food body FloorTrigger sent it for
var stolen_food: Food
var defeated := false
var drowned := false

var _avoid_nodes: Array[Node3D] = []
var _target_food: Food
var _speed := SPEED_MIN
var _was_held := false
var _stolen_layer := 0
var _stolen_mask := 0
var _best_distance := INF
var _best_time := 0.0
var _now := 0.0
var _stunned_until := -1.0
var _stuck_count := 0
var _next_plan_time := 0.0
var _last_sample := Vector3.INF
var _in_play := true
var _food_best := INF
var _food_best_time := 0.0
var _ignored := {}  ## Food -> time until which it is ignored


func _ready() -> void:
	body = owner_body()
	if body == null:
		set_physics_process(false)
		return
	body.set_meta("rat", self)
	_all.append(self)
	body.can_sleep = false
	body.axis_lock_angular_x = true
	body.axis_lock_angular_z = true
	_speed = randf_range(SPEED_MIN, SPEED_MAX)
	Nav.map(Nav.Kind.RAT)  # made now, so it has synced by the first route
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	var avoid := root.find_child("!AvoidNodes", true, false)
	if avoid:
		for c in avoid.get_children():
			if c is Node3D:
				_avoid_nodes.append(c)
	find_exit()


static func of(node: Node) -> Rat:
	if node and node.has_meta("rat"):
		return node.get_meta("rat") as Rat
	return null


## FloorTrigger: go and look where this food was dropped.
func set_target_food(pos: Vector3, food: Node3D = null) -> void:
	target_location = pos
	sent_for = food


func _exit_tree() -> void:
	_all.erase(self)


## Whether a rat is on its way to this food.
static func is_wanted(b: Node3D) -> bool:
	return _all.any(func(r): return r._in_play and not r.defeated and r.stolen_food == null and is_instance_valid(r.sent_for) and r.sent_for == b)


## The food it was sent for is gone (picked up, or taken by another rat): go
## for another piece, or turn back if there is none. (The original rats came
## all the way to the empty spot.)
func _check_errand() -> void:
	if target_location == null or typeof(sent_for) == TYPE_NIL:
		return
	if is_instance_valid(sent_for) and FloorTrigger.food_on_floor.has(sent_for) and not sent_for.has_meta("held_by"):
		return
	sent_for = null
	var others := FloorTrigger.free_food()
	if others.is_empty():
		target_location = null
		_create_path(exit_node.global_position)
	else:
		set_target_food(others[0].global_position, others[0])
		_create_path(target_location)


## Nothing to be had where it was sent: leave that food alone for a while.
func _errand_failed() -> void:
	if is_instance_valid(sent_for):
		FloorTrigger.could_not_reach(sent_for)
	sent_for = null
	target_location = null


func _physics_process(delta: float) -> void:
	_now += delta
	if exit_node == null or not Nav.available(Nav.Kind.RAT):
		return
	# Stacked into a burger (Unity destroyed its Rigidbody, which switched the
	# rat off): it is just an ingredient now.
	var me := Food.of(body)
	if me and me.in_food:
		_out_of_play()
		return
	# Picked up by a player: let go of everything; once dropped, run away.
	if body.has_meta("held_by"):
		_was_held = true
		target_location = null
		return
	elif _was_held:
		_was_held = false
		give_up()
		# Dazed for a moment after being let go, so it can land where it was
		# dropped (on a burger, in the sink) before running for the exit.
		_stunned_until = _now + STUNNED_AFTER_DROP
		_create_path(exit_node.global_position)
	if _now < _stunned_until:
		return

	_check_errand()
	var food_in_sight := _can_see_food()
	if target_location != null and flat_distance(body.global_position, target_location) < TARGET_REACHED and food_in_sight == null:
		_errand_failed()
	if path_to_follow.is_empty() and _now >= _next_plan_time:
		_create_path(target_location if target_location != null else exit_node.global_position)

	if flat_distance(exit_node.global_position, body.global_position) < EXIT_REACHED:
		_escape()
		return

	# Another rat got it first: this one still has the food it came for. (Taking
	# it from the other's mouth would leave a piece over, that calls one more.)
	if is_instance_valid(_target_food) and is_instance_valid(_target_food.held_by_rat) and is_instance_valid(sent_for):
		_target_food = null
	if stolen_food == null and _target_food == null and food_in_sight and not defeated:
		_target_food = food_in_sight
		_food_best = INF
		_food_best_time = _now
	if is_instance_valid(_target_food) and stolen_food == null and not defeated:
		# Cannot get any closer (behind a counter corner): ignore that food
		# for a while and carry on along the path.
		var fd := flat_distance(_target_food.body.global_position, body.global_position)
		if fd < _food_best - 0.3:
			_food_best = fd
			_food_best_time = _now
		elif _now - _food_best_time > STUCK_AFTER:
			_ignored[_target_food] = _now + IGNORE_FOOD_FOR
			if _target_food.body == sent_for:
				_errand_failed()
			_target_food = null
			_create_path(target_location if target_location != null else exit_node.global_position)
			return
		_steer(_target_food.body.global_position)
		if body.global_position.distance_to(_target_food.body.global_position) < GRAB_DISTANCE:
			var other: Rat = _target_food.held_by_rat
			if is_instance_valid(other) and other != self:
				if randf() > 0.5:
					other.give_up()  # snatch it from another rat
				else:
					return
			_grab(_target_food)
			target_location = null
			sent_for = null
			_create_path(exit_node.global_position)
			_target_food = null
		return
	_target_food = null

	if not path_to_follow.is_empty() and _waypoint_done():
		path_to_follow.remove_at(0)
		_best_distance = INF
	# No route (or the last leg): head straight for the target, or the exit.
	_steer(_goal())
	_check_stuck()


## A waypoint counts as reached within NODE_REACHED (as in the original) only
## if the rat can run straight on from here to the next one; otherwise it
## keeps going until it is right at the waypoint. Cutting the corner early is
## what pinned rats against the fire-extinguisher counter.
func _waypoint_done() -> bool:
	var d := flat_distance(path_to_follow[0], body.global_position)
	if d < NODE_REACHED_CLOSE:
		return true
	if d >= NODE_REACHED:
		return false
	var next: Vector3
	if path_to_follow.size() > 1:
		next = path_to_follow[1]
	elif target_location != null:
		next = target_location
	else:
		next = exit_node.global_position
	return _can_run_to(next)


## Whether the rat's body fits all the way to `to` in a straight line.
func _can_run_to(to: Vector3) -> bool:
	var here := body.global_position
	var there := Vector3(to.x, here.y, to.z)
	var shape := SphereShape3D.new()
	shape.radius = BODY_RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = mask_without(RUN_LAYERS_IGNORED)
	var me: Array[RID] = [body.get_rid()]
	q.exclude = me
	q.transform = Transform3D(Basis(), here + Vector3.UP * 0.1)
	q.motion = there - here
	return body.get_world_3d().direct_space_state.cast_motion(q)[0] >= 0.99

func _goal() -> Vector3:
	if not path_to_follow.is_empty():
		return path_to_follow[0]
	if target_location != null:
		return target_location
	return exit_node.global_position


## What is left of the way, from the body on (for NavView).
func route() -> Array[Vector3]:
	var points: Array[Vector3] = []
	if not _in_play or exit_node == null or body.has_meta("held_by"):
		return points
	points.append(body.global_position)
	if is_instance_valid(_target_food) and stolen_food == null:
		points.append(_target_food.body.global_position)
	elif path_to_follow.is_empty():
		points.append(_goal())
	else:
		points.append_array(path_to_follow)
	return points


func _process(_delta: float) -> void:
	# The stolen food dangles in front of the rat (FixedUpdate in the original).
	if stolen_food == null:
		return
	if not is_instance_valid(stolen_food) or not is_instance_valid(stolen_food.body):
		stolen_food = null
		return
	if stolen_food.body.has_meta("held_by"):
		give_up()  # a player took it back
		return
	stolen_food.body.global_position = body.global_position - body.global_basis.z


## Dropped in the sink: lets go and stops for good. Unlike the original, a
## drowned rat no longer counts towards the 5-rat limit, so new ones can come.
func drown() -> void:
	if drowned:
		return
	drowned = true
	_out_of_play()


## Rat.GiveUp: drop the food and stop chasing anything.
func give_up() -> void:
	if stolen_food:
		_release()
	_target_food = null
	target_location = null
	defeated = true


func _grab(food: Food) -> void:
	stolen_food = food
	food.held_by_rat = self
	FloorTrigger.forget_food(food.body)
	var b := food.body as RigidBody3D
	if b:
		_stolen_layer = b.collision_layer
		_stolen_mask = b.collision_mask
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
		b.collision_layer = 0
		b.collision_mask = 0


func _release() -> void:
	var food := stolen_food
	stolen_food = null
	if not is_instance_valid(food):
		return
	food.held_by_rat = null
	var b := food.body as RigidBody3D
	if b and not b.has_meta("held_by"):
		b.collision_layer = _stolen_layer
		b.collision_mask = _stolen_mask
		b.freeze = false


## No longer a live rat (stacked in a burger): stop and free its slot.
func _out_of_play() -> void:
	if not _in_play:
		return
	_in_play = false
	give_up()
	set_physics_process(false)
	set_process(false)
	FloorTrigger.current_rats -= 1


## Out of the level with the loot.
func _escape() -> void:
	if is_instance_valid(stolen_food):
		UnityComponent.destroy_attached(stolen_food.body)
	stolen_food = null
	_out_of_play()
	body.queue_free()


## Rat.CanSeeFood: food lying on the floor in plain sight within 10 units.
## (The original rats left bottom buns and burgers alone, but those still
## called rats, so a bun on the floor brought them for ever. These take it.)
## The one it came for goes first, then what no other rat is after.
func _can_see_food() -> Food:
	var space := body.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = SIGHT_RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.transform = Transform3D(Basis(), body.global_position)
	var me: Array[RID] = [body.get_rid()]
	q.exclude = me
	var mask := mask_without(SIGHT_LAYERS_IGNORED)
	var best: Food = null
	for hit in space.intersect_shape(q, 32):
		var c: Object = hit.collider
		var food := Food.of(c as Node)
		if food == null or food.type == Food.Type.RAT:
			continue
		if not food.food_been_on_floor or food.in_food or not FloorTrigger.food_on_floor.has(food.body):
			continue
		var fpos: Vector3 = (c as Node3D).global_position
		# Only food down at the rat's level (the original allowed 10 units).
		if fpos.y - body.global_position.y > MAX_FOOD_HEIGHT:
			continue
		if _ignored.get(food, -1.0) > _now:
			continue
		var ray := PhysicsRayQueryParameters3D.create(body.global_position, fpos, mask, me)
		var seen := space.intersect_ray(ray)
		if not seen.is_empty() and seen.collider == c:
			if food.body == sent_for:
				return food
			if best == null or is_wanted(best.body):
				best = food
	return best


func find_exit() -> void:
	var exits := get_tree().get_nodes_in_group("Despawner")
	if not exits.is_empty():
		exit_node = exits.pick_random()


func _create_path(target: Vector3) -> void:
	path_to_follow = Nav.path(Nav.Kind.RAT, body.global_position, target)
	_next_plan_time = _now + REPLAN_EVERY
	# Re-measure against the new waypoint, but keep the clock: planning again
	# is not progress (resetting it here let rats re-plan for ever).
	_best_distance = INF


## Rat.LateUpdate: not getting closer to the next waypoint for 2 s, plan again.
## Every STUCK_AFTER seconds: a rat that has not really moved since the last
## look (even if it jiggles between two waypoints) is stuck.
func _check_stuck() -> void:
	if _now - _best_time < STUCK_AFTER:
		return
	_best_time = _now
	var moved := flat_distance(body.global_position, _last_sample)
	_last_sample = body.global_position
	if moved >= STUCK_MOVE:
		_stuck_count = 0
	else:
		# Stuck on a corner. First plan again; then skip the waypoint it cannot
		# reach; then forget the food (it may be out of reach) and leave; if
		# even that is stuck, wriggle sideways and skip ahead.
		_stuck_count += 1
		if _stuck_count == 1:
			_create_path(target_location if target_location != null else exit_node.global_position)
		elif _stuck_count == 2 and path_to_follow.size() > 1:
			path_to_follow.remove_at(0)
		elif target_location != null or _target_food != null:
			_errand_failed()
			_create_path(exit_node.global_position)
		else:
			var side := body.global_basis.x * (1.0 if randf() > 0.5 else -1.0)
			body.apply_central_impulse(side * _speed * body.mass)
			if path_to_follow.size() > 1:
				path_to_follow.remove_at(0)


func _steer(target: Vector3) -> void:
	var pos := body.global_position
	var seek := target - pos
	seek.y = 0.0
	if seek.length_squared() < 1e-4:
		return
	seek = seek.normalized()
	# On a mesh route the posts are already kept clear of; their push would
	# only shove the rat off the corner it has to go round.
	var dir := seek if not path_to_follow.is_empty() else seek + _avoid(pos)
	dir.y = 0.0
	if dir.length_squared() < 1e-6:
		return
	var v := body.linear_velocity
	var dv := dir.normalized() * _speed - Vector3(v.x, 0.0, v.z)
	body.apply_central_force(dv * STEER_GAIN * body.mass)
	var fwd := -body.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(Vector2(seek.x, seek.z))
	body.angular_velocity = Vector3(0.0, -err * TURN_SPEED, 0.0)


## Rat.Avoid: pushed away from posts and corners closer than 3 units.
func _avoid(pos: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for n in _avoid_nodes:
		var away := pos - n.global_position
		away.y = 0.0
		var d := away.length()
		if d < AVOID_DISTANCE and d > 1e-3:
			push += away / d * 0.5 * (AVOID_DISTANCE - d) / AVOID_DISTANCE
	return push
