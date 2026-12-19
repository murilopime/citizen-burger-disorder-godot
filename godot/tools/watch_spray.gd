extends SceneTree
## Visual check of the fire extinguisher in the player's hand (needs a
## window): the player holds it in the left hand, sprays with the right grab
## button for a second, lets go, and screenshots show the spray dying away.
## usage: godot --path . --script res://tools/watch_spray.gd -- <out dir>

var out_dir := ""
var _shot := 0


func _init() -> void:
	out_dir = OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	var game: Node3D = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await physics_frame
	TimeOfDay.instance._elapsed = 4.0 * 60.0
	var player: Player = game.find_children("*", "Player", true, false)[0]
	var ext: RigidBody3D = game.get_node("Level/FireExtinguisher")
	player.global_position = ext.global_position + Vector3(0, 0, 3)
	player.rotation.y = 0.0
	player.pitch = -10.0
	await create_timer(0.5).timeout
	Input.action_press("left_hand")
	await physics_frame
	player.left_arm._grab(ext)
	Input.action_press("grab_left")
	await create_timer(0.5).timeout
	Input.action_press("grab_right")
	await create_timer(1.0).timeout
	await _snap("spraying")
	# Drop the extinguisher while still spraying, then let go of the spray.
	Input.action_release("grab_left")
	await create_timer(0.1).timeout
	Input.action_release("grab_right")
	Input.action_release("left_hand")
	for i in 10:
		await create_timer(0.25).timeout
		await _snap("released_%.2fs" % ((i + 1) * 0.25))
	quit()


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out_dir + "/spray_%02d_%s.png" % [_shot, what])
	_shot += 1
