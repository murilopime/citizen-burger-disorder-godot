class_name Box
extends UnityComponent
## Port of Box.cs: a box of ingredients. Touching it with the hand opens it:
## the empty opened box stays and the ingredients pop out around it.
##   Patt Paddington (meat):  4-6 patties and 4-6 bacon
##   Seedy Cedric (bread):    4-6 top and bottom buns
##   Green Grace (produce):   2-4 lettuce, 4-6 cheese, 2-4 tomatoes

enum Contents { PATT_MC_RAT, SEEDY_CEDRIC, GREEN_GRACE }

const BOX_SCENE := "res://assets/Resources/prefabs/misc/box.tscn"
const BOX_MATERIAL := "res://assets/Material/box.tres"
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
	var opened := make_opened_box()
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
## walls hung on hinge joints and flopped about; neither skinning nor joints
## came through the converter, so it is rebuilt here the same way: a bottom
## you can pick up, and four loose walls on hinges along its edges that fall
## open and swing when the box is moved.
static func make_opened_box() -> RigidBody3D:
	var like := (load(BOX_SCENE) as PackedScene).instantiate() as RigidBody3D
	var box := RigidBody3D.new()
	box.name = "boxopened"
	box.add_to_group("Physics")
	box.mass = 1.0
	box.collision_layer = like.collision_layer
	box.collision_mask = like.collision_mask
	like.free()
	_add_panel(box, load(BOX_MATERIAL), Transform3D(Basis(), Vector3(0, -WALL / 2 + THICK / 2, 0)),
		Vector3(WALL, THICK, WALL))
	# Held like the closed box, a bit over the hand (PlayerArm.grab reads this).
	var pickup := Node.new()
	pickup.name = "PickupObject"
	pickup.set_meta("unity_fields", {"heldPositionOffset": Vector3(0, 1, 1), "heldRotateXOffset": -30.0})
	box.add_child(pickup)
	return box


## Adds the walls, upright, and lets them fall open; call once the bottom is
## in the scene where it belongs.
static func start_opening(box: RigidBody3D) -> void:
	var mat := load(BOX_MATERIAL) as Material
	var walls: Array[RigidBody3D] = []
	var width := WALL - 2.0 * THICK  # walls fit between each other's ends
	for side in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var wall := RigidBody3D.new()
		wall.name = "Wall"
		wall.mass = 0.15
		wall.top_level = true  # moves on its own, held only by its hinge
		wall.collision_layer = box.collision_layer
		wall.collision_mask = box.collision_mask
		var size := Vector3(width, WALL, THICK) if side.z != 0 else Vector3(THICK, WALL, width)
		_add_panel(wall, mat, Transform3D(), size)
		box.add_child(wall)
		var local_centre: Vector3 = side * (WALL / 2 - THICK / 2)
		wall.global_transform = box.global_transform * Transform3D(Basis(), local_centre)
		# The hinge runs along the bottom edge; its Z axis is the hinge axis,
		# and turning the wall outward is a positive angle about it.
		var axis: Vector3 = Vector3.UP.cross(side).normalized()
		var hinge := HingeJoint3D.new()
		var edge: Vector3 = side * (WALL / 2) + Vector3(0, -WALL / 2, 0)
		var z := axis
		var y := Vector3.UP
		hinge.transform = Transform3D(Basis(z.cross(y), y, z), edge)
		box.add_child(hinge)
		hinge.node_a = hinge.get_path_to(box)
		hinge.node_b = hinge.get_path_to(wall)
		hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-5.0))
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(100.0))
		walls.append(wall)
		# A little push outward so it falls open instead of standing.
		wall.apply_impulse(box.global_basis * side * 0.25, box.global_basis * Vector3(0, WALL / 2, 0))
	for a in walls:
		for b in walls:
			if a != b:
				a.add_collision_exception_with(b)


static func _add_panel(body: RigidBody3D, mat: Material, xf: Transform3D, size: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	mesh.transform = xf
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	shape.transform = xf
	body.add_child(shape)


func _spawn(food: String, count: int) -> void:
	var scene := load(FOOD % food) as PackedScene
	var rot := body.global_basis.orthonormalized()
	for i in count:
		var n: Node3D = scene.instantiate()
		spawn_in_world(n)
		# Random.insideUnitSphere * 1
		var offset := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
		n.global_transform = Transform3D(rot, body.global_position + offset)
