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
