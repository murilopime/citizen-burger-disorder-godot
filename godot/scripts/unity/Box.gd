class_name Box
extends UnityComponent
## Port of Box.cs: a box of ingredients. Touching it with the hand opens it:
## the empty opened box stays and the ingredients pop out around it.
##   Patt Paddington (meat):  4-6 patties and 4-6 bacon
##   Seedy Cedric (bread):    4-6 top and bottom buns
##   Green Grace (produce):   2-4 lettuce, 4-6 cheese, 2-4 tomatoes

enum Contents { PATT_MC_RAT, SEEDY_CEDRIC, GREEN_GRACE }

const BOX_MATERIAL := "res://assets/Material/box.tres"
const OPEN_TIME := 0.45  ## seconds for the walls to fall open
const WALL := 2.0  ## the box is 2 x 2 x 2
const THICK := 0.08
const FOOD := "res://assets/Resources/prefabs/food/%s.tscn"
const HAND_REACH := 0.35  ## how far outside the box the hand still touches it

var contents: Contents = Contents.PATT_MC_RAT
var body: RigidBody3D
var _half_size := Vector3.ONE
var _opened := false


static func of(node: Node) -> Box:
	if node and node.has_meta("box"):
		return node.get_meta("box") as Box
	return null


func _ready() -> void:
	contents = int(field("contents", 0)) as Contents
	body = game_object() as RigidBody3D
	body.set_meta("box", self)
	for c in body.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D and not c.disabled:
			_half_size = (c.shape as BoxShape3D).size * 0.5
			break
	_center_mesh()


## The box model was a skinned mesh: Unity drew it around its root bone, the
## converter put it at the mesh object, 1.4 units off the box you bump into.
## Centre the picture on the body again.
func _center_mesh() -> void:
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var centre := mi.global_transform * mi.get_aabb().get_center()
		mi.global_position -= centre - body.global_position


## Box.OnCollisionEnter with the "hand": the player's hand pushes into it.
func _physics_process(_delta: float) -> void:
	if _opened or body.has_meta("held_by"):
		return
	for p in get_tree().get_nodes_in_group("Player"):
		if not (p is Player):
			continue
		for arm: PlayerArm in [p.left_arm, p.right_arm]:
			if arm.visible and _touches(arm.hand.global_position):
				open_box()
				return


func _touches(point: Vector3) -> bool:
	var local := body.global_transform.affine_inverse() * point
	return absf(local.x) <= _half_size.x + HAND_REACH \
		and absf(local.y) <= _half_size.y + HAND_REACH \
		and absf(local.z) <= _half_size.z + HAND_REACH


## Box.OpenBox.
func open_box() -> void:
	if _opened:
		return
	_opened = true
	var opened := make_opened_box(body)
	spawn_in_world(opened)
	opened.global_transform = Transform3D(body.global_basis.orthonormalized(), body.global_position)
	start_opening(opened)
	match contents:
		Contents.PATT_MC_RAT:
			_spawn("patty", randi_range(4, 6))
			_spawn("bacon", randi_range(4, 6))
		Contents.SEEDY_CEDRIC:
			var n := randi_range(4, 6)
			_spawn("bun-top", n)
			_spawn("bun-bottom", n)
		Contents.GREEN_GRACE:
			_spawn("lettuce", randi_range(2, 4))
			_spawn("cheese", randi_range(4, 6))
			_spawn("tomato", randi_range(2, 4))
	body.queue_free()


## The opened box. The original "BoxOpened" was a skinned cardboard box whose
## walls hung on hinge joints and flopped open; neither skinning nor joints
## came through the converter, so this builds an open box whose four walls
## fall outward and lie flat around the bottom. It can be picked up.
static func make_opened_box(like: RigidBody3D) -> RigidBody3D:
	var mat := load(BOX_MATERIAL) as Material
	var box := RigidBody3D.new()
	box.name = "boxopened"
	box.add_to_group("Physics")
	box.mass = 1.0
	box.collision_layer = like.collision_layer
	box.collision_mask = like.collision_mask
	_add_panel(box, mat, Transform3D(Basis(), Vector3(0, -WALL / 2 + THICK / 2, 0)), Vector3(WALL, THICK, WALL))
	var walls: Array = []
	# Each wall hinges on a bottom edge; it starts upright and turns outward.
	for side in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var edge: Vector3 = side * (WALL / 2) + Vector3(0, -WALL / 2, 0)
		var axis: Vector3 = Vector3.UP.cross(side).normalized()
		var parts := _add_panel(box, mat, Transform3D(), Vector3(WALL, WALL, THICK) if side.z != 0 else Vector3(THICK, WALL, WALL))
		walls.append({"edge": edge, "axis": axis, "side": side, "parts": parts})
	box.set_meta("walls", walls)
	_place_walls(box, 0.0)
	return box


## Lets the walls fall open, with a little bounce; call once the box is in
## the scene.
static func start_opening(box: RigidBody3D) -> void:
	var tw := box.create_tween()
	tw.tween_method(func(a: float): _place_walls(box, a), 0.0, 1.0, OPEN_TIME) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


static func _add_panel(box: RigidBody3D, mat: Material, xf: Transform3D, size: Vector3) -> Array:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	mesh.transform = xf
	box.add_child(mesh)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	shape.transform = xf
	box.add_child(shape)
	return [mesh, shape]


## amount 0 = walls upright (closed sides), 1 = lying flat outward.
static func _place_walls(box: RigidBody3D, amount: float) -> void:
	if not is_instance_valid(box):
		return
	for w in box.get_meta("walls", []):
		var edge: Vector3 = w["edge"]
		var side: Vector3 = w["side"]
		var rot := Basis(w["axis"], deg_to_rad(90.0) * amount)
		# Upright, the wall's centre sits half a wall above its edge, just inside.
		var centre_from_edge := Vector3(0, WALL / 2, 0) - side * (THICK / 2)
		var xf := Transform3D(rot, edge + rot * centre_from_edge)
		for part in w["parts"]:
			part.transform = xf


func _spawn(food: String, count: int) -> void:
	var scene := load(FOOD % food) as PackedScene
	var rot := body.global_basis.orthonormalized()
	for i in count:
		var n: Node3D = scene.instantiate()
		spawn_in_world(n)
		# Random.insideUnitSphere * 1
		var offset := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
		n.global_transform = Transform3D(rot, body.global_position + offset)
