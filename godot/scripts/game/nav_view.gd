class_name NavView
extends MeshInstance3D
## Debug Mode: the ways that customers and rats are walking, drawn on the
## floor from where they are now: a line, a square at each corner and a ring
## where it ends. Behind walls they show faintly. Online only the host's game
## knows them.

const WIDTH := 0.35
const OVER_FLOOR := 0.1
const CORNER := 0.35  ## half of the square
const RING := 1.0
const RING_SIDES := 12
const BEHIND_WALLS := 0.3  ## how much of the colour shows there
## What the colours mean: [colour, for the Debug page].
const COMING := [Color(0.2, 1.0, 0.3), "going in"]
const SITTING := [Color(0.25, 0.65, 1.0), "to a seat"]
const LEAVING := [Color(1.0, 0.65, 0.1), "going away"]
const RAT := [Color(1.0, 0.2, 0.2), "rat"]

var _drawn := ArrayMesh.new()


func _ready() -> void:
	mesh = _drawn
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	var faint := ink.duplicate() as StandardMaterial3D
	faint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	faint.no_depth_test = true
	faint.albedo_color.a = BEHIND_WALLS
	ink.next_pass = faint
	material_override = ink


func _process(_delta: float) -> void:
	if _drawn.get_surface_count() > 0:
		_drawn.clear_surfaces()
	visible = GameSettings.debug_mode and GameSettings.show_paths and not Net.is_guest()
	if not visible:
		return
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for npc in NPC.all:
		var color: Color = {NPC.Wants.TO_ENTER: COMING, NPC.Wants.TO_GET_TO_SEAT: SITTING}.get(npc.currently_wants, LEAVING)[0]
		_add_route(npc.route(), Nav.FEET[Nav.Kind.NPC], color, points, colors)
	for rat in Rat._all:
		_add_route(rat.route(), Nav.FEET[Nav.Kind.RAT], RAT[0], points, colors)
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	_drawn.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## `route` starts at the body itself; `feet` is how far below its middle they are.
static func _add_route(route: Array[Vector3], feet: float, color: Color, points: PackedVector3Array, colors: PackedColorArray) -> void:
	var before := points.size()
	var down := Vector3.UP * (OVER_FLOOR - feet)
	for i in range(1, route.size()):
		var a := route[i - 1] + down
		var b := route[i] + down
		var side := (b - a).cross(Vector3.UP).normalized() * WIDTH * 0.5
		_add_quad(a - side, a + side, b + side, b - side, points)
		if i < route.size() - 1:
			var x := Vector3(CORNER, 0, 0)
			var z := Vector3(0, 0, CORNER)
			_add_quad(b - x - z, b + x - z, b + x + z, b - x + z, points)
		else:
			for k in RING_SIDES:
				var from := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / RING_SIDES)
				var to := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + 1) / RING_SIDES)
				_add_quad(b + from * RING, b + to * RING, b + to * (RING - WIDTH), b + from * (RING - WIDTH), points)
	for i in points.size() - before:
		colors.append(color)


static func _add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, points: PackedVector3Array) -> void:
	for p in [a, b, c, a, c, d]:
		points.append(p)
