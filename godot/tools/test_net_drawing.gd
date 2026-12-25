extends "res://tools/test_net_things.gd"
## Headless check of online play, drawings (see net_test.gd):
##   pad: what a guest or the host writes on the notepad is there for
##     everybody, to the pixel, also for who comes later; the page torn off is
##     in the hand at once, the same for all, even when let go of right away;
##     the sink washes it; who may not tear a page off gets the notepad back;
##   board: all draw and rub out on the same bit of the whiteboard at the same
##     time, and see the same in the end, also who comes in the middle of it;
##   bad: both over a bad connection;
##   bad_stall: nothing comes through for some seconds, while everybody goes
##     on: afterwards all is the same again; nothing comes through any more:
##     everybody is told, and can come back.
## usage: godot --headless --path . --script res://tools/test_net_drawing.gd -- <pad|board|bad|bad_stall>
## (about 40 s each; they can run at the same time)

const BY_COUNTER := {"Hosty": Vector3(10, 3.68, 7), "Ann": Vector3(13.4, 3.68, 7), "Bob": Vector3(16, 3.68, 7), "Cat": Vector3(4, 60, 9)}

var _tore_in := -1  ## ms from the click to the page in the other hand
var _most_unsure := 0


func _scenarios() -> Dictionary:
	return {"pad": 25151, "board": 25153, "bad": 25155, "bad_stall": 25157}


func pad() -> void:
	await _everybody(["Ann", "Bob"])
	_stand(BY_COUNTER["Hosty"])
	await _same_drawings(["Ann", "Bob"], "at first")
	await _write_and_tear()
	# The host's turn.
	var notepad := _notepad()
	_press("right_hand")
	_press("grab_right")
	await physics_frame
	_me().right_arm.drop()
	_me().right_arm.grab(notepad)
	await _wait(0.3)
	_release("grab_right")
	_release("right_hand")
	_scribble(5, 12)
	await _same_drawings(["Ann", "Bob"], "the host writes")
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	await _same_drawings(["Ann", "Bob", "Cat"], "for who came later")
	await _click("grab_left")
	await _click("grab_right")
	var page := _me().left_arm.held
	_check(page != null and _ink(page) > 100 and _ink(notepad) == 0, "the host tears it off")
	await _same_drawings(["Ann", "Bob", "Cat"], "the host's page")
	await _in_hand(SharedWorld.thing_of(page), 1, -1, ["Ann", "Bob", "Cat"], "the host's other hand")
	# Not hers to tear off.
	_scribble(6, 10)
	await _same_drawings(["Ann", "Bob", "Cat"], "written again")
	var before := _look()
	_tell("Bob", "_tear_anyway", [SharedWorld.thing_of(notepad)])
	await _wait(1.0)
	_check(_look()["things"].size() == before["things"].size() and _ink(notepad) > 100, "nobody else tears a page off it")
	await _same_drawings(["Ann", "Bob", "Cat"], "still written on")
	_check(_seen("Bob")["pages"] == before["pages"], "and Bob has no page left over (%d)" % _seen("Bob")["pages"])
	_me().left_arm.drop()
	_me().right_arm.drop()
	await _wait(1.0)
	# Washed.
	page.global_position = _water() + Vector3(0, 0.5, 0)
	await _until(func(): return _ink(page) == 0, 3.0)
	_check(_ink(page) == 0, "the sink washes the page")
	await _same_drawings(["Ann", "Bob", "Cat"], "washed")
	_check_logs()


func board() -> void:
	await _everybody(["Ann", "Bob"])
	await _all_on_the_board(["Ann", "Bob"], 6.0, "Cat")
	_check_logs()


func bad() -> void:
	await _everybody(["Ann", "Bob"])
	_stand(BY_COUNTER["Hosty"])
	await _write_and_tear()
	await _all_on_the_board(["Ann", "Bob"], 4.0)
	_check_logs()


func bad_stall() -> void:
	await _everybody(["Ann"])
	_stand(BY_COUNTER["Hosty"])
	var mine := _put("patty", ON_FLOOR)
	var hers := _put("cheese", ON_FLOOR + Vector3(3, 0, 0))
	var both := _put("bacon", ON_FLOOR + Vector3(6, 0, 0))
	await _wait(1.5)
	await _same(["Ann"], "before")
	line.is_dead = true
	await _wait(0.3)
	_doodle(1, 2.0)
	_tell("Ann", "_doodle", [2, 2.0])
	_tell("Ann", "_take", [SharedWorld.thing_of(hers)])
	_press("right_hand")
	_press("grab_right")
	await physics_frame
	_me().right_arm.drop()
	_me().right_arm.grab(both)
	mine.global_position += Vector3(-2, 1, 0)
	mine.sleeping = false
	_put("bun-top", ON_FLOOR + Vector3(0, 0, 2))
	await _wait(3.2)
	_check(current_scene.players.size() == 2 and _seen("Ann")["state"] == Net.State.GUEST, "nothing comes through for 3.5 s, and nobody is thrown out")
	var before: Dictionary = _seen("Ann")["drawings"]
	_check(before != _look()["drawings"], "(they see different things)")
	line.is_dead = false
	var from := Time.get_ticks_msec()
	await _until(func(): return hers.has_meta("held_by"), 10.0)
	_check(hers.has_meta("held_by"), "Ann got what she took, after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	await _until(func(): return _differences("Ann")[0].is_empty(), 5.0)
	await _same(["Ann"], "all the same again, after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	# (What was drawn meanwhile is sent again and again, at ever longer intervals.)
	await _same_drawings(["Ann"], "all the same again", 15000)
	print("   the drawings after %.1f s" % ((Time.get_ticks_msec() - from) / 1000.0))
	_release("grab_right")
	_release("right_hand")
	# For good.
	line.is_dead = true
	from = Time.get_ticks_msec()
	await _until(func(): return current_scene.players.size() == 1 and _seen("Ann")["why"] != "", 20.0)
	_check(current_scene.players.size() == 1 and "lost" in _seen("Ann")["why"], "both notice when it stays so, after %.1f s: %s" % [(Time.get_ticks_msec() - from) / 1000.0, _seen("Ann")["why"]])
	_check(not hers.has_meta("held_by"), "what she held falls")
	line.is_dead = false
	_tell("Ann", "_release", ["grab_right"])
	_tell("Ann", "_release", ["right_hand"])
	await _wait(1.0)
	_tell("Ann", "_join")
	await _until(func(): return current_scene.players.size() == 2 and _seen("Ann").get("synced", false), 15.0)
	await _same(["Ann"], "back again")
	await _same_drawings(["Ann"], "back again")
	_check_logs()


## Ann writes on the notepad and tears two pages off.
func _write_and_tear() -> void:
	var notepad := _notepad()
	var id := SharedWorld.thing_of(notepad)
	_tell("Ann", "_stand", [BY_COUNTER["Ann"]])
	_tell("Bob", "_stand", [BY_COUNTER["Bob"]])
	await _wait(0.3)
	_tell("Ann", "_take", [id])
	await _until(func(): return notepad.has_meta("held_by"), 3.0)
	_check(notepad.has_meta("held_by"), "Ann has the notepad")
	_tell("Ann", "_free_hands")
	await _wait(0.6)
	_tell("Ann", "_click", ["grab_left"])
	await _wait(0.4)
	_check(_seen("Ann")["writing"], "she writes on it")
	var things: int = _look()["things"].size()
	_tell("Ann", "_scribble", [1, 60])
	await _until(func(): return _ink(notepad) > 20, 1.5)
	var some := _ink(notepad)
	await _wait(1.5)
	_check(some > 20 and some < _ink(notepad), "the host sees it while she writes")
	_check(_ink(notepad) > 300, "and all of it (%d)" % _ink(notepad))
	await _same_drawings(["Ann", "Bob"], "Ann writes")
	var written := _picture(notepad).get_region(DrawTexture.PAGE)
	_tell("Ann", "_tear")
	var ann: Player = _player("Ann")
	await _until(func(): return ann.left_arm.held != null, 3.0)
	var page := ann.left_arm.held
	_check(page != null and _ink(page) > 100 and _ink(notepad) == 0, "she tears the page off")
	_check(page != null and _picture(page).get_data() == written.get_data(), "with just what she wrote")
	await _same_drawings(["Ann", "Bob"], "the page")
	await _in_hand(SharedWorld.thing_of(page), current_scene.players.find_key(ann), -1, ["Ann", "Bob"], "Ann's other hand")
	await _in_hand(id, current_scene.players.find_key(ann), 1, ["Ann", "Bob"], "Ann's first hand (the notepad)")
	_check(_seen("Ann")["tore_in"] in range(0, 80), "it was in her hand at once (%d ms)" % _seen("Ann")["tore_in"])
	_tell("Ann", "_click", ["grab_left"])
	await _until(func(): return ann.left_arm.held == null, 3.0)
	await _wait(1.5)
	await _same(["Ann", "Bob"], "she lets go of it")
	# The next one, let go of before the host has heard of it.
	_tell("Ann", "_scribble", [2, 10])
	await _wait(0.6)
	_tell("Ann", "_tear_and_drop")
	await _wait(2.0)
	await _same(["Ann", "Bob"], "a page let go of right away")
	await _same_drawings(["Ann", "Bob"], "a page let go of right away")
	# And one that goes to her other hand before that. (She has put the notepad down.)
	_tell("Ann", "_scribble", [3, 10])
	await _wait(0.6)
	_tell("Ann", "_tear_and_swap")
	await _wait(2.0)
	await _same(["Ann", "Bob"], "a page that changed hands right away")
	_check(ann.right_arm.held != null and ann.right_arm.held != notepad and ann.left_arm.held == null, "it is in the right hand")
	_check(_look()["things"].size() == things + 3, "three new things (%d)" % (_look()["things"].size() - things))
	_tell("Ann", "_drop_all")
	await _wait(1.5)
	await _same(["Ann", "Bob"], "all let go of")
	await _same_drawings(["Ann", "Bob"], "all let go of")


## Everybody draws and rubs out in the same place for some seconds.
func _all_on_the_board(names: Array, seconds: float, late := "") -> void:
	var whiteboard := SharedWorld.me.board
	for i in names.size():
		_tell(names[i], "_doodle", [i + 1, seconds])
	if late != "":
		_start(late)
	_doodle(0, seconds)
	await _wait(seconds * 0.5)
	_check(not whiteboard._others.is_empty(), "the others' pens are on the board")
	if late != "":
		await _until(func(): return _seen(late).get("synced", false), 15.0)
		_tell(late, "_doodle", [3, 2.0])
		names = names + [late]
	await _wait(seconds * 0.5 + 0.5)
	await _until(func(): return names.all(func(who): return not _seen(who)["doodling"]), 5.0)
	await _same_drawings(names, "all on the whiteboard at once")
	_check(_colors(whiteboard.image) >= 4, "with %d colours on it" % _colors(whiteboard.image))
	for who in names:
		print("   %s drew up to %d strokes ahead of the host" % [who, _seen(who)["unsure"]])
	await _wait(1.0)
	_check(whiteboard._others.is_empty() and whiteboard._pens[1].transform == whiteboard._pen_homes[1], "the pens go back to the ledge")


# --- what there is to compare -------------------------------------------------

func _same_drawings(names: Array, when: String, longest := 4000) -> void:
	var end := Time.get_ticks_msec() + int(longest * patience)
	while Time.get_ticks_msec() < end and not names.all(func(who): return _seen(who).get("drawings") == _look()["drawings"] and _seen(who).get("left_unsure") == 0):
		await _wait(0.2)
	for who in names:
		var here: Dictionary = _look()["drawings"]
		var there: Dictionary = _seen(who).get("drawings", {})
		_check(here == there and here.size() >= 2, "%s: %s sees the same %d drawings%s" % [when, who, here.size(), "" if here == there else " NOT: %s, not %s" % [there, here]])
	_check(names.all(func(who): return _seen(who).get("left_unsure", 0) == 0), "%s: the host has all of it" % when)


func _look() -> Dictionary:
	var out := super()
	out["drawings"] = {}
	out["tore_in"] = _tore_in
	out["unsure"] = _most_unsure
	out["doodling"] = _doodling
	out["writing"] = ObjectUsable.in_use != null
	out["pages"] = 0
	var world := SharedWorld.me
	if world == null or world.board == null:
		return out
	out["drawings"][0] = hash(world.board.image.get_data())
	for id in world.things:
		if world._drawing(id):
			out["drawings"][id] = hash(world._drawing(id).image.get_data())
	out["pages"] = current_scene.find_children("*", "RigidBody3D", true, false).filter(func(b): return DrawTexture.of(b) != null).size()
	out["left_unsure"] = world._unsure.values().reduce(func(sum, list): return sum + list.size(), 0)
	return out


func _notepad() -> RigidBody3D:
	return current_scene.level.find_child("notepad", true, false)


func _water() -> Vector3:
	var sink: UnityComponent = current_scene.level.find_children("Sink", "Node", true, false).filter(func(n): return n is UnityComponent)[0]
	return sink.trigger_area().global_position


## Dark pixels, of every fourth.
func _ink(paper: Node) -> int:
	var image := DrawTexture.of(paper).image
	var n := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			n += int(image.get_pixel(x, y).v < 0.5)
	return n


func _picture(paper: Node) -> Image:
	return DrawTexture.of(paper).image.duplicate()


func _colors(image: Image) -> int:
	var seen := {}
	for y in range(0, image.get_height(), 3):
		for x in range(0, image.get_width(), 3):
			seen[image.get_pixel(x, y)] = true
	return seen.size()


# --- what the others are told to do (the host does some of it too) ------------

var _doodling := false


func _arrived() -> void:
	_stand(BY_COUNTER[_name])


func _click(action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	for i in 3:
		await physics_frame
		await process_frame
	Input.action_release(action)
	for i in 3:
		await physics_frame
		await process_frame


func _free_hands() -> void:
	_release("grab_right")
	_release("right_hand")


## A line of `count` points on the page, one each frame.
func _scribble(from_seed: int, count: int) -> void:
	seed(from_seed)
	var paper := DrawTexture.of(_notepad())
	var middle := Vector2(DrawTexture.PAGE.get_center()) / DrawTexture.SIZE
	for i in count:
		paper.draw_at(middle + Vector2(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)))
		if i % 20 == 19:
			paper.end_stroke()
		await physics_frame
	paper.end_stroke()


func _tear() -> void:
	await process_frame
	var from := Time.get_ticks_msec()
	Input.action_press("grab_right")
	while _me().left_arm.held == null and Time.get_ticks_msec() - from < 3000:
		await process_frame
	_tore_in = Time.get_ticks_msec() - from
	Input.action_release("grab_right")


func _tear_off() -> RigidBody3D:
	var usable := ObjectUsable.of(_notepad())
	usable._arm = _me().right_arm
	usable._start_using()
	usable._tear_page()
	return _me().left_arm.held


func _tear_and_drop() -> void:
	_tear_off()
	await physics_frame
	_me().left_arm.drop()


func _tear_and_swap() -> void:
	var page := _tear_off()
	await physics_frame
	_me().left_arm.drop()
	_me().right_arm.drop()
	_me().right_arm.grab(page)


func _drop_all() -> void:
	_me().left_arm.drop()
	_me().right_arm.drop()


func _tear_anyway(id: int) -> void:
	var notepad: RigidBody3D = SharedWorld.me.things[id].body
	var page := DrawTexture.of(notepad).tear_page(Transform3D(Basis(), _me().global_position + Vector3(0, 1, -1)))
	SharedWorld.tore(notepad, page, _me().left_arm)
	_me().left_arm.grab(page)


## Lines this way and that, a little rubbing out in between.
func _doodle(from_seed: int, seconds: float) -> void:
	_doodling = true
	seed(from_seed)
	var whiteboard := SharedWorld.me.board
	var at := Vector2(500, 300)
	var end := Time.get_ticks_msec() + seconds * 1000.0
	var step := 0
	while Time.get_ticks_msec() < end:
		if step % 40 == 0:
			whiteboard.color = randi() % Whiteboard.COLORS.size()
		var to := (at + Vector2(randf_range(-40, 40), randf_range(-40, 40))).clamp(Vector2(400, 220), Vector2(600, 380))
		whiteboard.paint(at, to, step % 40 > 30)
		at = to
		step += 1
		_most_unsure = maxi(_most_unsure, SharedWorld.me._unsure.get(0, []).size())
		await physics_frame
	_doodling = false
