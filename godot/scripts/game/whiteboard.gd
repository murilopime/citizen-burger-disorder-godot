class_name Whiteboard
extends StaticBody3D
## The whiteboard on the kitchen wall. The original had a "!whiteboard"
## prefab (a big drawable square with a brown ledge) that was never put in
## the level and had no way to be used; this is made after it.
##
## Look at it from nearby with both arms in and click the left button: the
## camera glides over to face it and the cursor shows. Then:
##   - left mouse: draw, or rub out with the eraser in hand; on a pen or the
##     eraser on the ledge: take it; anywhere else: stop.
##   - right mouse: rub out, whatever is in hand.
##   - Esc, Q or E: stop.
## Online, several players can draw on it at the same time; what the others
## draw with is seen going over the board.
##
## The node's -Z side is the front; its origin is the middle of the board.

const BOARD := Vector2(8.0, 5.0)
const PIXELS := Vector2i(1024, 640)
const THICK := 0.15
const PEN_RADIUS := 4  ## pixels
const RUB_RADIUS := 30
const NOWHERE := Vector2i(-1, -1)
const PUT_BACK_AFTER := 1000  ## ms after another player's last stroke with a pen or the eraser
const COLORS: Array[Color] = [Color(0.08, 0.08, 0.1), Color(0.85, 0.1, 0.1), Color(0.1, 0.25, 0.85), Color(0.05, 0.55, 0.15)]
const REACH := 10.0  ## how far away it can be used from (the counter is in between)
const LEDGE_Y := -BOARD.y * 0.5 - 0.1
const VIEW_HEIGHT := 6.6  ## what the camera has to fit: the board and its ledge
const VIEW_WIDTH := 8.8
const VIEW_CENTER_Y := -0.25
const GLIDE_TIME := 0.35
const LEDGE_MATERIAL := "res://assets/Material/brown.tres"
const HINT_LOOK := "Left mouse: draw on the board"
const HINT_USE := "Left mouse: draw, or take a pen or the eraser    Right mouse: rub out    Click outside: stop"

var being_used := false
var color := 0  ## index in COLORS of the pen in use
var has_eraser := false  ## the eraser is in hand instead of the pen
var drawing: Drawing  ## its inks are the COLORS, and last the eraser
var image: Image:
	get:
		return drawing.image
var test_cursor = null  ## Vector2: stands in for the mouse in the tools' checks

var _pens: Array[Node3D] = []
var _pen_homes: Array[Transform3D] = []
var _eraser: Node3D
var _eraser_home: Transform3D
var _camera: Camera3D
var _player: Player
var _glide := 0.0  ## 0 = the player's eyes, 1 = in front of the board
var _hint: HintLine
var _spent: Array[StringName] = []  ## buttons whose press already did something
var _stroke := &""  ## the button drawing or rubbing now
var _last_pixel := NOWHERE
var _others := {}  ## ink -> [the pixel another player last used it at, until when it is shown there]


func _ready() -> void:
	name = "Whiteboard"
	var inks: Array[Drawing.Ink] = []
	for ink in COLORS:
		inks.append(Drawing.Ink.disc(ink, PEN_RADIUS))
	inks.append(Drawing.Ink.disc(Color.WHITE, RUB_RADIUS))
	drawing = Drawing.new(self, PIXELS, inks)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(BOARD.x, BOARD.y, THICK)
	add_child(shape)

	var brown := load(LEDGE_MATERIAL) as Material
	_box(self, Vector3(BOARD.x + 0.3, BOARD.y + 0.3, THICK), Vector3(0, 0, 0.02), brown)
	_box(self, Vector3(BOARD.x + 0.3, 0.12, 0.5), Vector3(0, LEDGE_Y - 0.06, -0.25), brown)
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = BOARD
	face.mesh = quad
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = drawing.texture
	paint.roughness = 0.6
	face.material_override = paint
	face.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -THICK * 0.5 - 0.005))
	add_child(face)

	# The pens and the eraser on the ledge, left to right as the player sees
	# them (the player's right is the board's -X).
	for i in COLORS.size():
		var pen := _make_pen(COLORS[i])
		add_child(pen)
		pen.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(3.2 - i * 1.2, LEDGE_Y + 0.08, -0.3))
		_pens.append(pen)
		_pen_homes.append(pen.transform)
	_eraser = Node3D.new()
	add_child(_eraser)
	_box(_eraser, Vector3(0.7, 0.3, 0.18), Vector3(0, 0, -0.05), _plain(Color(0.25, 0.3, 0.45)))
	_box(_eraser, Vector3(0.7, 0.3, 0.1), Vector3(0, 0, 0.09), _plain(Color(0.85, 0.85, 0.8)))
	_eraser.position = Vector3(-3.0, LEDGE_Y + 0.16, -0.28)
	_eraser_home = _eraser.transform

	_camera = Camera3D.new()
	add_child(_camera)
	_hint = HintLine.new()
	add_child(_hint)


func _exit_tree() -> void:
	if ObjectUsable.in_use == self:
		ObjectUsable.in_use = null


func _process(delta: float) -> void:
	_spent = _spent.filter(func(a): return Input.is_action_pressed(a))
	if being_used:
		_hint.show_text(HINT_USE)
		_use()
	else:
		var p := _player_looking()
		_hint.show_text(HINT_LOOK if p else "")
		if p and _clicked(&"grab_left"):
			start_using(p)
	_show_others()
	_move_camera(delta)


func _input(event: InputEvent) -> void:
	if being_used and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		stop_using()


## The player with free hands, close by, looking at the board (or its ledge)
## with nothing solid in between.
func _player_looking() -> Player:
	if ObjectUsable.in_use != null or Player.is_busy() or _glide > 0.0:
		return null
	for p: Player in get_tree().get_nodes_in_group("Player"):
		if p.left_arm.visible or p.right_arm.visible or not p.camera.current:
			continue
		var eye := p.camera.global_position
		var hit = _on_board(eye, p.camera_forward())
		if hit == null or eye.distance_to(hit["point"]) > REACH:
			continue
		var wall := UnityComponent.seen_wall(get_world_3d(), eye, hit["point"])
		if wall.is_empty() or wall.collider == self:
			return p
	return null


func start_using(player: Player) -> void:
	being_used = true
	ObjectUsable.in_use = self
	_player = player
	_stroke = &""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func stop_using() -> void:
	being_used = false
	if ObjectUsable.in_use == self:
		ObjectUsable.in_use = null
	_stroke = &""
	_put_back()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _use() -> void:
	if not is_instance_valid(_player):
		stop_using()
		return
	if _clicked(&"left_hand") or _clicked(&"right_hand"):
		stop_using()
		return
	var mouse: Vector2 = test_cursor if test_cursor != null else get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mouse)
	var dir := _camera.project_ray_normal(mouse)
	var hit = _on_board(from, dir)
	if _clicked(&"grab_left"):
		if not press(from, dir):
			stop_using()
			return
	elif _clicked(&"grab_right") and hit != null and _stroke == &"":
		_stroke = &"grab_right"
		_last_pixel = NOWHERE
	if _stroke != &"":
		if hit == null:
			_last_pixel = NOWHERE  # ran off the edge: do not join it up on return
		else:
			var px := Vector2i(hit["pixel"])
			if px != _last_pixel:
				paint(_last_pixel if _last_pixel != NOWHERE else px, px, _rubbing())
				_last_pixel = px
	_show_tool(hit)
	if _stroke != &"" and not Input.is_action_pressed(_stroke):
		_stroke = &""  # (after painting, so a quick click still makes a dot)


## A left click along this ray: on the board it starts a stroke, on the ledge
## it takes a pen or the eraser. False if it hits none of them.
func press(from: Vector3, dir: Vector3) -> bool:
	for i in _pens.size():
		if _hits(_pen_homes[i], Vector3(0.35, 0.35, 1.1), from, dir):
			color = i
			has_eraser = false
			return true
	if _hits(_eraser_home, Vector3(0.8, 0.45, 0.5), from, dir):
		has_eraser = true
		return true
	if _on_board(from, dir) == null:
		return false
	_stroke = &"grab_left"
	_last_pixel = NOWHERE
	return true


## Draws (or rubs out) from one pixel of the board to another.
func paint(from: Vector2i, to: Vector2i, rub := false) -> void:
	drawing.draw(COLORS.size() if rub else color, from, to)


## Another player has just used this ink at `pixel`.
func used_by_other(ink: int, pixel: Vector2i) -> void:
	_others[ink] = [pixel, Time.get_ticks_msec() + PUT_BACK_AFTER]


func _rubbing() -> bool:
	return has_eraser or _stroke == &"grab_right"


## Where a ray meets the front of the board: {"point": world position,
## "pixel": place in the image}, or null.
func _on_board(from: Vector3, dir: Vector3) -> Variant:
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	var front := -THICK * 0.5
	if d.z <= 1e-4 or o.z >= front:
		return null
	var p := o + d * ((front - o.z) / d.z)
	var uv := Vector2(0.5 - p.x / BOARD.x, 0.5 - p.y / BOARD.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return null
	return {"point": global_transform * p, "pixel": uv * Vector2(PIXELS)}


func _hits(at: Transform3D, size: Vector3, from: Vector3, dir: Vector3) -> bool:
	var inv := (global_transform * at).affine_inverse()
	return AABB(size * -0.5, size).intersects_ray(inv * from, inv.basis * dir) != null


## What is in hand (the eraser, while rubbing) follows the cursor.
func _show_tool(hit: Variant) -> void:
	_put_back()
	if hit == null:
		return
	_hold_to_board(COLORS.size() if _rubbing() else color, global_transform.affine_inverse() * (hit["point"] as Vector3))


## The pen or the eraser of this ink, at a place on the front of the board.
func _hold_to_board(ink: int, at: Vector3) -> void:
	if ink == COLORS.size():
		_eraser.transform = Transform3D(Basis(), at + Vector3(0, 0, -0.14))
	else:
		# Its tip on the board, leaning out, right and down; up near the bottom,
		# so it does not go through the ledge.
		var out := Vector3(-0.45, lerpf(0.55, -0.55, smoothstep(-1.8, -0.8, at.y)), -0.7).normalized()
		_pens[ink].transform = Transform3D(Basis.looking_at(-out), at + out * 0.5)


func _put_back() -> void:
	for i in _pens.size():
		_pens[i].transform = _pen_homes[i]
	_eraser.transform = _eraser_home


## What the other players draw with. (There is one of each pen: the one in
## this player's hand stays there.)
func _show_others() -> void:
	if _others.is_empty():
		return
	if not being_used:
		_put_back()
	for ink: int in _others.keys():
		if Time.get_ticks_msec() > _others[ink][1]:
			_others.erase(ink)
		elif not being_used or ink != (COLORS.size() if _rubbing() else color):
			var at := (Vector2(0.5, 0.5) - Vector2(_others[ink][0]) / Vector2(PIXELS)) * BOARD
			_hold_to_board(ink, Vector3(at.x, at.y, -THICK * 0.5))


## Glides between the player's eyes and the place in front of the board.
func _move_camera(delta: float) -> void:
	if not is_instance_valid(_player):
		_glide = 0.0
		return
	_glide = move_toward(_glide, 1.0 if being_used else 0.0, delta / GLIDE_TIME)
	if _glide == 0.0:
		if _camera.current:
			_player.camera.make_current()
		return
	var eyes := _player.camera
	var view := get_viewport().get_visible_rect().size
	var tan_half := tan(deg_to_rad(_player.base_fov) * 0.5)
	var away := maxf(VIEW_HEIGHT * 0.5 / tan_half, VIEW_WIDTH * 0.5 / (tan_half * view.x / view.y))
	var front := global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, VIEW_CENTER_Y, -away))
	_camera.global_transform = eyes.global_transform.orthonormalized().interpolate_with(front, smoothstep(0.0, 1.0, _glide))
	_camera.fov = lerpf(eyes.fov, _player.base_fov, _glide)
	if not _camera.current:
		_camera.make_current()


## A new press of `action`: each press does one thing only.
func _clicked(action: StringName) -> bool:
	if not Input.is_action_just_pressed(action) or _spent.has(action) or Player.is_busy():
		return false
	_spent.append(action)
	return true


# -------------------------------------------------------------- building ----

## A felt-tip pen along its Z axis, 1 long, the tip at -Z.
static func _make_pen(ink: Color) -> Node3D:
	var pen := Node3D.new()
	for part in [[0.08, 0.08, 0.6, 0.15, Color(0.92, 0.92, 0.92)], [0.085, 0.085, 0.2, -0.22, ink],
			[0.03, 0.07, 0.18, -0.41, ink], [0.085, 0.085, 0.08, 0.46, ink]]:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[1]
		c.height = part[2]
		m.mesh = c
		m.material_override = _plain(part[4])
		m.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0, part[3]))
		pen.add_child(m)
	return pen


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = at
	parent.add_child(m)


static func _plain(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	return mat
