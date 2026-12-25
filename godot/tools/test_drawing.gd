extends SceneTree
## Headless check of the notepad (ObjectUsable + DrawTexture + PlayerArm):
##  1. it lies on the kitchen counter and shows a blank page (no tutorial);
##  2. picked up, it stays in the hand with every button let go;
##  3. a click of the other mouse button starts writing (cursor free, page up
##     in front of the camera, pencil out); it stays up with nothing held;
##  4. the pencil paints the page; the right button tears it off into the
##     other hand, with the drawing on it, and both stay in the hands;
##  5. each hand's own click lets go of what it holds, without the same click
##     picking it up again or starting to write;
##  6. a click off the notepad stops writing; so does E;
##  7. all of it works from the left hand too;
##  8. the sink washes a page clean.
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
	_check(_shows_blank_page(drawing), "its page is blank")

	# 2. Pick it up with the right hand, then let go of everything.
	player.global_position = pad.global_position + Vector3(0, 2, -4)
	Input.action_press("right_hand")
	await _ticks(2)
	Input.action_press("grab_right")
	player.right_arm.grab(pad)
	await _ticks(3)
	_check(usable.holding_side == 1, "held in the right hand")
	_check(_shows_blank_page(drawing), "its page is still blank in the hand")
	Input.action_release("grab_right")
	Input.action_release("right_hand")
	await _wait(0.8)
	var arm := player.right_arm
	_check(arm.held == pad and arm.visible, "it stays in the hand with nothing pressed")
	_check(pad.global_position.distance_to(arm.hand.global_position) < 1.0,
			"it is at the hand (%.2f away)" % pad.global_position.distance_to(arm.hand.global_position))
	var cam := player.camera
	_check(pad.global_basis.z.normalized().dot((cam.global_position - pad.global_position).normalized()) > 0.95, "its page faces the player")

	# 3. Write.
	await _click("grab_left")
	await _wait(0.8)
	_check(usable.being_used, "a click of the left button starts writing, and it stays up")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and ObjectUsable.in_use == usable, "the cursor is free")
	_check(usable._pencil != null, "a pencil is out")
	_check(pad.global_position.distance_to(cam.global_position) < 2.0, "the notepad is up in front of the camera")
	_check(_dark_pixels(drawing.image) == 0, "the page is clean (that click drew nothing)")
	var centre = drawing.uv_on_ray(cam.global_position, -cam.global_basis.z)
	_check(centre != null and DrawTexture.PAGE.has_point(Vector2i(centre["uv"] * DrawTexture.SIZE)),
			"the middle of the screen is on the page (%s)" % (centre["uv"] if centre else null))

	# 4. Draw and tear.
	if centre:
		drawing.draw_at(centre["uv"])
		drawing.draw_at(centre["uv"] + Vector2(0.1, 0.05))
		drawing.end_stroke()
	var ink := _dark_pixels(drawing.image)
	_check(ink > 50, "the pencil paints the page (%d pixels)" % ink)
	await _click("grab_right")
	await _wait(0.8)
	var paper := player.left_arm.held
	_check(paper != null and paper.name.begins_with("paper"), "the right button tears the page off into the left hand")
	_check(not usable.being_used and arm.held == pad, "the notepad is back in its hand")
	var pd := DrawTexture.of(paper) if paper else null
	_check(pd != null and _dark_pixels(pd.image) > 30, "the torn page carries the drawing")
	_check(_dark_pixels(drawing.image) == 0, "the notepad has a clean page")
	_check(paper != null and paper.global_position.distance_to(pad.global_position) > 1.0, "page and notepad are side by side")

	# 5. Let go of the page, write again; let go of the notepad.
	await _click("grab_left")
	_check(player.left_arm.held == null and not player.left_arm.visible, "a left click lets go of the page")
	_check(not usable.being_used, "that click does not start writing")
	await _click("grab_left")
	_check(usable.being_used, "the next one does")

	# 6. Stop writing. (The cursor is in the corner, off the notepad.)
	await _wait(0.6)
	await _click("grab_left")
	_check(not usable.being_used and ObjectUsable.in_use == null and arm.held == pad, "clicking off the notepad stops writing")
	await _click("grab_left")
	_check(usable.being_used, "writing again")
	await _click("right_hand")
	_check(not usable.being_used and arm.held == pad, "E stops writing and keeps the notepad")
	Input.action_press("right_hand")
	await _ticks(3)
	await _click("grab_right")
	_check(arm.held == null and not pad.has_meta("held_by"), "a right click lets go of the notepad")
	Input.action_release("right_hand")
	await _ticks(3)
	_check(not arm.visible, "the arm goes in")
	_check(not pad.freeze and pad.collision_layer != 0, "the notepad is a normal object again")

	# 7. Left hand: the same buttons while writing.
	player.left_arm.grab(pad)
	await _ticks(3)
	_check(usable.holding_side == -1 and player.left_arm.held == pad, "held in the left hand")
	await _click("grab_right")
	_check(usable.being_used, "a right click starts writing")
	await _wait(0.6)
	await _click("grab_right")
	var second := player.right_arm.held
	_check(second != null and second != pad and player.left_arm.held == pad, "another tears the page off into the right hand")
	await _click("grab_right")
	await _click("grab_left")
	_check(player.right_arm.held == null and player.left_arm.held == null, "both hands let go")

	# 8. The sink.
	var water: Area3D = game.get_node("Level/Sink/Cube")
	if is_instance_valid(paper):
		paper.global_position = water.global_position + Vector3(0, 0.5, 0)
		await _wait(1.0)
		_check(_dark_pixels(pd.image) == 0, "the sink washes the page clean")

	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


func _click(action: StringName) -> void:
	await process_frame  # (pressed after a timer, no _process would see it)
	Input.action_press(action)
	await _ticks(3)
	Input.action_release(action)
	await _ticks(3)


## Physics ticks (the arms) with frames (the notepad) in between.
func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


## What the material shows (not only the image behind it) has nothing on it.
func _shows_blank_page(drawing: DrawTexture) -> bool:
	return _dark_pixels(drawing._material.detail_albedo.get_image()) == 0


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


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
