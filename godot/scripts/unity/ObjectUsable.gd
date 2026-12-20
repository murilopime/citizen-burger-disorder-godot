class_name ObjectUsable
extends UnityComponent
## Port of ObjectUsable.cs (with the input half of DrawTexture.cs): a held
## object the other hand can use, the notepad. Hold it with one arm (E + right
## mouse, or Q + left mouse), then:
##   - the other mouse button: start using it. The view stops turning, the
##     cursor shows, the notepad comes up in front of the camera (the
##     tutorial's "zoom") and a pencil follows the cursor on it.
##   - that button held while moving the mouse: draw (DrawTexture).
##   - that button on something else: stop using it. Letting go of the
##     notepad stops too.
##   - the other arm's key held + that button: tear the page off into the
##     other hand.

const PENCIL_SCENE := "res://assets/Resources/prefabs/drawing/!pencil.tscn"
const DRAW_RANGE := 2.0  ## DrawTexture's raycast
const PENCIL_RANGE := 5.0
const PENCIL_LEAN_UP := 50.0  ## degrees
const PENCIL_LEAN_SIDE := 30.0
const ZOOM_DISTANCE := 1.15  ## how far in front of the camera the page sits while used
## The page on the notepad body: its centre (the page faces the body's +Z,
## its top towards +Y).
const PAGE_CENTER := Vector3(0.0, 0.07, 0.09)
const ARM_KEYS := {-1: &"left_hand", 1: &"right_hand"}
const GRAB_KEYS := {-1: &"grab_left", 1: &"grab_right"}

## The object in use, if any: the player does not grab the mouse back while
## one is (its clicks draw).
static var in_use: ObjectUsable

var being_used := false
var holding_side := 0  ## the arm holding it with its grab button down: -1 left, 1 right, 0 none

var _body: RigidBody3D
var _drawing: DrawTexture
var _pencil: Node3D
var _arm: PlayerArm
var _stop := false
var _saved_layer := 0
var _saved_mask := 0
var _last_mouse := Vector2.INF
var _pencil_scale := Vector3.ONE


func _ready() -> void:
	_body = owner_body()
	if _body == null:
		set_process(false)
		return
	_body.set_meta("object_usable", self)


static func of(node: Node) -> ObjectUsable:
	if node and node.has_meta("object_usable"):
		return node.get_meta("object_usable") as ObjectUsable
	return null


func _exit_tree() -> void:
	if being_used:
		_stop_using()


func _process(_delta: float) -> void:
	if _drawing == null:
		_drawing = DrawTexture.of(_body)
		if _drawing == null:
			return  # only drawing is ported (the portable monitor also had this)
	_arm = _body.get_meta("held_by") as PlayerArm if _body.has_meta("held_by") else null
	holding_side = 0
	var using := false
	if _arm and is_instance_valid(_arm) and _arm.visible and Input.is_action_pressed(GRAB_KEYS[_arm.side]):
		var s := _arm.side
		holding_side = s
		var other_grab: StringName = GRAB_KEYS[-s]
		var other_arm: StringName = ARM_KEYS[-s]
		if being_used and Input.is_action_pressed(ARM_KEYS[s]):
			using = true
		if Input.is_action_just_pressed(other_grab) and not Input.is_action_pressed(other_arm):
			using = true
			if being_used and _under_cursor() == null:
				_stop = true  # clicked off the notepad
	if using and not being_used:
		_start_using()
	elif being_used and (_stop or holding_side == 0):
		_stop_using()
	_stop = false
	if being_used:
		_use()


## The point and page coordinates under the mouse cursor, or null.
func _under_cursor() -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _drawing == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	return _drawing.uv_on_ray(cam.project_ray_origin(mouse), cam.project_ray_normal(mouse))


func _start_using() -> void:
	being_used = true
	in_use = self
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _pencil == null and ResourceLoader.exists(PENCIL_SCENE):
		_pencil = (load(PENCIL_SCENE) as PackedScene).instantiate() as Node3D
		_pencil_scale = _pencil.scale
		spawn_in_world(_pencil)
		_pencil.global_transform = _body.global_transform
	# setObjectCollisions(false): the notepad does not knock things over
	# while it is held up to the face.
	_saved_layer = _body.collision_layer
	_saved_mask = _body.collision_mask
	_body.collision_layer = 0
	_body.collision_mask = 0
	_last_mouse = Vector2.INF


func _stop_using() -> void:
	being_used = false
	if in_use == self:
		in_use = null
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(_pencil):
		_pencil.queue_free()
	_pencil = null
	if is_instance_valid(_body):
		_body.collision_layer = _saved_layer
		_body.collision_mask = _saved_mask
	if _drawing:
		_drawing.end_stroke()


## Where the notepad is held while in use: centred in front of the camera,
## the page facing it.
func use_transform() -> Transform3D:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return _body.global_transform
	var b := cam.global_basis.orthonormalized()
	var centre := cam.global_position - b.z * ZOOM_DISTANCE
	return Transform3D(b, centre - b * PAGE_CENTER)


func _use() -> void:
	var s := holding_side
	var other_grab: StringName = GRAB_KEYS[-s]
	var hit = _under_cursor()
	if is_instance_valid(_pencil) and hit != null:
		_pencil.global_transform = Transform3D(_pencil_basis(), hit["point"])
	# Tear the page off into the other hand.
	if Input.is_action_pressed(ARM_KEYS[-s]) and Input.is_action_just_pressed(other_grab):
		_tear_page(-s)
		return
	if _drawing == null or not _drawing.seen_tutorial:
		return
	var mouse := get_viewport().get_mouse_position()
	if Input.is_action_pressed(other_grab) and (mouse != _last_mouse or Input.is_action_just_pressed(other_grab)):
		var cam := get_viewport().get_camera_3d()
		if hit != null and cam and cam.global_position.distance_to(hit["point"]) <= DRAW_RANGE:
			_drawing.draw_at(hit["uv"])
	elif Input.is_action_just_released(other_grab):
		_drawing.end_stroke()
	_last_mouse = mouse


func _tear_page(side: int) -> void:
	var player := _arm.player
	var arm := player.left_arm if side < 0 else player.right_arm
	var xform := Transform3D(arm.global_basis, arm.hand.global_position - arm.hand.global_basis.z * 0.5)
	var paper := _drawing.tear_page(xform)
	arm.drop()
	arm.grab(paper)
	_stop = true
	_stop_using()


## The pencil's tip (its origin) on the page and its shaft (+Z) leaning back
## up and to the right, so it does not hide the drawing. (The original
## pointed it straight out of the page, at the camera.)
func _pencil_basis() -> Basis:
	var lean := Basis(Vector3.UP, deg_to_rad(PENCIL_LEAN_SIDE)) * Basis(Vector3.RIGHT, deg_to_rad(-PENCIL_LEAN_UP))
	return _body.global_basis.orthonormalized() * lean * Basis.from_scale(_pencil_scale)
