class_name ObjectUsable
extends UnityComponent
## Port of ObjectUsable.cs (with the input half of DrawTexture.cs): the
## notepad. Pick it up like anything else; it then stays in the hand
## (PlayerArm._keeps) until that hand's mouse button is clicked again.
##   - the other mouse button: write on it. The view stops turning, the
##     cursor shows, the notepad comes up in front of the camera (the
##     tutorial's "zoom") and a pencil follows the cursor on it.
## While writing, whichever hand holds it:
##   - left mouse: draw (DrawTexture); on something else: stop writing.
##   - right mouse: tear the page off; it goes to the other hand.
##   - Esc, Q or E: stop writing.
## (The original wanted the arm key and button held all along, and all four
## of Q, E and both buttons down to tear a page off.)

const PENCIL_SCENE := "res://assets/Resources/prefabs/drawing/!pencil.tscn"
const DRAW_RANGE := 2.0  ## DrawTexture's raycast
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
var holding_side := 0  ## the arm holding it: -1 left, 1 right, 0 none

var _body: RigidBody3D
var _drawing: DrawTexture
var _pencil: Node3D
var _arm: PlayerArm
var _drawing_stroke := false
var _other_was_empty := false  ## the other hand, last frame
var _hint: Label
var _spent: Array[StringName] = []  ## buttons whose press already did something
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
	_spent = _spent.filter(func(a): return Input.is_action_pressed(a))
	_arm = _body.get_meta("held_by") as PlayerArm if _body.has_meta("held_by") else null
	if not is_instance_valid(_arm):
		_arm = null
	holding_side = _arm.side if _arm else 0
	if _arm == null:
		if being_used:
			_stop_using()
	elif being_used:
		_use()
	elif _other_was_empty and _clicked(GRAB_KEYS[-holding_side]) \
			and not Input.is_action_pressed(ARM_KEYS[-holding_side]) and in_use == null and not PauseMenu.is_open:
		_start_using()
	_other_was_empty = _arm != null and _other_arm().held == null
	_update_hint()


## A new press of `action`: each press does one thing only (the click that
## starts writing does not also draw, or stop it again).
func _clicked(action: StringName) -> bool:
	if not Input.is_action_just_pressed(action) or _spent.has(action):
		return false
	_spent.append(action)
	return true


func _input(event: InputEvent) -> void:
	if being_used and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_stop_using()


func _other_arm() -> PlayerArm:
	return _arm.player.right_arm if _arm.side < 0 else _arm.player.left_arm


## One line at the bottom of the screen: what the mouse buttons do now.
func _update_hint() -> void:
	var text := ""
	if being_used:
		text = "Left mouse: draw    Right mouse: tear page off    Click outside: stop"
	elif _arm:
		var mine := "Left mouse" if holding_side < 0 else "Right mouse"
		var other := "Right mouse" if holding_side < 0 else "Left mouse"
		var held := _other_arm().held
		if held == null:
			text = "%s: write    %s: let go" % [other, mine]
		elif DrawTexture.of(held):
			text = "%s: let go of the page    %s: let go of the notepad" % [other, mine]
	if _hint == null:
		if text == "":
			return
		var layer := CanvasLayer.new()
		add_child(layer)
		_hint = Label.new()
		_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		_hint.offset_top = -44.0
		_hint.offset_bottom = -14.0
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.add_theme_font_size_override("font_size", 18)
		_hint.add_theme_color_override("font_outline_color", Color.BLACK)
		_hint.add_theme_constant_override("outline_size", 6)
		layer.add_child(_hint)
	_hint.text = text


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
	_drawing_stroke = false
	_arm.start_glide()
	_drawing.finish_tutorial()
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
	if is_instance_valid(_arm):
		_arm.start_glide()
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
	var hit = _under_cursor()
	if is_instance_valid(_pencil) and hit != null:
		_pencil.global_transform = Transform3D(_pencil_basis(), hit["point"])
	if _clicked(&"left_hand") or _clicked(&"right_hand"):
		_stop_using()
		return
	if _clicked(&"grab_right"):
		_tear_page()
		return
	if _clicked(&"grab_left"):
		if hit == null:
			_stop_using()  # clicked off the notepad
			return
		_drawing_stroke = true
		_last_mouse = Vector2.INF
	elif not Input.is_action_pressed(&"grab_left"):
		if _drawing_stroke:
			_drawing.end_stroke()
		_drawing_stroke = false
	var mouse := get_viewport().get_mouse_position()
	if _drawing_stroke and mouse != _last_mouse:
		var cam := get_viewport().get_camera_3d()
		if hit != null and cam.global_position.distance_to(hit["point"]) <= DRAW_RANGE:
			_drawing.draw_at(hit["uv"])
		else:
			_drawing.end_stroke()  # ran off the edge: do not join it up on return
	_last_mouse = mouse


## The page comes off where it is, in front of the camera, and glides to the
## other hand, while the notepad goes back to its own.
func _tear_page() -> void:
	var arm := _other_arm()
	var page := _body.global_transform
	page.origin += page.basis.orthonormalized() * (PAGE_CENTER + Vector3(0, 0, 0.05))
	var paper := _drawing.tear_page(page)
	arm.drop()
	arm.grab(paper)
	_stop_using()


## The pencil's tip (its origin) on the page and its shaft (+Z) leaning back
## up and to the right, so it does not hide the drawing. (The original
## pointed it straight out of the page, at the camera.)
func _pencil_basis() -> Basis:
	var lean := Basis(Vector3.UP, deg_to_rad(PENCIL_LEAN_SIDE)) * Basis(Vector3.RIGHT, deg_to_rad(-PENCIL_LEAN_UP))
	return _body.global_basis.orthonormalized() * lean * Basis.from_scale(_pencil_scale)
