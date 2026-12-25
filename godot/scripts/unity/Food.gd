class_name Food
extends UnityComponent
## Port of Food.cs: cooking state, temperature and the cooked/burnt colour.
## Heat sources (Grill, Oven) call cook() every physics frame while the food
## is inside their trigger.

enum Type { PHYSICS, PATTY, POTATO, TOP_BUN, BUN, LETTUCE, CHEESE, TOMATO, BACON, PINEAPPLE, RAT, OTHER }

const BURNT_COLOR := Color(0.005, 0.0, 0.0)
const LOOK_STEP := 1.0 / 32.0

var type: Type = Type.OTHER
var cooked := 0.0  ## 0..1, reaches 1 after cook_time_ideal seconds of heat
var cooked_delay := 0.0  ## 0..1 grace period before burning starts
var overcooked := 0.0  ## 0..1 burning
var cook_time_ideal := 10.0
var cook_time_burn_delay := 10.0
var cook_time_burned := 10.0
var food_temp := 20.0
var start_food_temp := 20.0
var supports_texture_blend := false
var texture_to_keep := 0.5
var cooked_color := Color(0.2, 0, 0)
var cook_speed_modifier := 1.0
var in_food := false
var snaps_to_centre_in_burger := true
var ignore_trigger_delay := 0.0
var food_been_on_floor := false  ## set by FloorTrigger; rats only go for floor food
var held_by_rat: Rat  ## Food.beingHeldByRat
var grill_cooked := false
var oven_cooked := false

var body: Node3D
var _material: Material
var _original_color := Color.WHITE
var _carried := false  ## in the game of a guest: a rat runs off with it
var _layer := 0


static func of(node: Node) -> Food:
	if node and node.has_meta("food"):
		return node.get_meta("food") as Food
	return null


func _ready() -> void:
	type = int(field("type", Type.OTHER)) as Type
	cooked = float(field("cooked", 0.0))
	overcooked = float(field("overcooked", 0.0))
	cook_time_ideal = maxf(float(field("cookTimeIdeal", 10.0)), 0.01)
	cook_time_burn_delay = maxf(float(field("cookTimeBurnDelay", 10.0)), 0.01)
	cook_time_burned = maxf(float(field("cookTimeBurned", 10.0)), 0.01)
	food_temp = float(field("foodTemp", 20.0))
	start_food_temp = food_temp
	supports_texture_blend = bool(field("supportsTextureBlend", 0))
	texture_to_keep = float(field("textureToKeep", 0.5))
	cooked_color = Color(float(field("cookedRed", 0.2)), float(field("cookedGreen", 0.0)), float(field("cookedBlue", 0.0)))
	cook_speed_modifier = float(field("cookSpeedModifier", 1.0))
	in_food = bool(field("inFood", 0))
	snaps_to_centre_in_burger = bool(field("snapsToCentreInBurger", 1))
	food_been_on_floor = bool(field("foodBeenOnFloor", 0))

	body = game_object()
	body.set_meta("food", self)
	add_to_group("food")

	var mesh := renderer()
	if mesh:
		var mat := mesh.get_surface_override_material(0)
		if mat == null and mesh.mesh:
			mat = mesh.mesh.surface_get_material(0)
		if mat:
			_material = mat.duplicate()  # per-object copy: each burger cooks on its own
			mesh.set_surface_override_material(0, _material)
			_original_color = _get_color()
	_set_color(_original_color.lerp(cooked_color, cooked * cook_speed_modifier * (1.0 - texture_to_keep)))


func _process(delta: float) -> void:
	if ignore_trigger_delay > 0.0:
		ignore_trigger_delay = maxf(0.0, ignore_trigger_delay - delta)
	food_temp = lerpf(food_temp, start_food_temp, 0.01 * delta)


## Called every physics frame by a heat source.
func cook(delta: float, speed_modifier := 1.0) -> void:
	cook_speed_modifier = speed_modifier
	food_temp += delta
	_update_material(delta)


func _update_material(delta: float) -> void:
	if cooked < 1.0:
		if supports_texture_blend:
			_set_blend(cooked)
		else:
			_set_color(_original_color.lerp(cooked_color, cooked))
		cooked = minf(cooked + delta / cook_time_ideal, 1.0)
	elif cooked_delay < 1.0:
		cooked_delay = minf(cooked_delay + delta / cook_time_burn_delay, 1.0)
	elif overcooked < 1.0:
		# Unity darkened a little every frame; scale by 60 fps to keep the pace.
		var t := clampf(overcooked * cook_speed_modifier / 80.0 * delta * 60.0, 0.0, 1.0)
		_set_color(_get_color().lerp(BURNT_COLOR, t))
		overcooked = minf(overcooked + delta / cook_time_burned, 1.0)


## (In steps that cannot be told apart, not to tell of every bit of heat.)
func look() -> Variant:
	var blend: Variant = _material.get_shader_parameter("blend") if _material is ShaderMaterial else 0.0
	var c := _get_color()
	return [snappedf(blend if blend != null else 0.0, LOOK_STEP),
			Color(snappedf(c.r, LOOK_STEP), snappedf(c.g, LOOK_STEP), snappedf(c.b, LOOK_STEP), c.a), is_instance_valid(held_by_rat) or _carried]


func show_look(what: Variant) -> void:
	if _material is ShaderMaterial:
		_material.set_shader_parameter("blend", what[0])
	_set_color(what[1])
	if what[2] != _carried and body is RigidBody3D:
		# A rat has it, or lost it: no hand can take it from the rat (Rat._grab).
		_carried = what[2]
		if _carried:
			_layer = body.collision_layer
		body.collision_layer = 0 if _carried else _layer


func is_cooked() -> bool:
	return cooked >= 1.0


func is_burnt() -> bool:
	return overcooked > 0.0


func highlight(color: Color) -> void:
	_set_color(color)


func _get_color() -> Color:
	if _material is BaseMaterial3D:
		return _material.albedo_color
	if _material is ShaderMaterial:
		var c: Variant = _material.get_shader_parameter("albedo")
		return c if c is Color else Color.WHITE
	return Color.WHITE


func _set_color(c: Color) -> void:
	if _material is BaseMaterial3D:
		_material.albedo_color = c
	elif _material is ShaderMaterial:
		_material.set_shader_parameter("albedo", c)


func _set_blend(v: float) -> void:
	if _material is ShaderMaterial:
		_material.set_shader_parameter("blend", v)
	else:
		_set_color(_original_color.lerp(cooked_color, v))
