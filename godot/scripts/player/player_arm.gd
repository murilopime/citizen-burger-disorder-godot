class_name PlayerArm
extends Node3D
## One of the player's stretchy arms (port of the arm logic in FirstPersonControl.cs).
## The arm is top_level and follows the player with lerping, like the original.

@export_range(-1, 1, 2) var side := -1  ## -1 = left arm, +1 = right arm
@export var extra_reach := 1.2
@export var grab_distance := 4.75
@export var grab_radius := 0.25

## Where the hand holds the notepad or a page (right, up, forward): by the
## bottom edge, standing up on the hand. (The original offsets left it
## floating beside the hand.)
const PAGE_OFFSET := Vector3(0.0, 0.75, 0.15)
const GLIDE_TIME := 0.45
const AFTER_CHAT := 1.0  ## seconds to press the keys again before the arm lets go
const HAND_HALF := 0.3  ## from the middle of the hand to its end

@onready var hand: Node3D = $Hand

var player: Player
var held: RigidBody3D
var _held_offset := Vector3(0, 0, 1)  ## PickupObject.heldPositionOffset (x right, y up, z forward)
var _held_pitch := 30.0  ## degrees up, from -PickupObject.heldRotateXOffset
var _keeps := false  ## held without the buttons: the notepad and its pages
var _wait_release := false  ## the grab button has to come up before it counts again
var _chatted := 0.0  ## seconds left of AFTER_CHAT
var _glide := 0.0  ## seconds left of gliding slowly to the hand (or the face)
var _held_box := AABB()  ## the held thing's size, in its own directions
var _held_prev_freeze := false
var _held_prev_mode := RigidBody3D.FREEZE_MODE_STATIC


## What the arm burns with.
func fire() -> Flamable:
	return Flamable.of(hand)


func hide_arm() -> void:
	visible = false


func update_arm(delta: float, arm_action: StringName, grab_action: StringName) -> void:
	if _keeps and not is_instance_valid(held):
		held = null
		_keeps = false
		visible = Input.is_action_pressed(arm_action)
	if visible and Player.is_busy():
		# The keys and clicks are for the menu or the chat: the arm stays as it
		# is. What is still pressed when that closes counts again (nothing: it
		# lets go; after typing, not at once).
		_aim(delta)
		_carry(delta)
		_wait_release = _keeps
		_chatted = AFTER_CHAT if Chat.is_typing and held else 0.0
		return
	_chatted = maxf(_chatted - delta, 0.0)
	if Input.is_action_pressed(arm_action) and (held == null or Input.is_action_pressed(grab_action)):
		_chatted = 0.0
	if _keeps:
		_update_keeping(delta, arm_action, grab_action)
		return

	if visible and _chatted > 0.0:
		_aim(delta)
		_carry(delta)
		return
	var out := Input.is_action_pressed(arm_action) and not Player.is_busy()
	if visible and not out:
		drop()
	follow(delta, out)
	if not visible:
		return
	if Input.is_action_pressed(grab_action):
		if held:
			_carry(delta)
		elif not _wait_release:
			_try_grab()
	else:
		_wait_release = false
		drop()


## Stretches the arm out, keeps it in front of the player or pulls it in. (All
## there is to do for the arm of a player in another game.)
func follow(delta: float, out: bool) -> void:
	if out and visible:
		_aim(delta)
		return
	visible = out
	# The arm stays with the player while pulled in (Unity only hid it), so a
	# burning arm keeps burning at the player's side.
	global_transform = Transform3D(player.aim_basis(), _rest_position(1.0))
	if out:
		_stay_out_of_walls()


## Holding the notepad or a page: it stays in the hand, with the arm out,
## without keeping any button down. The next click of this arm's grab button
## lets go of it. While the notepad is being written on, the clicks are its.
func _update_keeping(delta: float, arm_action: StringName, grab_action: StringName) -> void:
	_aim(delta)
	_carry(delta)
	if not Input.is_action_pressed(grab_action):
		_wait_release = false
	elif not _wait_release and ObjectUsable.in_use == null:
		drop()
		_wait_release = true  # do not pick it up again with the same click
		visible = Input.is_action_pressed(arm_action)


func _aim(delta: float) -> void:
	var reach := extra_reach * absf(player.pitch) / player.max_pitch
	var target := _rest_position(1.5, _side_room()) + player.camera_forward() * reach
	global_position = global_position.lerp(target, minf(25.0 * delta, 1.0))
	var target_basis := player.aim_basis(30.0)
	global_basis = global_basis.orthonormalized().slerp(target_basis, minf(20.0 * delta, 1.0))
	_stay_out_of_walls()


## Something solid between the shoulder and the end of the hand: pull the arm
## back to the shoulder until the hand only touches it. (The original's hand
## went through walls and counters.)
func _stay_out_of_walls() -> void:
	var shoulder := player.global_position + player.right() * side * _side_room() + Vector3.UP * 1.5
	var tip := hand.global_position + _hand_forward() * HAND_HALF
	var hit := _wall_between(shoulder, tip)
	if not hit.is_empty():
		global_position += hit.position - tip + (shoulder - tip).normalized() * 0.05


## How far to the side the arm goes: 1, or less next to a wall.
func _side_room() -> float:
	var from := player.global_position + Vector3.UP * 1.5
	var hit := _wall_between(from, from + player.right() * side * (1.0 + HAND_HALF))
	return 1.0 if hit.is_empty() else maxf(from.distance_to(hit.position) - HAND_HALF, 0.0)


## Walls, counters and other things that never move, on the way there.
func _wall_between(from: Vector3, to: Vector3) -> Dictionary:
	return UnityComponent.seen_wall(player.get_world_3d(), from, to)


## Whether the hand can get to `body` without going through a wall: its
## middle or its top is in plain sight of the hand or of the eyes. (Its top
## too, as things may sink a little into what they lie on.)
func _can_reach(body: RigidBody3D) -> bool:
	var box := BurgerStacking._visual_aabb(body)
	var middle := box.get_center()
	for from in [hand.global_position, player.head.global_position]:
		for to in [middle, middle + Vector3.UP * (box.size.y * 0.5 + 0.02)]:
			if _wall_between(from, to).is_empty():
				return true
	return false


## Makes the held notepad or page glide to its new place (and the click that
## is down now not count as letting go).
func start_glide() -> void:
	_glide = GLIDE_TIME
	_wait_release = true


func _rest_position(up: float, out := 1.0) -> Vector3:
	return player.global_position + player.right() * side * out + Vector3.UP * up + player.forward()


func _hand_forward() -> Vector3:
	return -hand.global_basis.z.normalized()


func _try_grab() -> void:
	var from := hand.global_position
	var to := from + _hand_forward() * grab_distance
	var shape := CapsuleShape3D.new()
	shape.radius = grab_radius
	shape.height = grab_distance + grab_radius * 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	# capsule's long axis is Y: align it with the hand's forward direction
	var fwd := _hand_forward()
	var b := Basis(Quaternion(Vector3.UP, fwd)) if fwd.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	q.transform = Transform3D(b, (from + to) * 0.5)
	q.exclude = [player.get_rid()]
	q.collide_with_areas = false
	var best: RigidBody3D
	var best_d := INF
	for hit in player.get_world_3d().direct_space_state.intersect_shape(q, 32):
		var body := Player.find_pickup_root(hit.collider)
		if body == null or body.has_meta("held_by"):
			continue
		var d := from.distance_squared_to(body.global_position)
		if d < best_d and _can_reach(body):
			best_d = d
			best = body
	if best:
		grab(best)


func grab(body: RigidBody3D) -> void:
	held = body
	body.set_meta("held_by", self)
	body.set_meta("last_held_by", player)  # PickupObject.lastPlayerHolding
	_held_offset = Vector3(0, 0, 1)
	_held_pitch = 30.0
	var pickup := body.find_child("PickupObject", true, false)
	if pickup == null:
		pickup = body.find_child("ObjectUsable", true, false)  # (a PickupObject in Unity)
	if pickup and pickup.has_meta("unity_fields"):
		var f: Dictionary = pickup.get_meta("unity_fields")
		if f.get("heldPositionOffset") is Vector3:
			_held_offset = f["heldPositionOffset"]
		_held_pitch = -float(f.get("heldRotateXOffset", -30.0))
	_keeps = DrawTexture.of(body) != null
	if _keeps:
		visible = true
		start_glide()
	_held_box = _own_box(body)
	_held_prev_freeze = body.freeze
	_held_prev_mode = body.freeze_mode
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	player.add_collision_exception_with(body)
	print_debug("%s arm grabbed %s" % ["left" if side < 0 else "right", body.name])
	SharedWorld.grabbed(self)


func _carry(delta: float) -> void:
	if not is_instance_valid(held):
		held = null
		return
	if _keeps:
		_carry_page(delta)
		return
	var target := hand.global_position \
		+ _hand_forward() * 2.0 * _held_offset.z \
		+ hand.global_basis.x.normalized() * (-side) * _held_offset.x \
		+ hand.global_basis.y.normalized() * _held_offset.y
	var t := minf(30.0 * delta, 1.0)
	var aim := player.aim_basis(_held_pitch)
	# (The place it goes to is kept clear, not the way there, so it always
	# comes along when the player turns.)
	target = _clear_of_walls(target, aim)
	held.global_transform = Transform3D(held.global_basis.orthonormalized().slerp(aim, t), held.global_position.lerp(target, t))


## The notepad and its pages stand on the hand and face the player; the
## notepad comes up to the face while it is written on.
func _carry_page(delta: float) -> void:
	_glide = maxf(_glide - delta, 0.0)
	var t := minf(lerpf(30.0, 8.0, _glide / GLIDE_TIME) * delta, 1.0)
	var usable := ObjectUsable.of(held)
	var target: Transform3D
	if usable and usable.being_used:
		target = usable.use_transform()
	else:
		var at := hand.global_position + _hand_forward() * PAGE_OFFSET.z + player.camera.global_basis.y * PAGE_OFFSET.y
		target = Transform3D(Basis.looking_at(at - player.camera.global_position, player.camera.global_basis.y), at)
	var rot := held.global_basis.orthonormalized().slerp(target.basis.orthonormalized(), t)
	held.global_transform = Transform3D(rot, held.global_position.lerp(target.origin, t))


## The nearest place to `at` for the held thing, turned by `rot`, that is not
## in a wall or a counter: on the hand's side of one that is in between, and
## moved over if one is beside, under or over it.
func _clear_of_walls(at: Vector3, rot: Basis) -> Vector3:
	var middle := at + rot * _held_box.get_center()
	var start := middle
	var from := hand.global_position
	for way in [from.direction_to(middle), player.forward(), Vector3.DOWN, Vector3.UP, player.right(), -player.right()]:
		var hit := _wall_between(from, middle + way * _held_half(rot, way))
		if not hit.is_empty():
			var room: float = _held_half(rot, hit.normal) - (middle - hit.position).dot(hit.normal)
			middle += hit.normal * maxf(room, 0.0)
		from = middle  # (clear now: the other ways are looked at from there)
	return at + middle - start


## How far the held thing, turned by `rot`, reaches from its middle along `dir`.
func _held_half(rot: Basis, dir: Vector3) -> float:
	return _held_box.size.dot((rot.inverse() * dir).abs()) * 0.5


## The box round everything `body` shows, in the body's own directions. Parts
## that hang loose from it (the walls of an opened box) do not count.
static func _own_box(body: RigidBody3D) -> AABB:
	var box := AABB()
	var first := true
	var inv := Transform3D(body.global_basis.orthonormalized(), body.global_position).affine_inverse()
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var loose := false
		var part: Node = m
		while part != body and not loose:
			loose = part is Node3D and part.top_level
			part = part.get_parent()
		if m.is_visible_in_tree() and m.layers != 0 and not loose:
			var b: AABB = inv * m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box


func drop() -> void:
	_keeps = false
	if held == null:
		return
	if not is_instance_valid(held):
		held = null
		return
	var turn := held.global_basis.orthonormalized()
	put_down(Transform3D(turn, _drop_point(_clear_of_walls(hand.global_position + _hand_forward() * 2.0, turn))))


## Lets go of the held thing right there.
func put_down(place: Transform3D) -> void:
	var body := held
	lose_hold()
	_wait_release = false
	body.global_transform = place
	body.freeze_mode = _held_prev_mode
	body.freeze = _held_prev_freeze
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	print_debug("%s arm dropped %s" % ["left" if side < 0 else "right", body.name])
	SharedWorld.let_go(self, body)


## The hand is empty from now on; what becomes of the thing is up to others
## (online, somebody else may have been first).
func lose_hold() -> void:
	if is_instance_valid(held):
		held.remove_meta("held_by")
		player.remove_collision_exception_with(held)
	held = null
	_keeps = false
	_wait_release = true  # not again with the same click


## Things in the hand pass through counters. Let go in there, they would stay
## inside, out of sight (and food in there kept calling rats): put them on the
## side of the counter the player is looking at instead.
func _drop_point(point: Vector3) -> Vector3:
	var eye := player.camera.global_position
	var hit := _wall_between(eye, point)
	if hit.is_empty():
		return point
	var normal: Vector3 = hit.normal
	return hit.position + normal * (_held_half(held.global_basis.orthonormalized(), normal) + 0.05)
