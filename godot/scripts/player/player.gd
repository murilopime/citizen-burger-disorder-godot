class_name Player
extends CharacterBody3D
## First-person staff player. Port of FirstPersonControl.cs + MouseLook.cs.
##
## Hold Q / E to stretch out the left / right arm. While an arm is out, hold
## the matching grab button (left mouse / right mouse or Alt) to pick up the
## "Physics"/"PhysicsFood" object in front of the hand; let go to drop it.
##
## Online, the other players are Players too, with `is_local` off: they do
## not listen to the keys but go where their own game says they are.

const PICKUP_GROUPS := ["Physics", "PhysicsFood"]
const SKIN := "res://assets/Resources/skins/materials/%s.tres"
const STAFF_SKINS := 7
const NAME_TAG := "res://scenes/player/name_tag.tscn"

@export var move_speed := 12.0
@export var run_multiplier := 1.3
@export var crouch_multiplier := 0.25
@export var gravity := 40.0
@export var mouse_sensitivity := 0.15  ## degrees per pixel
@export var max_pitch := 85.0
@export var base_fov := 70.0
@export var run_fov := 80.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var left_arm: PlayerArm = $LeftArm
@onready var right_arm: PlayerArm = $RightArm

var pitch := 0.0  ## degrees, positive = looking up
var skin := ""  ## the uniform: a name in assets/Resources/skins/materials ("" = the scene's)
var is_local := true  ## played on this computer (set before it enters the tree)
var username := ""  ## shown on the others' name tags
var trail: PoseTrail  ## where another player was lately
var _clicks := 0  ## the grab buttons another player has down: 1 left, 2 right


func _ready() -> void:
	_put_on_skin()
	for arm in [left_arm, right_arm]:
		arm.player = self
		arm.top_level = true
		arm.hide_arm()
	if not is_local:
		set_process_unhandled_input(false)
		trail = PoseTrail.new()
		($Body as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON  # (one's own is only a shadow)
		var tag := (load(NAME_TAG) as PackedScene).instantiate() as NameTag
		add_child(tag)
		tag.write(username)
		return
	camera.current = true
	camera.fov = base_fov
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## SpawnPlayer.Spawn: one of the seven staff uniforms by chance (the author
## had his own).
static func random_skin(username: String) -> String:
	return "Kritz" if username == "Kritz" else "%dstaff" % randi_range(1, STAFF_SKINS)


func _put_on_skin() -> void:
	# (FirstPersonControl.Awake mirrored the skin, but SpawnPlayer put this one
	# over it right after, so nobody ever saw it mirrored.)
	if skin.is_valid_filename() and ResourceLoader.exists(SKIN % skin):
		($Body as MeshInstance3D).set_surface_override_material(0, load(SKIN % skin))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := GameSettings.degrees_per_pixel()
		var dy: float = -event.relative.y if GameSettings.invert_look else event.relative.y
		rotate_y(deg_to_rad(-event.relative.x * sens))
		pitch = clampf(pitch - dy * sens, -max_pitch, max_pitch)
		head.rotation.x = deg_to_rad(pitch)
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if get_tree().get_nodes_in_group("pause_menu").is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			get_tree().call_group("pause_menu", "open")
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and ObjectUsable.in_use == null \
			and not PauseMenu.is_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_local:
		_follow_trail(delta)
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if ObjectUsable.in_use is Whiteboard or is_busy():
		input = Vector2.ZERO  # (or the camera is over at the board)
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	var speed := move_speed
	if Input.is_action_pressed("run") and not is_busy():
		speed *= run_multiplier
		camera.fov = move_toward(camera.fov, run_fov, (run_fov - base_fov) * 10.0 * delta)
	else:
		if Input.is_action_pressed("walk"):
			speed *= crouch_multiplier
		camera.fov = move_toward(camera.fov, base_fov, (run_fov - base_fov) * 10.0 * delta)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()

	left_arm.update_arm(delta, "left_hand", "grab_left")
	right_arm.update_arm(delta, "right_hand", "grab_right")


## Whether the keys and clicks are for the pause menu or the chat now, not for
## the player on this computer.
static func is_busy() -> bool:
	return PauseMenu.is_open or Chat.is_typing


## Whether the grab button of the left (-1) or right (1) hand is down.
func is_clicking(side: int) -> bool:
	if not is_local:
		return _clicks & (1 if side < 0 else 2) != 0
	return Input.is_action_pressed(&"grab_left" if side < 0 else &"grab_right") and not is_busy()


## What the other games need to show this player: [time in ms, place, yaw
## and pitch in radians and degrees, arms out (1 left, 2 right) and grab
## buttons down (4 left, 8 right)].
func pose() -> Array:
	return [Time.get_ticks_msec(), global_position, rotation.y, pitch, int(left_arm.visible) | int(right_arm.visible) << 1 \
			| int(is_clicking(-1)) << 2 | int(is_clicking(1)) << 3]


## Whether something that came over the network is a pose() that can be used.
static func is_pose(what: Variant) -> bool:
	return what is Array and what.size() == 5 and what[0] is int and what[1] is Vector3 and what[1].is_finite() \
		and what[2] is float and is_finite(what[2]) and what[3] is float and is_finite(what[3]) and what[4] is int


func _follow_trail(delta: float) -> void:
	if trail.is_empty():
		return
	var now := trail.at(Time.get_ticks_msec())
	global_position = now[1]
	rotation.y = now[2]
	pitch = clampf(now[3], -max_pitch, max_pitch)
	head.rotation.x = deg_to_rad(pitch)
	left_arm.follow(delta, now[4] & 1 != 0)
	right_arm.follow(delta, now[4] & 2 != 0)
	_clicks = now[4] >> 2
	for arm in [left_arm, right_arm]:
		if arm.held:
			arm._carry(delta)


## Yaw of the body combined with a pitch offset (degrees, positive = up).
func aim_basis(extra_pitch_deg := 0.0) -> Basis:
	return Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, deg_to_rad(pitch + extra_pitch_deg))


func forward() -> Vector3:
	return -global_basis.z


func right() -> Vector3:
	return global_basis.x


func camera_forward() -> Vector3:
	return -camera.global_basis.z


static func find_pickup_root(node: Node) -> RigidBody3D:
	while node != null:
		if node is RigidBody3D:
			for g in PICKUP_GROUPS:
				if node.is_in_group(g):
					return node
		node = node.get_parent()
	return null
