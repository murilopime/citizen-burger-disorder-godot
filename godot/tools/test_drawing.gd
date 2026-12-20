extends SceneTree
## Headless check of the notepad (ObjectUsable + DrawTexture):
##  1. it lies on the kitchen counter and shows the "pick me up" page;
##  2. held in the right hand it shows that hand's instructions; the left
##     mouse button starts using it (cursor free, page up in front of the
##     camera, pencil out);
##  3. before the tutorial nothing is drawn; Q + left mouse tears the
##     tutorial page off into the left hand, and drawing is unlocked;
##  4. the pencil paints the page (the ray through the middle of the screen
##     lands on it), and a torn page carries the drawing;
##  5. clicking off the notepad stops using it;
##  6. the sink washes a page clean.
## usage: godot --headless --path . --script res://tools/test_drawing.gd

var failures := 0


func _init() -> void:
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var pad: RigidBody3D = game.find_child("notepad", true, false)
	_check(pad != null, "the notepad is in the level")
	await _wait(1.5)
	_check(pad.global_position.distance_to(game.NOTEPAD_SPOT) < 1.0, "it stays on the counter (%s)" % pad.global_position.snapped(Vector3.ONE * 0.01))
	var drawing := DrawTexture.of(pad)
	var usable := ObjectUsable.of(pad)
	_check(drawing != null and usable != null, "it can be drawn on and used")
	_check(drawing._shown_tutorial == "generalTutorial", "it shows the general instructions (%s)" % drawing._shown_tutorial)

	# 2. Right hand.
	player.global_position = pad.global_position + Vector3(0, 2, 4)
	Input.action_press("right_hand")
	await _frames(2)
	player.right_arm.grab(pad)
	Input.action_press("grab_right")
	await _frames(3)
	_check(usable.holding_side == 1, "held in the right hand")
	_check(drawing._shown_tutorial == "rightHandTutorial", "right hand instructions (%s)" % drawing._shown_tutorial)
	Input.action_press("grab_left")
	await _frames(3)
	_check(usable.being_used, "the left mouse button starts using it")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and ObjectUsable.in_use == usable, "the cursor is free")
	_check(usable._pencil != null, "a pencil is out")
	var cam := player.camera
	_check(pad.global_position.distance_to(cam.global_position) < 2.0, "the notepad is up in front of the camera")
	_check(drawing._shown_tutorial == "usingRightHandTutorial", "using instructions (%s)" % drawing._shown_tutorial)

	# 3. Tear the tutorial page off.
	var centre = drawing.uv_on_ray(cam.global_position, -cam.global_basis.z)
	_check(centre != null, "the middle of the screen is on the notepad")
	Input.action_release("grab_left")
	await _frames(2)
	Input.action_press("left_hand")
	await _frames(2)
	Input.action_press("grab_left")
	await _frames(3)
	var paper := player.left_arm.held
	_check(paper != null and paper.name.begins_with("paper"), "Q + left mouse tears a page into the left hand")
	_check(drawing.seen_tutorial, "the tutorial is done")
	_check(not usable.being_used, "tearing stops using it")
	var pd := DrawTexture.of(paper) if paper else null
	_check(pd != null and _dark_pixels(pd.image) > 100, "the first page has the instructions on it")

	# 4. Draw, then tear the drawing off.
	Input.action_release("grab_left")
	Input.action_release("left_hand")
	await _frames(3)
	if is_instance_valid(paper):
		paper.queue_free()
	Input.action_press("grab_left")
	await _frames(3)
	_check(usable.being_used, "using it again")
	centre = drawing.uv_on_ray(cam.global_position, -cam.global_basis.z)
	_check(centre != null and DrawTexture.PAGE.has_point(Vector2i(centre["uv"] * DrawTexture.SIZE)),
			"the middle of the screen is on the page (%s)" % (centre["uv"] if centre else null))
	if centre:
		drawing.draw_at(centre["uv"])
		drawing.draw_at(centre["uv"] + Vector2(0.1, 0.05))
		drawing.end_stroke()
	var ink := _dark_pixels(drawing.image)
	_check(ink > 50, "the pencil paints the page (%d pixels)" % ink)
	Input.action_release("grab_left")
	Input.action_press("left_hand")
	await _frames(2)
	Input.action_press("grab_left")
	await _frames(3)
	paper = player.left_arm.held
	pd = DrawTexture.of(paper) if paper else null
	_check(pd != null and _dark_pixels(pd.image) > 30, "the torn page carries the drawing")
	_check(_dark_pixels(drawing.image) == 0, "the notepad has a clean page")

	# 5. Click off the notepad (the cursor is in the corner).
	Input.action_release("grab_left")
	Input.action_release("left_hand")
	await _frames(3)
	Input.action_press("grab_left")
	await _frames(3)
	Input.action_release("grab_left")
	await _frames(2)
	_check(usable.being_used, "using it (to click off)")
	Input.action_press("grab_left")
	await _frames(3)
	# (No mouse capture without a window: check the usable let go of it.)
	_check(not usable.being_used and ObjectUsable.in_use == null, "clicking off the notepad stops using it")
	Input.action_release("grab_left")

	# 6. The sink.
	var water: Area3D = game.get_node("Level/Sink/Cube")
	if is_instance_valid(paper):
		paper.global_position = water.global_position + Vector3(0, 0.5, 0)
		await _wait(1.0)
		_check(_dark_pixels(pd.image) == 0, "the sink washes the page clean")

	Input.action_release("grab_right")
	Input.action_release("right_hand")
	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


static func _dark_pixels(img: Image) -> int:
	if img == null:
		return 0
	var im := img
	if im.is_compressed():
		im = img.duplicate()
		im.decompress()
	var n := 0
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			if im.get_pixel(x, y).v < 0.5:
				n += 1
	return n


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
