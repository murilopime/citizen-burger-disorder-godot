extends SceneTree
## Windowed: screenshots of the notepad on the counter, held, in use with a
## scribble on it, and a torn page in the other hand.
## usage: godot --path . --script res://tools/watch_drawing.gd -- <output dir>

var out := "user://"
var player: Player


func _init() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	get_root().size = Vector2i(1280, 720)
	await _frames(10)
	player = game.find_children("*", "Player", true, false)[0]
	var pad: RigidBody3D = game.find_child("notepad", true, false)
	await _wait(1.0)
	# Stand by the counter, looking down at the notepad.
	player.global_position = pad.global_position + Vector3(0, 1.5, -5)
	player.look_at(Vector3(pad.global_position.x, player.global_position.y, pad.global_position.z))
	player.pitch = -35.0
	player.head.rotation.x = deg_to_rad(player.pitch)
	await _shot("drawing_1_counter")
	Input.action_press("right_hand")
	await _frames(2)
	player.right_arm.grab(pad)
	Input.action_press("grab_right")
	player.pitch = 0.0
	player.head.rotation.x = 0.0
	await _wait(0.5)
	await _shot("drawing_2_held")
	Input.action_press("grab_left")
	await _wait(0.5)
	await _shot("drawing_3_using_tutorial")
	# Tear the tutorial page off, use it again and scribble.
	Input.action_release("grab_left")
	Input.action_press("left_hand")
	await _frames(3)
	Input.action_press("grab_left")
	await _wait(0.5)
	await _shot("drawing_4_tutorial_page")
	Input.action_release("grab_left")
	Input.action_release("left_hand")
	await _frames(5)
	Input.action_press("grab_left")
	await _wait(0.3)
	var drawing := DrawTexture.of(pad)
	var cam := player.camera
	var vp := get_root()
	var size := Vector2(vp.get_visible_rect().size)
	# A smiley, through the screen as the pencil would go.
	var strokes := []
	var face := []
	for i in 41:
		face.append(Vector2(0.5, 0.52) + Vector2.from_angle(TAU * i / 40.0) * Vector2(0.1, 0.17))
	strokes.append(face)
	strokes.append([Vector2(0.46, 0.46), Vector2(0.46, 0.49)])
	strokes.append([Vector2(0.54, 0.46), Vector2(0.54, 0.49)])
	var smile := []
	for i in 11:
		smile.append(Vector2(0.5, 0.54) + Vector2.from_angle(PI * (0.15 + 0.7 * i / 10.0)) * Vector2(0.06, 0.08))
	strokes.append(smile)
	for s in strokes:
		for p in s:
			var screen: Vector2 = p * size
			var hit = drawing.uv_on_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
			if hit:
				drawing.draw_at(hit["uv"])
				usable_pencil(pad, hit["point"])
			await process_frame
		drawing.end_stroke()
	await _shot("drawing_5_scribble")
	Input.action_release("grab_left")
	Input.action_press("left_hand")
	await _frames(3)
	Input.action_press("grab_left")
	await _wait(0.6)
	await _shot("drawing_6_torn_page")
	quit(0)


func usable_pencil(pad: Node, point: Vector3) -> void:
	var u := ObjectUsable.of(pad)
	if u and is_instance_valid(u._pencil):
		u._pencil.global_position = point


func _shot(name: String) -> void:
	await _frames(4)
	get_root().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
