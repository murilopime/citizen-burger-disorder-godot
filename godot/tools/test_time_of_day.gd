extends SceneTree
## Headless check of the day cycle: clock text, daylight curve, customer rate
## by hour, and the level's light dimming at night.
## usage: godot --headless --path . --script res://tools/test_time_of_day.gd

var failures := 0


func _init() -> void:
	check(TimeOfDay.clock_text(8.0) == "08:00", "clock at opening shows 08:00")
	check(TimeOfDay.clock_text(13.5) == "13:30", "clock shows 13:30")
	check(is_equal_approx(TimeOfDay.daylight(8.0), 0.0), "dark at 8:00 (dawn)")
	check(is_equal_approx(TimeOfDay.daylight(10.0), 1.0), "full daylight from 10:00")
	check(is_equal_approx(TimeOfDay.daylight(14.0), 1.0), "full daylight in the afternoon")
	check(is_equal_approx(TimeOfDay.daylight(17.5), 0.5), "half light at 17:30")
	check(is_equal_approx(TimeOfDay.daylight(20.0), 0.0), "dark from 19:00")
	check(is_equal_approx(TimeOfDay.spawn_multiplier(8.0), 0.5), "quiet at opening (x0.5)")
	check(is_equal_approx(TimeOfDay.spawn_multiplier(16.0), 2.0), "rush hour around 16:00 (x2)")
	check(is_equal_approx(TimeOfDay.spawn_multiplier(22.0), 1.0), "x1 at closing")

	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	var tod := TimeOfDay.instance
	check(tod != null, "the level has a running TimeOfDay")
	if tod:
		var light: DirectionalLight3D = level.get_node("Light_2")
		var day_energy: float = tod._light_energy[tod._lights.find(light)]
		tod._elapsed = (14.0 - TimeOfDay.START_HOUR) * TimeOfDay.SECONDS_PER_HOUR
		await process_frame
		check(is_equal_approx(light.light_energy, day_energy), "lights at full strength at 14:00")
		tod._elapsed = (20.0 - TimeOfDay.START_HOUR) * TimeOfDay.SECONDS_PER_HOUR
		await process_frame
		check(light.light_energy < day_energy * 0.5, "lights dimmed at 20:00 (%.2f of %.2f)" % [light.light_energy, day_energy])
		check(tod._env.ambient_light_color.r < 0.1, "ambient light near black at night")
		tod._elapsed = (22.0 - TimeOfDay.START_HOUR) * TimeOfDay.SECONDS_PER_HOUR
		await process_frame
		check(TimeOfDay.current_time < 8.1, "day starts over after 22:00 (%.2f)" % TimeOfDay.current_time)
	print("RESULT failures=%d" % failures)
	quit(failures)


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
