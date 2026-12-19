extends SceneTree
## Headless check: the grill sizzle starts when a patty lands on the grill and
## fades out slowly (not cut) once the patty is taken off.
## usage: godot --headless --path . --script res://tools/test_sizzle.gd

var failures := 0


func _init() -> void:
	var level: Node3D = load("res://assets/testArea01.tscn").instantiate()
	get_root().add_child(level)
	await process_frame
	var grill: Area3D = level.get_node("~triggerGrill")
	var heat := grill.get_node("Grill") as HeatSource
	var patty: RigidBody3D = level.get_node("Patty")
	patty.global_position = grill.global_position + Vector3(0, 0.5, 0)
	for i in 30:
		await physics_frame
	_check(heat._playing.has(patty), "sizzle starts when the patty lands on the grill")
	var p: AudioStreamPlayer3D = heat._playing.get(patty)
	patty.freeze = true
	patty.global_position = grill.global_position + Vector3(0, 0, 8)
	for i in 6:
		await physics_frame
	_check(not heat._playing.has(patty), "the grill lets go of the sound when the patty leaves")
	await create_timer(0.8).timeout
	var mid := p.volume_db if is_instance_valid(p) else 999.0
	print("volume 0.8 s after: %.1f dB" % mid)
	_check(mid < -5.0 and mid > -40.0, "0.8 s later the sound is quieter but still there")
	await create_timer(2.2).timeout
	_check(not is_instance_valid(p), "the sound is gone after the fade")
	print("RESULT failures=%d" % failures)
	quit(0 if failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
