class_name Plate
extends UnityComponent
## Port of Plate.cs. Lives on the plate's "triggerPlate": a finished burger
## (bottom bun + something + top bun) dropped on the plate is fixed onto it,
## and the plate gets a little dirty.

const DIRTY_AFTER_SERVING := 0.2

var food_on_plate: Array[Food] = []

var _area: Area3D
var _plate: RigidBody3D
var _material: ShaderMaterial


func _ready() -> void:
	_area = trigger_area()
	_plate = owner_body()
	if _area == null or _plate == null:
		set_physics_process(false)
		return
	_plate.set_meta("plate", self)
	var mesh := _plate.get_node_or_null("Mesh") as MeshInstance3D
	if mesh:
		var mat := mesh.get_surface_override_material(0)
		if mat is ShaderMaterial:
			_material = mat.duplicate()  # each plate gets dirty on its own
			mesh.set_surface_override_material(0, _material)


static func of(body: Node) -> Plate:
	if body and body.has_meta("plate"):
		return body.get_meta("plate") as Plate
	return null


func _physics_process(_delta: float) -> void:
	if not food_on_plate.is_empty() or _plate.has_meta("held_by"):
		return
	for b in _area.get_overlapping_bodies():
		if _accepts(b):
			_serve(b as RigidBody3D)
			return


func _accepts(b: Node3D) -> bool:
	if not (b is RigidBody3D) or b.has_meta("held_by"):
		return false
	var food := Food.of(b)
	var stack := BurgerStacking.of(b)
	return food != null and food.type == Food.Type.BUN and stack != null \
		and not stack.food_on_burger.is_empty() and stack.food_count(Food.Type.TOP_BUN) > 0


func _serve(b: RigidBody3D) -> void:
	var food := Food.of(b)
	food_on_plate.append(food)
	b.set_meta("on_plate", _plate)
	UnityComponent.attach_body_to(b, _plate, _plate)
	set_dirt(DIRTY_AFTER_SERVING)
	print_debug("burger served on %s" % _plate.name)


func food_count(t: Food.Type) -> int:
	var n := 0
	for f in food_on_plate:
		if is_instance_valid(f) and f.type == t:
			n += 1
	return n


func look() -> Variant:
	return snappedf(get_dirt(), 1.0 / 32.0)


func show_look(what: Variant) -> void:
	set_dirt(what)


## 0 = clean, 1 = filthy (the "cooked" texture of the plate material).
func get_dirt() -> float:
	if _material:
		var v: Variant = _material.get_shader_parameter("blend")
		return float(v) if v is float or v is int else 0.0
	return 0.0


func set_dirt(v: float) -> void:
	if _material:
		_material.set_shader_parameter("blend", clampf(v, 0.0, 1.0))
