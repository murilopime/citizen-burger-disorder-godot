extends "res://tools/test_net_things.gd"
## Headless check of online play, the chat (see net_test.gd), with keys as
## they come from a keyboard:
##   talk: the others read along word by word, also what is changed or dropped
##     again; six lines at most, that fade; the typed keys do not move the
##     player, stretch arms, open the pause menu or stop the drawing; what is
##     in the hand stays there; strange lines do no harm.
## usage: godot --headless --path . --script res://tools/test_net_chat.gd -- talk
## (about 40 s)


func _scenarios() -> Dictionary:
	return {"talk": 25161}


func talk() -> void:
	await _everybody(["Ann", "Bob"])
	_tell("Ann", "_stand", [PLACES["Ann"]])
	await _wait(0.3)
	var ann := _player("Ann")
	var stood := ann.global_position
	_tell("Ann", "_type", ["\n"])
	await _wait(0.4)
	_check(_seen("Ann")["typing"], "Enter opens the chat")
	_tell("Ann", "_type", ["we need qe"])
	await _says(["Hosty", "Bob"], ["Ann: we need"], "the finished words can be read")
	_check(ann.global_position.distance_to(stood) < 0.05 and not ann.left_arm.visible and not ann.right_arm.visible, "the keys do not move her or her arms")
	_tell("Ann", "_type", ["\b\bbuns \b\b\bger buns"])
	await _says(["Hosty", "Bob"], ["Ann: we need buger"], "and what became of them")
	_tell("Ann", "_type", ["\n"])
	await _says(["Hosty", "Ann", "Bob"], ["Ann: we need buger buns"], "the whole line")
	_check(not _seen("Ann")["typing"], "Enter closes it")
	await _type("\nok ")
	await _says(["Ann", "Bob"], ["Ann: we need buger buns", "Hosty: ok"], "the host answers")
	_tell("Bob", "_type", ["\nme too\n"])
	await _says(["Hosty", "Ann", "Bob"], ["Ann: we need buger buns", "Hosty: ok", "Bob: me too"], "somebody else in between")
	await _type("boss\n")
	await _says(["Hosty", "Ann", "Bob"], ["Ann: we need buger buns", "Hosty: ok boss", "Bob: me too"], "and the rest of his")
	# Esc.
	_tell("Bob", "_type", ["\nnever mind this\u001b"])
	await _until(func(): return _seen("Bob")["typing"], 2.0)
	await _until(func(): return not _seen("Bob")["typing"], 3.0)
	_check(not _seen("Bob")["typing"] and not _seen("Bob")["paused"], "Esc closes the chat, and does not open the menu")
	await _says(["Hosty", "Ann", "Bob"], ["Ann: we need buger buns", "Hosty: ok boss", "Bob: me too"], "nobody sees what was dropped")
	_tell("Bob", "_type", ["\n\n"])
	await _wait(0.4)
	_check(_chat()._lines.size() == 3 and not _seen("Bob")["typing"], "nothing is said with nothing")
	# Six lines, that go away.
	for i in 5:
		_tell("Bob", "_type", ["\nline %d\n" % i])
	await _says(["Hosty", "Ann"], ["Bob: me too", "Bob: line 0", "Bob: line 1", "Bob: line 2", "Bob: line 3", "Bob: line 4"], "the last six")
	_check(_chat()._text.modulate.a == 1.0, "they show")
	await _wait(Chat.FADE_AFTER + Chat.FADE + 0.5)
	_check(_chat()._text.modulate.a == 0.0 and _seen("Ann")["faded"], "and go away")

	# With something in the hand.
	var patty := _put("patty", ON_FLOOR)
	await _wait(0.8)
	var id := SharedWorld.thing_of(patty)
	_tell("Ann", "_take", [id])
	await _until(func(): return patty.has_meta("held_by"), 3.0)
	_tell("Ann", "_type", ["\n"])
	await _wait(0.3)
	_tell("Ann", "_release", ["grab_right"])
	_tell("Ann", "_release", ["right_hand"])
	_tell("Ann", "_type", ["got it"])
	await _wait(0.6)
	_check(patty.has_meta("held_by"), "what she holds stays in her hand while she types")
	_tell("Ann", "_type", ["\n"])
	await _wait(0.6)
	_tell("Ann", "_press", ["right_hand"])
	_tell("Ann", "_press", ["grab_right"])
	await _wait(1.0)
	_check(patty.has_meta("held_by"), "and when she takes hold again right after")
	_tell("Ann", "_type", ["\n"])
	await _wait(0.3)
	_tell("Ann", "_release", ["grab_right"])
	_tell("Ann", "_release", ["right_hand"])
	_tell("Ann", "_type", ["bye\n"])
	await _wait(PlayerArm.AFTER_CHAT + 0.8)
	_check(not patty.has_meta("held_by") and not ann.right_arm.visible, "or it falls")

	# At the whiteboard.
	_tell("Bob", "_at_board")
	await _wait(0.5)
	_check(_seen("Bob")["drawing"], "Bob is at the whiteboard")
	_tell("Bob", "_type", ["\nqe eq\n"])
	await _wait(0.6)
	_check(_seen("Bob")["drawing"] and _chat()._lines[-1].text == "qe eq", "typing does not stop him")

	# What no keyboard types.
	_tell("Bob", "_say_raw", ["a\nb\t" + "x".repeat(5000)])
	await _until(func(): return _seen("Ann")["chat"][-1].begins_with("Bob: abxxx"), 1.5)
	_check(_chat()._lines[-1].text.length() == Net.LINE_LENGTH and _seen("Ann")["chat"][-1].begins_with("Bob: abxxx"), "a strange line is cleaned up")
	_start("Cat")
	await _until(func(): return _seen("Cat").get("synced", false), 15.0)
	_tell("Cat", "_type", ["\nhi\n"])
	await _says(["Cat"], ["Cat: hi"], "who comes later can talk")
	await _until(func(): return _chat()._lines[-1].text == "hi" and _seen("Ann")["chat"][-1] == "Cat: hi", 1.5)
	_check(_chat()._lines[-1].text == "hi" and _seen("Ann")["chat"][-1] == "Cat: hi", "and is heard")
	_check_logs()


## What they read in the chat (soon).
func _says(names: Array, lines: Array, what: String) -> void:
	var reads := func(who: String) -> bool:
		return lines == (_look()["chat"] if who == "Hosty" else _seen(who).get("chat"))
	await _until(func(): return names.all(reads), 2.5)
	for who in names:
		_check(reads.call(who), "%s: %s reads %s" % [what, who, _look()["chat"] if who == "Hosty" else _seen(who).get("chat")])


func _chat() -> Chat:
	return current_scene.find_children("*", "Chat", true, false)[0] if current_scene else null


func _look() -> Dictionary:
	var out := super()
	var chat: Chat = _chat() if SharedWorld.me else null
	out["chat"] = chat._lines.map(func(line): return "%s: %s" % [line.username, line.text]) if chat else []
	out["faded"] = chat != null and chat._text.modulate.a == 0.0
	out["typing"] = Chat.is_typing
	out["paused"] = PauseMenu.is_open
	out["drawing"] = ObjectUsable.in_use is Whiteboard
	return out


# --- what the others are told to do -------------------------------------------

var _typing_now := false


## Presses the keys of `text` one after the other: \n is Enter, \b Backspace.
func _type(text: String) -> void:
	while _typing_now:
		await process_frame
	_typing_now = true
	for c in text:
		var key := InputEventKey.new()
		key.keycode = {"\n": KEY_ENTER, "\b": KEY_BACKSPACE, "\u001b": KEY_ESCAPE}.get(c, OS.find_keycode_from_string(c.to_upper()) if c != " " else KEY_SPACE)
		key.physical_keycode = key.keycode
		key.unicode = 0 if c in "\n\b\u001b" else c.unicode_at(0)
		for down in [true, false]:
			key = key.duplicate()
			key.pressed = down
			Input.parse_input_event(key)
			await physics_frame
			await process_frame
	_typing_now = false


func _at_board() -> void:
	SharedWorld.me.board.start_using(_me())


func _say_raw(text: String) -> void:
	Net.me.say(text, true)
