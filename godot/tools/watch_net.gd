extends SceneTree
## Visual check of online play (needs a window): the Multiplayer page, the
## host's pause menu, and another player in the restaurant, near and far, from
## the front and the back. The other player is a second game without a window.
## usage: godot --path . --script res://tools/watch_net.gd -- <out dir>

const PORT := 25109
const THERE := Vector3(4, 3.68, 4)

var out_dir := ""


func _init() -> void:
	Net.use_router = false
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args[0] == "guest":
		_guest()
		return
	out_dir = args[0]
	get_root().size = Vector2i(960, 540)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(1.0).timeout
	await _snap("menu")
	current_scene._online.open("Could not open port 25001. Is another game using it?")
	current_scene._main.visible = false
	await create_timer(0.2).timeout
	await _snap("page")
	Net.of(self).host("Hosty", PORT, "127.0.0.1")
	change_scene_to_file("res://scenes/game.tscn")
	await create_timer(1.0).timeout
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tools/watch_net.gd", "--", "guest"])
	var end := Time.get_ticks_msec() + 15000
	while current_scene.players.size() < 2 and Time.get_ticks_msec() < end:
		await create_timer(0.1).timeout
	await create_timer(2.0).timeout
	var me: Player = current_scene.players[1]
	me.set_physics_process(false)
	for view in [["badge", Vector3(0, -1.2, -2.2)], ["front", Vector3(0, 0, -6)], ["side", Vector3(4, 0.5, -4)], ["back", Vector3(0, 0, 7)], ["far", Vector3(-9, 0, -6)]]:
		me.global_position = THERE + view[1]
		me.rotation.y = atan2(view[1].x, view[1].z)
		me.pitch = -12.0
		me.head.rotation.x = deg_to_rad(me.pitch)
		await create_timer(0.3).timeout
		await _snap(view[0])
	get_nodes_in_group("pause_menu")[0].open()
	await create_timer(0.2).timeout
	await _snap("pause")
	OS.kill(pid)
	quit()


func _guest() -> void:
	Net.of(self).join("Murilo", "127.0.0.1", PORT)
	await Net.me.joined
	change_scene_to_file("res://scenes/game.tscn")
	await create_timer(0.5).timeout
	var player: Player = current_scene.players[Net.my_id()]
	player.global_position = THERE
	player.rotation.y = 0.0
	Input.action_press("right_hand")


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out_dir + "/net_%s.png" % what)
