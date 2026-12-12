extends SceneTree
## Debug run: the real game scene at 8x speed for one whole day (about 2
## minutes). Logs NPCs and orders every game hour and saves screenshots at a
## few hours. Needs a window (not --headless).
## usage: godot --path . --script res://tools/fast_day.gd -- <screenshot dir>

const SPEED := 8.0
const SHOTS := [10, 16, 20]

var out_dir := ""
var orders := 0
var spawned := 0
var seen := {}


func _init() -> void:
	out_dir = OS.get_cmdline_user_args()[0]
	await process_frame
	get_root().size = Vector2i(960, 540)
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_root().add_child(game)
	current_scene = game
	await process_frame
	Engine.physics_ticks_per_second = int(60 * SPEED)  # same physics step as 1x
	Engine.max_physics_steps_per_frame = int(8 * SPEED)
	Engine.time_scale = SPEED
	for t in game.find_children("Table", "Node", true, false):
		if t is Table:
			(t as Table).served.connect(func(_o, _e, _p): pass)
	var last_hour := -1
	var taken := {}
	while TimeOfDay.current_time < 21.9:
		await process_frame
		for n in NPC.all:
			if not seen.has(n):
				seen[n] = true
				spawned += 1
		var hour := int(TimeOfDay.current_time)
		if hour != last_hour:
			last_hour = hour
			var seated := NPC.all.filter(func(n): return n.currently_wants == NPC.Wants.TO_EAT).size()
			var open := 0
			for t in game.find_children("Table", "Node", true, false):
				if t is Table and not (t as Table).food_order.is_empty():
					open += 1
			var light: DirectionalLight3D = game.find_child("Light_2", true, false)
			print("%s  light=%.2f  npcs=%2d  seated=%d  open orders=%d  spawned so far=%d  next group in %.0fs" % [
				TimeOfDay.clock_text(TimeOfDay.current_time), light.light_energy, NPC.all.size(), seated, open, spawned,
				SpawnNPC._next_group_at - SpawnNPC._group_clock])
		if hour in SHOTS and not taken.has(hour):
			taken[hour] = true
			get_root().get_texture().get_image().save_png(out_dir + "/day_%02d.png" % hour)
	print("DONE day finished, %d NPCs spawned in total" % spawned)
	quit()
