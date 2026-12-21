extends SceneTree
## Headless check of the whiteboard: looking at it and clicking starts using
## it (not from far away, nor with an arm out); pens, drawing where the cursor
## points, taking the eraser and rubbing out; leaving it gives the player's view back.
## usage: godot --headless --path . --script res://tools/test_whiteboard.gd

var failures := 0


func _init() -> void:
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var board: Whiteboard = game.find_child("Whiteboard", true, false)
	check(board != null, "the whiteboard is in the level")

	# Starting.
	stand(player, Vector3(2, 3.7, 7.0), board.global_position)
	await wait(0.5)
	check(player.global_position.distance_to(Vector3(2, 3.7, 7.0)) < 0.5, "the player stands at the counter")
	check(board._player_looking() == player, "it is in reach from the counter")
	stand(player, Vector3(2, 3.7, 0.0), board.global_position)
	await ticks(2)
	check(board._player_looking() == null, "but not from across the kitchen")
	stand(player, Vector3(2, 3.7, 7.0), Vector3(2, 5, -10))
	await ticks(2)
	await click("grab_left")
	check(not board.being_used, "nor looking the other way")
	stand(player, Vector3(2, 3.7, 7.0), board.global_position)
	Input.action_press("left_hand")
	await ticks(3)
	await click("grab_left")
	check(not board.being_used, "an arm that is out keeps its click")
	Input.action_release("left_hand")
	await ticks(3)
	await click("grab_left")
	check(board.being_used and ObjectUsable.in_use == board, "a click with free hands starts it")
	await wait(0.6)
	check(board._camera.current, "the camera is at the board")
	# The hint line and its switch in the options (put back as it was).
	var options := OptionsPanel.new()
	get_root().add_child(options)
	options.open()
	var were_on := GameSettings.show_hints
	options._hints.button_pressed = false
	await ticks(2)
	check(not board._hint.visible, "the options turn the button hints off")
	GameSettings._loaded = false
	GameSettings.show_hints = true
	GameSettings.ensure_loaded()
	check(not GameSettings.show_hints, "and that is remembered")
	options._hints.button_pressed = true
	await ticks(2)
	check(board._hint.visible and board._hint._label.text != "", "and on again")
	GameSettings.show_hints = were_on
	GameSettings.save_settings()
	options.free()
	check(dark(board) == 0, "that click drew nothing")
	Input.action_press("move_forward")
	Input.action_press("move_left")
	await wait(0.4)
	Input.action_release("move_forward")
	Input.action_release("move_left")
	check(player.global_position.distance_to(Vector3(2, 3.7, 7.0)) < 0.5, "the player stays put meanwhile")

	# The whole board and ledge are in view, the right way round.
	var cam := board._camera
	var screen := Rect2(Vector2.ZERO, cam.get_viewport().get_visible_rect().size)
	var left_top := cam.unproject_position(board.global_transform * Vector3(4, 2.5, -0.1))
	var right_low := cam.unproject_position(board.global_transform * Vector3(-4, -2.9, -0.1))
	check(screen.has_point(left_top) and screen.has_point(right_low) and left_top.x < right_low.x and left_top.y < right_low.y,
			"board and ledge fit the screen (%s, %s of %s)" % [left_top, right_low, screen.size])
	var from := cam.global_position
	var hit = board._on_board(from, at(board, Vector3(2, 1.25, 0)) - from)
	check(hit != null and (hit["pixel"] as Vector2).distance_to(Vector2(256, 160)) < 12.0, "up and left on screen is up and left in the picture (%s)" % (hit["pixel"] if hit else null))

	# Pens, drawing, rubbing out.
	check(board.press(from, board._pens[1].global_position - from) and board.color == 1, "a click on the red pen takes it")
	board.paint(Vector2(200, 300), Vector2(600, 300))
	check(board.image.get_pixel(400, 300).is_equal_approx(rgba8(Whiteboard.COLORS[1])), "it draws a red line without gaps")
	check(board.image.get_pixel(400, 320) == Color.WHITE, "only a line")
	board.paint(Vector2(400, 250), Vector2(400, 350), true)
	check(board.image.get_pixel(400, 300) == Color.WHITE and board.image.get_pixel(300, 300) != Color.WHITE, "the eraser rubs out where it goes")
	board.paint(Vector2(-20, 10), Vector2(1100, 700))
	check(true, "strokes over the edge are fine")
	var before := dark(board)
	check(board.press(from, board._eraser.global_position - from) and board.has_eraser and dark(board) == before, "a click on the eraser takes it, and wipes nothing")
	board.test_cursor = cam.unproject_position(at(board, Vector3(0, 0, -0.075)))
	await click("grab_left")
	check(dark(board) < before and dark(board) > 0, "with it, the left button rubs out just there (%d of %d left)" % [dark(board), before])
	board.press(from, at(board, board._pen_homes[2].origin) - from)
	check(board.color == 2 and not board.has_eraser, "a click on a pen puts the eraser back")
	board.image.fill(Color.WHITE)
	check(not board.press(from, at(board, Vector3(6, 0, 0)) - from), "a click beside it hits nothing")

	# With the cursor: a quick dot, a stroke, and rubbing with the right button.
	board.test_cursor = cam.unproject_position(at(board, Vector3(0, 1, -0.075)))
	await click("grab_left")
	check(dark(board) > 0, "a click makes a dot")
	Input.action_press("grab_left")
	await ticks(2)
	board.test_cursor = cam.unproject_position(at(board, Vector3(-3, 1, -0.075)))
	await ticks(2)
	Input.action_release("grab_left")
	await ticks(2)
	var ink := dark(board)
	check(ink > 60, "dragging draws (%d)" % ink)
	board.test_cursor = cam.unproject_position(at(board, Vector3(0, 1, -0.075)))
	await ticks(2)
	check(dark(board) == ink, "moving without a button does not")
	Input.action_press("grab_right")
	await ticks(2)
	board.test_cursor = cam.unproject_position(at(board, Vector3(-3, 1, -0.075)))
	await ticks(2)
	Input.action_release("grab_right")
	await ticks(2)
	check(dark(board) == 0, "the right button rubs it out (%d left)" % dark(board))

	# Leaving.
	board.test_cursor = Vector2.ZERO
	await click("grab_left")
	check(not board.being_used and ObjectUsable.in_use == null, "clicking outside stops")
	await wait(0.6)
	check(player.camera.current, "the player's view is back")
	board.paint(Vector2(100, 100), Vector2(200, 100))
	await click("grab_left")
	check(board.being_used, "it can be used again")
	await wait(0.5)
	await click("right_hand")
	check(not board.being_used, "E stops")
	await wait(0.6)
	check(dark(board) > 0, "the drawing stays on the board")
	print("RESULT failures=%d" % failures)
	quit(failures)


static func stand(p: Player, where: Vector3, look: Vector3) -> void:
	p.global_position = where
	p.velocity = Vector3.ZERO
	var d := look - p.camera.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
	p.head.rotation.x = deg_to_rad(p.pitch)


static func at(board: Whiteboard, local: Vector3) -> Vector3:
	return board.global_transform * local


static func rgba8(c: Color) -> Color:
	return Color8(c.r8, c.g8, c.b8)


static func dark(board: Whiteboard) -> int:
	var n := 0
	for y in range(0, Whiteboard.PIXELS.y, 4):
		for x in range(0, Whiteboard.PIXELS.x, 4):
			if board.image.get_pixel(x, y) != Color.WHITE:
				n += 1
	return n


func click(action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	await ticks(3)
	Input.action_release(action)
	await ticks(3)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
