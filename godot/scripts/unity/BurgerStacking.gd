class_name BurgerStacking
extends UnityComponent
## Port of BurgerStacking.cs. Lives on the bottom bun's "triggerBunStack":
## food dropped into the trigger sticks to the bun and the trigger climbs to
## the top of the pile. A top bun closes the burger.

var food_on_burger: Array[Food] = []
var complete := false

var _area: Area3D
var _bun: RigidBody3D  ## the bottom bun (root of the burger)
var _stack_parent: Node3D  ## "burger-bottom": stacked items are parented here
var _original_local_position := Vector3.ZERO


func _ready() -> void:
	_area = trigger_area()
	_bun = owner_body()
	if _area == null or _bun == null:
		push_warning("%s: needs a trigger and a bun body" % get_path())
		set_physics_process(false)
		return
	_stack_parent = _bun.get_node_or_null("burger-bottom")
	if _stack_parent == null:
		_stack_parent = _bun
	_original_local_position = game_object().position
	_bun.set_meta("burger_stack", self)
	# Rats (Unity layer 13, NPC) can be put on a burger too; the collision
	# matrix keeps that layer out of the Food trigger, so let it in here.
	_area.collision_mask |= 1 << 13


static func of(body: Node) -> BurgerStacking:
	if body and body.has_meta("burger_stack"):
		return body.get_meta("burger_stack") as BurgerStacking
	return null


func _physics_process(_delta: float) -> void:
	if complete or _bun.has_meta("held_by") or _bun.has_meta("on_plate"):
		return
	for b in _area.get_overlapping_bodies():
		if _accepts(b):
			_add(b as RigidBody3D)
			if food_count(Food.Type.TOP_BUN) > 0:
				complete = true
				_area.monitoring = false
				return


func _accepts(b: Node3D) -> bool:
	if b == _bun or not (b is RigidBody3D) or not b.is_in_group("PhysicsFood"):
		return false
	var food := Food.of(b)
	if food == null or food.in_food or food.ignore_trigger_delay > 0.0:
		return false
	if b.has_meta("held_by") or not b.has_meta("last_held_by"):
		return false  # still in a hand, or nobody ever placed it
	# Buns only stack onto a burger that already has something on it.
	if (food.type == Food.Type.BUN or food.type == Food.Type.TOP_BUN) and food_on_burger.is_empty():
		return false
	return true


func _add(b: RigidBody3D) -> void:
	var food := Food.of(b)
	var trigger := game_object()
	# Stand the item upright, keeping its heading.
	var yaw := b.global_basis.get_euler().y
	var upright := Basis(Vector3.UP, yaw)
	var pos: Vector3
	if food.snaps_to_centre_in_burger:
		pos = trigger.global_position + Vector3.UP * (_height(b) / 3.0)
	else:
		var half := trigger.global_basis.get_scale() / 3.0
		var c := trigger.global_position
		pos = Vector3(clampf(b.global_position.x, c.x - half.x, c.x + half.x), c.y,
			clampf(b.global_position.z, c.z - half.z, c.z + half.z))
	b.global_transform = Transform3D(upright, pos)

	# Another bottom bun: take over its whole stack (MoveFoodFromBurger).
	if food.type == Food.Type.BUN:
		var other := BurgerStacking.of(b)
		if other:
			food_on_burger.append_array(other.food_on_burger)
			other.food_on_burger.clear()
			other.complete = true
			other._area.monitoring = false

	food_on_burger.append(food)
	food.in_food = true
	UnityComponent.attach_body_to(b, _bun, _stack_parent)

	# Climb to the top of the pile so the next item lands on top.
	var top := _top_of(b)
	if top > trigger.global_position.y:
		trigger.global_position.y = top


func food_count(t: Food.Type) -> int:
	var n := 0
	for f in food_on_burger:
		if is_instance_valid(f) and f.type == t:
			n += 1
	return n


## Resets the stack (used when a burger is taken apart).
func reset() -> void:
	complete = false
	food_on_burger.clear()
	game_object().position = _original_local_position
	_area.monitoring = true


static func _visual_aabb(b: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in b.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.layers == 0:
			continue
		var g: AABB = m.global_transform * m.get_aabb()
		box = g if first else box.merge(g)
		first = false
	if first:
		box = AABB(b.global_position, Vector3.ZERO)
	return box


func _height(b: Node3D) -> float:
	return _visual_aabb(b).size.y


func _top_of(b: Node3D) -> float:
	return _visual_aabb(b).end.y
