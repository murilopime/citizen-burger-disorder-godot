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
	for c in body.get_children():
		if c is CollisionShape3D:
			var cxf: Transform3D = c.global_transform
			c.reparent(new_owner, false)
			c.global_transform = cxf
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.reparent(visual_parent, false)
	body.global_transform = xf


## Adds a spawned node to the running world (the current scene, or the root
## when running without one, e.g. in headless tests).
func spawn_in_world(n: Node) -> void:
	var tree := get_tree()
	(tree.current_scene if tree.current_scene else tree.root).add_child(n)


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
