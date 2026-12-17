extends SceneTree
## Visual rat check (needs a window, not --headless): food is dropped west of
## the fire-extinguisher counter, rats are sent for it through the kitchen, and
## a fixed camera watches the counter corner where they used to get stuck.
## Saves a screenshot every 2 game seconds and logs every rat.
## usage: godot --path . --script res://tools/watch_rats.gd -- <out dir> [seconds]

const CAMERA_POS := Vector3(27, 6.5, 16)
const LOOK_AT := Vector3(21, 1, 9.5)
const FOOD_SPOT := Vector3(-2, 0, 5)  ## y is replaced with the floor height

var out_dir := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	var seconds := float(args[1]) if args.size() > 1 else 60.0
	await process_frame
	get_root().size = Vector2i(960, 540)
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	current_scene = level
	await physics_frame
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.global_position = CAMERA_POS
	cam.look_at(LOOK_AT)
	cam.current = true
	TimeOfDay.instance._elapsed = 4.0 * 60.0  # noon: daylight for the pictures

	var ft: FloorTrigger = level.get_node("!FloorTrigger/FloorTrigger")
	var patty: RigidBody3D = level.get_node("Patty")
	var floor_y: float = level.get_node("Spawn").global_position.y
	patty.global_position = Vector3(FOOD_SPOT.x, floor_y, FOOD_SPOT.z)
	await create_timer(1.0).timeout
	var rats: Array[Rat] = []
	for i in 3:
		rats.append(ft.spawn_rat(patty.global_position))

	var t := 0.0
	var shot := 0
	while t < seconds:
		await create_timer(2.0).timeout
		t += 2.0
		get_root().get_texture().get_image().save_png(out_dir + "/rats_%03d.png" % shot)
		shot += 1
		for r in rats:
			if not is_instance_valid(r) or not r.is_physics_processing():
				continue
			var nxt := "-"
			if not r.path_to_follow.is_empty():
				nxt = "%s%s" % [r.path_to_follow[0].name, r.path_to_follow[0].global_position.snapped(Vector3.ONE * 0.1)]
			print("t=%3.0f %s pos=%s next=%s stuck=%d food=%s stolen=%s" % [t, r.body.name,
				r.body.global_position.snapped(Vector3.ONE * 0.1), nxt, r._stuck_count,
				r._target_food != null, r.stolen_food != null])
	print("DONE %d screenshots" % shot)
	quit()
