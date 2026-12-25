class_name UnityComponent
extends Node
## Base for ports of Unity MonoBehaviours. The converter turns every
## MonoBehaviour into a child Node named after the script, with the Unity
## serialized fields in metadata/unity_fields, and attaches
## res://scripts/unity/<Script>.gd when that port exists.


## Serialized Unity field value, or `default` when absent/null.
func field(name: String, default: Variant = null) -> Variant:
	var f: Dictionary = get_meta("unity_fields", {})
	var v: Variant = f.get(name, default)
	return default if v == null else v


## Whether this only shows something, so it also runs in the game of a guest,
## where everything else is up to the host's (SharedWorld).
func is_for_show() -> bool:
	return false


## Whether its trigger area goes on noticing things in the game of a guest,
## for what they are heard or seen to do there.
func notices_for_show() -> bool:
	return false


## What can be seen of the state it is in, or null when there is nothing to
## see: how done food is, how dirty a plate is. The host's game tells the
## guests' when it changes, which then show_look() it.
func look() -> Variant:
	return null


func show_look(_what: Variant) -> void:
	pass


## The Unity GameObject this component belonged to: the converter puts
## components under the GameObject node, or under its "_Scaled" child.
func game_object() -> Node3D:
	var p := get_parent()
	if p and p.name == "_Scaled":
		p = p.get_parent()
	return p as Node3D


## The trigger volume of this GameObject: the node itself when the converter
## made it an Area3D, otherwise its "Trigger" Area3D child.
func trigger_area() -> Area3D:
	var go := game_object()
	if go is Area3D:
		return go
	var scaled := go.get_node_or_null("_Scaled")
	for parent in [scaled, go]:
		if parent:
			var a := parent.get_node_or_null("Trigger") as Area3D
			if a:
				return a
	return null


## Nearest ancestor (or self) that is a physics body, e.g. the plate that owns
## "triggerPlate", or the bun that owns "burger-bottom/triggerBunStack".
func owner_body() -> RigidBody3D:
	var n: Node = game_object()
	while n and not (n is RigidBody3D):
		n = n.get_parent()
	return n as RigidBody3D


## Moves `body` (with all its collision shapes) onto `new_owner`, like Unity
## parenting an object and destroying its Rigidbody: the item becomes a fixed
## part of the new owner and moves/collides with it.
static func attach_body_to(body: RigidBody3D, new_owner: RigidBody3D, visual_parent: Node3D) -> void:
	var xf := body.global_transform
	var moved: Array = body.get_meta("moved_shapes", [])
	for c in body.get_children():
		if c is CollisionShape3D:
			var cxf: Transform3D = c.global_transform
			c.reparent(new_owner, false)
			c.global_transform = cxf
			moved.append(c)
	body.set_meta("moved_shapes", moved)
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.reparent(visual_parent, false)
	body.global_transform = xf
	SharedWorld.stuck_to(body, new_owner, visual_parent)


## Whether `point` is inside something solid that never moves (a counter, the
## grill, the floor).
static func inside_solid(world: World3D, point: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = point
	q.collision_mask = mask_without([8, 12, 13, 14])
	for hit in world.direct_space_state.intersect_point(q):
		if hit.collider is StaticBody3D:
			return true
	return false


## Removes an object that was attached with attach_body_to (e.g. a served
## burger), together with the collision shapes it left on its new owner.
static func destroy_attached(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	for s in body.get_meta("moved_shapes", []):
		if is_instance_valid(s):
			s.queue_free()
	body.queue_free()


## Unity layers of what a hand or water goes through: Player, InvisibleWall,
## NPC, Node, NodeBlockingWall (unseen barriers that only steered the NPCs).
const UNSEEN_LAYERS: Array[int] = [8, 12, 13, 14, 15]


## linecast() against the walls and counters that can be seen.
static func seen_wall(world: World3D, from: Vector3, to: Vector3) -> Dictionary:
	var hit := linecast(world, from, to, mask_without(UNSEEN_LAYERS))
	# (One of the level's unseen walls is on the layer of the real ones.)
	return {} if not hit.is_empty() and hit.collider.name.begins_with("invisibleWall") else hit


## Physics.Linecast against the static world: triggers and every moving body
## (props, players, NPCs) are ignored. Returns the hit, or {} when clear.
static func linecast(world: World3D, from: Vector3, to: Vector3, mask := 0xFFFFFFFF) -> Dictionary:
	var space := world.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	for i in 16:
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit.collider is StaticBody3D:
			return hit
		var ex := q.exclude
		ex.append(hit.rid)
		q.exclude = ex
	return {}


## Distance ignoring height.
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Adds a spawned node to the running world (the current scene, or the root
## when running without one, e.g. in headless tests).
func spawn_in_world(n: Node) -> void:
	var tree := get_tree()
	(tree.current_scene if tree.current_scene else tree.root).add_child(n, true)


## First MeshInstance3D that renders this GameObject.
func renderer() -> MeshInstance3D:
	var go := game_object()
	if go is MeshInstance3D:
		return go
	var scaled := go.get_node_or_null("_Scaled")
	for parent in [scaled, go]:
		if parent:
			var m := parent.get_node_or_null("Mesh") as MeshInstance3D
			if m:
				return m
	return null


## A physics mask of every Unity layer except `layers` (Unity layer N is
## Godot physics layer bit N, see the converter).
static func mask_without(layers: Array[int]) -> int:
	var m := 0xFFFFFFFF
	for l in layers:
		m &= ~(1 << l)
	return m
