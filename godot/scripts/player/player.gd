class_name Player
extends CharacterBody3D
## First-person staff player. Port of FirstPersonControl.cs + MouseLook.cs.
##
## Hold Q / E to stretch out the left / right arm. While an arm is out, hold
## the matching grab button (left mouse / right mouse or Alt) to pick up the
## "Physics"/"PhysicsFood" object in front of the hand; let go to drop it.

const PICKUP_GROUPS := ["Physics", "PhysicsFood"]
const SKIN := "res://assets/Resources/skins/materials/%s.tres"
const STAFF_SKINS := 7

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


func _ready() -> void:
	_put_on_skin()
	camera.current = true
	camera.fov = base_fov
	for arm in [left_arm, right_arm]:
		arm.player = self
		arm.top_level = true
		arm.hide_arm()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## SpawnPlayer.Spawn: one of the seven staff uniforms by chance (the author
## had his own).
static func random_skin(username: String) -> String:
	return "Kritz" if username == "Kritz" else "%dstaff" % randi_range(1, STAFF_SKINS)


func _put_on_skin() -> void:
	var body_mesh := $Body as MeshInstance3D
	var mat := body_mesh.get_surface_override_material(0)
	if skin != "" and ResourceLoader.exists(SKIN % skin):
		mat = load(SKIN % skin)
	# FirstPersonControl.Start mirrors the skin (texture scale -1, offset 1).
	if mat is StandardMaterial3D:
		mat = mat.duplicate()
		mat.uv1_scale = Vector3(-1, 1, 1)
		mat.uv1_offset = Vector3(1, 0, 0)
		body_mesh.set_surface_override_material(0, mat)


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
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if ObjectUsable.in_use is Whiteboard or PauseMenu.is_open:
		input = Vector2.ZERO  # the camera is over at the board, or the mouse in the menu
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	var speed := move_speed
	if Input.is_action_pressed("run") and not PauseMenu.is_open:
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
