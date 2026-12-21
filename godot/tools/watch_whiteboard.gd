extends SceneTree
## Windowed: screenshots of the whiteboard on the wall, in use with a
## stand-in cursor drawing on it, being rubbed out, and from the kitchen afterwards.
## usage: godot --path . --script res://tools/watch_whiteboard.gd -- <output dir>

const TestBoard := preload("res://tools/test_whiteboard.gd")

var out := "user://"
var board: Whiteboard


func _init() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	get_root().size = Vector2i(1280, 720)
	for i in 10:
		await process_frame
	TimeOfDay.instance._elapsed = 4.0 * 60.0  # noon
	var player: Player = game.find_children("*", "Player", true, false)[0]
	board = game.find_child("Whiteboard", true, false)
	TestBoard.stand(player, Vector3(2, 3.7, 1.0), board.global_position - Vector3(0, 1.5, 0))
	await shot("board_1_kitchen")
	TestBoard.stand(player, Vector3(2, 3.7, 7.0), board.global_position)
	await shot("board_2_look")
	await mouse(Vector2(640, 360), MOUSE_BUTTON_LEFT, true)
	await mouse(Vector2(640, 360), MOUSE_BUTTON_LEFT, false)
	await create_timer(0.6).timeout
	var cam := board._camera
	# A burger in red, blue and green, and a word's worth of black.
	await stroke(cam, [Vector2(-3, 1.5), Vector2(-3, -0.5), Vector2(-2, -0.5)])
	await stroke(cam, [Vector2(-1.6, 1.5), Vector2(-1.6, -0.5), Vector2(-0.6, -0.5), Vector2(-0.6, 1.5), Vector2(-1.6, 1.5)])
	await pen(cam, 1)
	var arc := []
	for i in 21:
		arc.append(Vector2(2, 0.6) + Vector2(cos(PI * i / 20.0) * 1.4, sin(PI * i / 20.0) * 1.1))
	arc.append(Vector2(3.4, 0.6))
	await stroke(cam, arc)
	await pen(cam, 3)
	await stroke(cam, [Vector2(0.5, 0.3), Vector2(1, 0.1), Vector2(1.5, 0.3), Vector2(2, 0.1), Vector2(2.5, 0.3), Vector2(3, 0.1), Vector2(3.5, 0.3)])
	await pen(cam, 2)
	await stroke(cam, [Vector2(0.6, -0.2), Vector2(3.4, -0.2), Vector2(3.2, -0.9), Vector2(0.8, -0.9), Vector2(0.6, -0.2)])
	await shot("board_3_drawn")
	var eraser := cam.unproject_position(board.global_transform * board._eraser_home.origin)
	await mouse(eraser, MOUSE_BUTTON_LEFT, true)
	await mouse(eraser, MOUSE_BUTTON_LEFT, false)
	await stroke(cam, [Vector2(-3.5, 0.5), Vector2(-1, 0.5)], MOUSE_BUTTON_LEFT, "board_4_rubbing")
	await pen(cam, 3)
	await mouse(cam.unproject_position(board.global_transform * Vector3(-2.5, -2.2, -0.075)), 0, false)
	await shot("board_4b_pen_by_the_ledge")
	await mouse(Vector2(20, 360), MOUSE_BUTTON_LEFT, true)
	await mouse(Vector2(20, 360), MOUSE_BUTTON_LEFT, false)
	await create_timer(0.6).timeout
	print("stopped=%s own camera=%s" % [not board.being_used, player.camera.current])
	TestBoard.stand(player, Vector3(2, 3.7, 1.0), board.global_position - Vector3(0, 1.5, 0))
	await shot("board_5_after")
	quit()


## Points are units on the board from its middle, right and up.
func stroke(cam: Camera3D, points: Array, button := MOUSE_BUTTON_LEFT, shot_name := "") -> void:
	var down := false
	for i in points.size():
		var p: Vector2 = cam.unproject_position(board.global_transform * Vector3(-points[i].x, points[i].y, -Whiteboard.THICK * 0.5))
		if not down:
			await mouse(p, button, true)
			down = true
		else:
			await mouse(p, 0, true)
		await process_frame
	if shot_name != "":
		await shot(shot_name)
	await mouse(board.test_cursor, button, false)


func pen(cam: Camera3D, i: int) -> void:
	var p := cam.unproject_position(board.global_transform * board._pen_homes[i].origin)
	await mouse(p, MOUSE_BUTTON_LEFT, true)
	await mouse(p, MOUSE_BUTTON_LEFT, false)


## Moves the stand-in cursor to `p` and presses or lets go of a button (0:
## neither).
func mouse(p: Vector2, button: int, pressed: bool) -> void:
	await process_frame  # (pressed right after a timer, no _process would see it)
	board.test_cursor = p
	if button != 0:
		var action := "grab_left" if button == MOUSE_BUTTON_LEFT else "grab_right"
		if pressed:
			Input.action_press(action)
		else:
			Input.action_release(action)
	await process_frame
	await process_frame


func shot(what: String) -> void:
	for i in 4:
		await process_frame
	get_root().get_texture().get_image().save_png(out.path_join(what + ".png"))
