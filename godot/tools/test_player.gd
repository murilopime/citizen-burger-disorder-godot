extends SceneTree
## Headless check of the player's hand and uniform:
##  1. the hand picks up food in front of it, but not through a wall;
##  2. a stretched-out hand stops at a wall and at a counter, on the player's
##     side, and is back at full reach once it is clear;
##  3. everything loose in the level can still be picked up from somewhere;
##  4. the uniform is one of the seven, and it is the one shown;
##  5. what the hand holds does not go into a wall or a counter either, and is
##     let go on this side;
##  6. with the pause menu open the keys and clicks do nothing to the player,
##     the hands or the things in them;
##  7. nothing that cannot be seen stops the hand (the level is full of
##     barriers that only steer the customers).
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
	await _check_unseen(game, player)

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
	counter.queue_free()

	# 5. Held things.
	player.pitch = 0.0
	player.head.rotation.x = 0.0
	for what: String in ["food/patty", "plates/plate", "misc/box", "fire/fireextinguisher"]:
		arm.drop()
		var thing := (load("res://assets/Resources/prefabs/%s.tscn" % what) as PackedScene).instantiate() as RigidBody3D
		game.add_child(thing)
		Input.action_press("grab_right")
		arm.grab(thing)
		wall.global_position = FAR + Vector3(0, 0, -3.2)
		await _stretch(40)
		var into := FAR.z - 3.0 - _box_of(thing).position.z
		_check(arm.held == thing and into < 0.05, "%s in the hand stays out of the wall (%.2f into it)" % [what, into])
		Input.action_release("grab_right")
		await _stretch(3)
		if not is_instance_valid(thing):
			continue  # (a box opens when the hand touches it)
		into = FAR.z - 3.0 - _box_of(thing).position.z
		_check(arm.held == null and into < 0.05, "and is let go on this side of it (%.2f)" % into)
		thing.queue_free()
	wall.global_position = FAR + Vector3(0, 0, -20)
	var closed := (load("res://assets/Resources/prefabs/misc/box.tscn") as PackedScene).instantiate() as RigidBody3D
	game.add_child(closed)
	var opened := Box.make_opened_box()
	game.add_child(opened)
	var over: Array[Vector3] = []
	var bumps_into := player.collision_mask
	player.collision_mask = 0  # (hanging in the air, what was dropped pushes the player up and down)
	for thing: RigidBody3D in [closed, opened]:
		Input.action_press("grab_right")
		arm.grab(thing)
		if thing == opened:
			Box.start_opening(opened)
		await _stretch(60)
		over.append(thing.global_position - arm.hand.global_position)
		Input.action_release("grab_right")
		await _stretch(3)
	player.collision_mask = bumps_into
	_check(over[0].distance_to(over[1]) < 0.05, "an opened box is held where a closed one is (%s and %s from the hand)" % over)
	if is_instance_valid(closed):
		closed.queue_free()
	opened.queue_free()
	var plate := (load("res://assets/Resources/prefabs/plates/plate.tscn") as PackedScene).instantiate() as RigidBody3D
	game.add_child(plate)
	Input.action_press("grab_right")
	arm.grab(plate)
	var furthest := 0.0
	for spot: Vector3 in [Vector3(35.4, STANDING, 2), Vector3(0, STANDING, 7.5), Vector3(24, STANDING, 5), Vector3(0, STANDING, -20), Vector3(11, STANDING, 4)]:
		player.global_position = spot  # (across the restaurant at once: walls everywhere in between)
		for turn in 8:
			player.rotation.y += TAU / 8.0
			player.pitch = -60.0 if turn % 2 else 10.0
			player.head.rotation.x = deg_to_rad(player.pitch)
			await _stretch(30)
			furthest = maxf(furthest, plate.global_position.distance_to(arm.hand.global_position))
	_check(furthest < 3.0, "a plate in the hand never stays behind (%.1f away at most)" % furthest)
	Input.action_release("grab_right")
	await _stretch(3)
	plate.queue_free()
	player.global_transform = Transform3D(Basis(), FAR)
	player.velocity = Vector3.ZERO
	player.pitch = 0.0
	player.head.rotation.x = 0.0
	await _stretch(30)

	# 6. The pause menu.
	var menu := get_first_node_in_group("pause_menu") as PauseMenu
	food = (load(PATTY) as PackedScene).instantiate() as RigidBody3D
	game.add_child(food)
	Input.action_press("grab_right")
	arm.grab(food)
	var pad := game.find_child("notepad", true, false) as RigidBody3D
	player.left_arm.grab(pad)
	await _stretch(30)
	menu.open()
	Input.action_release("grab_right")
	Input.action_release("right_hand")
	for a in ["move_back", "run", "grab_left"]:
		Input.action_press(a)
	var stood := player.global_position
	for i in 30:
		await physics_frame
	_check(player.global_position.distance_to(stood) < 0.5, "the player does not walk with the menu open")
	_check(player.left_arm.held == pad, "a click in the menu does not drop the notepad")
	_check(arm.held == food, "nor what the other hand had")
	for a in ["move_back", "run", "grab_left"]:
		Input.action_release(a)
	await physics_frame
	menu.close()
	for i in 3:
		await physics_frame
	_check(player.left_arm.held == pad, "the notepad is still there when the menu closes")
	_check(arm.held == null and not arm.visible, "the other hand lets go, its keys are up")
	player.left_arm.drop()
	var ext := (load("res://assets/Resources/prefabs/fire/fireextinguisher.tscn") as PackedScene).instantiate() as RigidBody3D
	game.add_child(ext)
	for a in ["right_hand", "grab_right", "grab_left"]:
		Input.action_press(a)
	arm.grab(ext)
	await _stretch(5)
	var spray := ext.find_child("FireInputController", true, false) as FireInputController
	_check(spray.water_on, "the extinguisher sprays")
	menu.open()
	await _stretch(5)
	_check(not spray.water_on and arm.held == ext, "but not with the menu open")
	menu.close()
	await _stretch(5)
	_check(spray.water_on and arm.held == ext, "and again once it closes, the buttons still down")
	for a in ["right_hand", "grab_right", "grab_left"]:
		Input.action_release(a)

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


## The unseen barriers: looking through each one, only things that show stop
## the hand; and standing at the one behind the kitchen it has its full reach.
func _check_unseen(game: Node, player: Player) -> void:
	var arm := player.right_arm
	var barriers := 0
	var stops := []
	for b: StaticBody3D in game.find_children("*", "StaticBody3D", true, false):
		if _shows(b) or b.name.begins_with("invisibleFloor") or not (b.name.begins_with("invisibleWall") or b.collision_layer == 1 << 15):
			continue
		barriers += 1
		var shape := b.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
		var t := shape.global_transform
		var half: Vector3 = t.basis.z * (shape.shape as BoxShape3D).size.z * 0.5
		var hit := arm._wall_between(t.origin - half - half.normalized(), t.origin + half + half.normalized())
		if not hit.is_empty() and not _shows(hit.collider):
			stops.append(b.name)
	_check(barriers > 20 and stops.is_empty(), "none of the %d unseen barriers stops the hand %s" % [barriers, stops])
	var home := player.global_transform
	player.gravity = 0.0
	player.velocity = Vector3.ZERO
	var reach := []
	for spot: Vector3 in [FAR, Vector3(20, STANDING, 27.5)]:
		player.global_transform = Transform3D(Basis(Vector3.UP, PI), spot)
		await _stretch(40)
		reach.append(_tip(arm).distance_to(_eye(player)))
	_check(absf(reach[0] - reach[1]) < 0.1, "behind the kitchen the arm reaches as far as in the open (%.2f, %.2f)" % reach)
	Input.action_release("right_hand")
	player.global_transform = home
	player.gravity = 40.0
	await physics_frame


func _shows(b: Node) -> bool:
	return b.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.is_visible_in_tree() and m.layers != 0)


func _stretch(frames: int) -> void:
	Input.action_press("right_hand")
	for i in frames:
		await physics_frame


## The box round what `body` shows, in the world.
func _box_of(body: Node3D) -> AABB:
	return BurgerStacking._visual_aabb(body)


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
