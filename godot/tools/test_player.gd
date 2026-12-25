extends SceneTree
## Headless check of the player's hand and uniform:
##  1. the hand picks up food in front of it, but not through a wall;
##  2. a stretched-out hand stops at a wall and at a counter, on the player's
##     side, and is back at full reach once it is clear;
##  3. everything loose in the level can still be picked up from somewhere;
##  4. the uniform is one of the seven, and it is the one shown.
## usage: godot --headless --path . --script res://tools/test_player.gd

const PATTY := "res://assets/Resources/prefabs/food/patty.tscn"
const FAR := Vector3(0, 300, 0)  ## well over the level: nothing else around
const STANDING := 3.68  ## the player's middle, standing on the kitchen floor

var failures := 0


func _init() -> void:
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var arm := player.right_arm

	# 4. Uniform.
	var seen := {}
	for i in 300:
		seen[Player.random_skin("Cook")] = true
	_check(seen.size() == 7 and seen.has("1staff") and seen.has("7staff"), "seven uniforms (%s)" % ", ".join(seen.keys()))
	var worn := (player.get_node("Body") as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
	var expected := load(Player.SKIN % player.skin) as StandardMaterial3D
	_check(worn.albedo_texture == expected.albedo_texture, "the player wears its uniform (%s)" % player.skin)

	# 3. (Before anything is moved about.)
	await create_timer(1.0).timeout
	_check_level(player)

	# 1 and 2. In mid-air, with a wall of our own.
	player.gravity = 0.0
	player.velocity = Vector3.ZERO
	player.global_transform = Transform3D(Basis(), FAR)
	var wall := _make_wall(game, Vector3(8, 12, 0.4))
	wall.global_position = FAR + Vector3(0, 0, -20)
	await _stretch(60)
	var reach := _tip(arm).distance_to(_eye(player))
	var food := (load(PATTY) as PackedScene).instantiate() as RigidBody3D
	food.gravity_scale = 0.0
	game.add_child(food)
	food.global_position = _tip(arm) + arm._hand_forward() * 1.5
	await physics_frame
	arm._try_grab()
	_check(arm.held == food, "picks up food in front of the hand")
	arm.drop()
	await physics_frame
	food.global_transform = Transform3D(Basis(), _tip(arm) + arm._hand_forward() * 1.5)
	food.linear_velocity = Vector3.ZERO
	wall.global_position = Vector3(FAR.x, FAR.y, (_tip(arm).z + food.global_position.z) / 2.0)
	await physics_frame
	await physics_frame
	arm._try_grab()
	_check(arm.held == null, "but not with a wall in between")
	food.queue_free()

	for d: float in [3.0, 2.0, 1.3]:
		wall.global_position = FAR + Vector3(0, 0, -d - 0.2)
		await _stretch(20)
		var gap := _tip(arm).z - (FAR.z - d)
		_check(gap > -0.02 and gap < 0.3, "the hand stops at a wall %.1f away (%.2f short of it)" % [d, gap])
	wall.global_position = FAR + Vector3(0, 0, -20)
	await _stretch(60)
	_check(absf(_tip(arm).distance_to(_eye(player)) - reach) < 0.05, "and reaches as far as before without the wall")

	# A wall right beside the player.
	var beside := _make_wall(game, Vector3(0.4, 12, 12))
	beside.global_position = FAR + Vector3(1.1, 0, 0)  # its near side 0.9 away
	await _stretch(30)
	_check(_tip(arm).x < FAR.x + 0.9, "it stays on this side of a wall beside the player (%.2f of 0.90)" % (_tip(arm).x - FAR.x))
	beside.queue_free()
	await _stretch(30)

	# A counter: a big box below, looking down at it.
	var counter := _make_wall(game, Vector3(10, 3, 10))
	counter.global_position = FAR + Vector3(0, -1.5, -5.5)
	player.pitch = -80.0
	player.head.rotation.x = deg_to_rad(player.pitch)
	await _stretch(60)
	_check(_tip(arm).y > FAR.y - 0.02, "the hand stays on top of a counter (%.2f over it)" % (_tip(arm).y - FAR.y))
	food = (load(PATTY) as PackedScene).instantiate() as RigidBody3D
	game.add_child(food)
	food.global_position = Vector3(_tip(arm).x, FAR.y + 0.1, _tip(arm).z)
	await create_timer(0.6).timeout
	arm._try_grab()
	_check(arm.held == food, "and picks up what lies there")
	Input.action_release("right_hand")

	print("RESULT failures=%d" % failures)
	quit(1 if failures else 0)


## Every loose thing in the level: from some spot on the floor around it the
## eyes see it, so the hand may take it.
func _check_level(player: Player) -> void:
	var home := player.global_position
	var out := []
	var total := 0
	for b in get_nodes_in_group("Physics") + get_nodes_in_group("PhysicsFood"):
		if not (b is RigidBody3D) or b.freeze:
			continue
		total += 1
		var ok := false
		for i in 32:
			var way := Vector2.from_angle(TAU * i / 16.0) * (2.5 if i < 16 else 4.5)
			player.global_position = Vector3(b.global_position.x + way.x, STANDING, b.global_position.z + way.y)
			player.right_arm.global_position = player.global_position + Vector3(0, 300, 0)  # by eye only
			if not UnityComponent.inside_solid(player.get_world_3d(), _eye(player)) and player.right_arm._can_reach(b):
				ok = true
				break
		if not ok:
			out.append("%s at %s" % [b.name, b.global_position.snapped(Vector3.ONE * 0.1)])
	player.global_position = home
	_check(out.is_empty() and total > 100, "all %d loose things can be reached %s" % [total, out])


func _stretch(frames: int) -> void:
	Input.action_press("right_hand")
	for i in frames:
		await physics_frame


func _tip(arm: PlayerArm) -> Vector3:
	return arm.hand.global_position + arm._hand_forward() * PlayerArm.HAND_HALF


func _eye(player: Player) -> Vector3:
	return player.head.global_position


func _make_wall(world: Node, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	wall.add_child(shape)
	world.add_child(wall)
	return wall


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		failures += 1
