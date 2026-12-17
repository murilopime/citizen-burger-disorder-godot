extends SceneTree
## Visual fire check (needs a window, not --headless): a fixed camera looks at
## the grill; a patty and a box catch fire, then more things burn together
## until a big fire starts, and the fire extinguisher sprays them out.
## Saves a screenshot at every step.
## usage: godot --path . --script res://tools/watch_fire.gd -- <out dir>

var out_dir := ""
var _shot := 0


func _init() -> void:
	out_dir = OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	current_scene = level
	await physics_frame
	TimeOfDay.instance._elapsed = 4.0 * 60.0  # noon: daylight for the pictures

	var grill: Area3D = level.get_node("~triggerGrill")
	var patty: RigidBody3D = level.get_node("Patty")
	var box: RigidBody3D = level.get_node("Box")
	var ext: RigidBody3D = level.get_node("FireExtinguisher")
	var spray := ext.get_node("_Scaled/FireInputController") as FireInputController
	var spot := grill.global_position
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.global_position = spot + Vector3(0, 4, 7)
	cam.look_at(spot)
	cam.current = true

	patty.global_position = spot + Vector3(0, 0.5, 0)
	box.global_position = spot + Vector3(1.5, 1.0, 0)
	await create_timer(1.0).timeout
	Flamable.of(patty).food.food_temp = 200.0  # skip the minute on the grill
	await create_timer(1.5).timeout
	await _snap("patty_burning")
	Flamable.of(box).fire_ignite()
	await create_timer(1.5).timeout
	await _snap("patty_and_box")
	for n in ["Box_2", "Box_3", "Plate", "Tip"]:
		var b: RigidBody3D = level.get_node(n)
		b.global_position = spot + Vector3(randf_range(-1.5, 1.5), 1.0, randf_range(-0.8, 0.8))
		Flamable.of(b).fire_ignite()
	await create_timer(3.0).timeout
	print("big fires: %d, burning: %d" % [FireAnimate.all_big_fires.size(), Flamable.all_fires.size()])
	await _snap("big_fire")

	ext.freeze = true
	ext.global_position = spot + Vector3(-3.5, 2.5, 3.5)
	ext.look_at(spot)
	spray.force_spray = true
	for i in 4:
		await create_timer(0.4).timeout
		await _snap("spraying_%d" % i)
	spray.force_spray = false
	await create_timer(1.0).timeout
	print("after spray: big fires: %d, burning: %d" % [FireAnimate.all_big_fires.size(), Flamable.all_fires.size()])
	await _snap("after")
	quit()


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out_dir + "/fire_%02d_%s.png" % [_shot, what])
	_shot += 1
