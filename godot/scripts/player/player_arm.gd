class_name PlayerArm
extends Node3D
## One of the player's stretchy arms (port of the arm logic in FirstPersonControl.cs).
## The arm is top_level and follows the player with lerping, like the original.

@export_range(-1, 1, 2) var side := -1  ## -1 = left arm, +1 = right arm
@export var extra_reach := 1.2
@export var grab_distance := 4.75
@export var grab_radius := 0.25

@onready var hand: Node3D = $Hand

var player: Player
var held: RigidBody3D
var _held_offset := Vector3(0, 0, 1)  ## PickupObject.heldPositionOffset (x right, y up, z forward)
var _held_pitch := 30.0  ## degrees up, from -PickupObject.heldRotateXOffset
var _held_prev_freeze := false
var _held_prev_mode := RigidBody3D.FREEZE_MODE_STATIC


func hide_arm() -> void:
	visible = false


func update_arm(delta: float, arm_action: StringName, grab_action: StringName) -> void:
	if Input.is_action_just_pressed(arm_action):
		visible = true
		global_transform = Transform3D(player.aim_basis(), _rest_position(1.0))
	elif Input.is_action_pressed(arm_action):
		var reach := extra_reach * absf(player.pitch) / player.max_pitch
		var target := _rest_position(1.5) + player.camera_forward() * reach
		global_position = global_position.lerp(target, minf(25.0 * delta, 1.0))
		var target_basis := player.aim_basis(30.0)
		global_basis = global_basis.orthonormalized().slerp(target_basis, minf(20.0 * delta, 1.0))
	elif Input.is_action_just_released(arm_action):
		drop()
		visible = false

	if not visible:
		# The arm stays with the player while pulled in (Unity only hid it),
		# so a burning arm keeps burning at the player's side.
		global_transform = Transform3D(player.aim_basis(), _rest_position(1.0))
		return
	if Input.is_action_pressed(grab_action):
		if held:
			_carry(delta)
		else:
			_try_grab()
	elif Input.is_action_just_released(grab_action):
		drop()


func _rest_position(up: float) -> Vector3:
	return player.global_position + player.right() * side + Vector3.UP * up + player.forward()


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
		if d < best_d:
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
	_held_prev_freeze = body.freeze
	_held_prev_mode = body.freeze_mode
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	player.add_collision_exception_with(body)
	print_debug("%s arm grabbed %s" % ["left" if side < 0 else "right", body.name])


func _carry(delta: float) -> void:
	if not is_instance_valid(held):
		held = null
		return
	var usable := ObjectUsable.of(held)
	if usable and usable.being_used:
		held.global_transform = usable.use_transform()
		return
	var target := hand.global_position \
		+ _hand_forward() * 2.0 * _held_offset.z \
		+ hand.global_basis.x.normalized() * (-side) * _held_offset.x \
		+ hand.global_basis.y.normalized() * _held_offset.y
	var t := minf(30.0 * delta, 1.0)
	var rot := held.global_basis.orthonormalized().slerp(player.aim_basis(_held_pitch), t)
	held.global_transform = Transform3D(rot, held.global_position.lerp(target, t))


func drop() -> void:
	if held == null:
		return
	if is_instance_valid(held):
		held.global_position = hand.global_position + _hand_forward() * 2.0
		held.freeze_mode = _held_prev_mode
		held.freeze = _held_prev_freeze
		held.linear_velocity = Vector3.ZERO
		held.angular_velocity = Vector3.ZERO
		held.sleeping = false
		held.remove_meta("held_by")
		player.remove_collision_exception_with(held)
		print_debug("%s arm dropped %s" % ["left" if side < 0 else "right", held.name])
	held = null
