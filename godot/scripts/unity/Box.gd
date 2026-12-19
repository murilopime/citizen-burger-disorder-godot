class_name Box
extends UnityComponent
## Port of Box.cs: a box of ingredients. Touching it with the hand opens it:
## the empty opened box stays and the ingredients pop out around it.
##   Patt Paddington (meat):  4-6 patties and 4-6 bacon
##   Seedy Cedric (bread):    4-6 top and bottom buns
##   Green Grace (produce):   2-4 lettuce, 4-6 cheese, 2-4 tomatoes

enum Contents { PATT_MC_RAT, SEEDY_CEDRIC, GREEN_GRACE }

const BOX_OPENED := "res://assets/Resources/prefabs/misc/boxopened.tscn"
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
		if c is CollisionShape3D and c.shape is BoxShape3D:
			_half_size = (c.shape as BoxShape3D).size * 0.5
			break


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
	var xf := body.global_transform
	var opened: Node3D = load(BOX_OPENED).instantiate()
	spawn_in_world(opened)
	opened.global_transform = xf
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


func _spawn(food: String, count: int) -> void:
	var scene := load(FOOD % food) as PackedScene
	var rot := body.global_basis.orthonormalized()
	for i in count:
		var n: Node3D = scene.instantiate()
		spawn_in_world(n)
		# Random.insideUnitSphere * 1
		var offset := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
		n.global_transform = Transform3D(rot, body.global_position + offset)
