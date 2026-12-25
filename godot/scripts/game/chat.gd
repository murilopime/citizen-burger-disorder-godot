class_name Chat
extends CanvasLayer
## Port of Chat.cs: Enter opens a line to type in, Enter sends it, Esc drops
## it. As in the original the others read along, word by word, and the last
## lines show at the bottom left until nobody has said anything for a while.
## (There, the keys typed also moved the player.)

const SHOWN := 6  ## lines
const FADE_AFTER := 5.0  ## seconds
const FADE := 2.0
const WIDTH := 550.0

static var is_typing := false  ## the keys are for the chat now

var _lines: Array[Line] = []
var _text: Label
var _box: LineEdit
var _quiet_for := INF  ## seconds since something was last said
var _told := ""  ## what the others have of the line being typed
var _is_new_key := false  ## a key was pressed since the box opened


class Line:
	var id := 0  ## the player's
	var username := ""
	var text := ""
	var is_done := false


func _ready() -> void:
	layer = 5  # (over the hint line)
	var column := VBoxContainer.new()
	column.theme = UIStyle.theme()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_END
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	_text = UIStyle.shadow_label("", 20)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH
	_text.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_text)
	_box = LineEdit.new()
	_box.max_length = Net.LINE_LENGTH
	_box.placeholder_text = "Say something (Enter: send, Esc: never mind)"
	_box.context_menu_enabled = false
	_box.modulate.a = 0.0  # (its place is kept, over the hint line)
	_box.editable = false
	_box.focus_mode = Control.FOCUS_NONE
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.text_changed.connect(func(_all): _tell_words())
	_box.text_submitted.connect(_finish)
	column.add_child(_box)
	Net.me.said.connect(_on_said)
	is_typing = false


func _exit_tree() -> void:
	is_typing = false


func _process(delta: float) -> void:
	_quiet_for += delta
	_text.modulate.a = 1.0 if is_typing else 1.0 - clampf((_quiet_for - FADE_AFTER) / FADE, 0.0, 1.0)
	if is_typing and not _box.is_editing():
		_box.edit()  # (a click beside it)


func _input(event: InputEvent) -> void:
	if not is_typing or not event is InputEventKey:
		return
	if event.is_action_pressed("pause"):
		_finish("")
		get_viewport().set_input_as_handled()
	elif event.pressed and not event.echo:
		_is_new_key = true
	elif event.echo and not _is_new_key:
		get_viewport().set_input_as_handled()  # an arm key held since before


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_text_submit") and not is_typing and not PauseMenu.is_open:
		_open()
		get_viewport().set_input_as_handled()


func _open() -> void:
	is_typing = true
	_is_new_key = false
	_told = ""
	_box.text = ""
	_box.modulate.a = 1.0
	_box.editable = true
	_box.focus_mode = Control.FOCUS_ALL
	_box.edit()


func _finish(text: String) -> void:
	is_typing = false
	_box.release_focus()
	_box.modulate.a = 0.0
	_box.editable = false
	_box.focus_mode = Control.FOCUS_NONE
	text = Net.clean_line(text)
	if text != "" or _told != "":
		_say(text, true)


## The others get each word once it is finished (or changed).
func _tell_words() -> void:
	var words := Net.clean_line(_box.text.left(_box.text.rfind(" ") + 1))
	if words != _told:
		_say(words, false)


func _say(text: String, is_done: bool) -> void:
	_told = text
	Net.me.say(text, is_done)
	_on_said(Net.my_id(), text, is_done)


## What this player has said so far of a line: it changes until it is done. (No
## text at all: they thought better of it.)
func _on_said(id: int, text: String, is_done: bool) -> void:
	var i := _lines.size() - 1
	while i >= 0 and (_lines[i].id != id or _lines[i].is_done):
		i -= 1
	if text == "":
		if i >= 0:
			_lines.remove_at(i)
	else:
		if i < 0:
			var line := Line.new()
			line.id = id
			line.username = Net.me.roster[id]["name"]
			_lines.append(line)
			i = _lines.size() - 1
		_lines[i].text = text
		_lines[i].is_done = is_done
		_quiet_for = 0.0
	if _lines.size() > SHOWN:
		_lines.pop_front()
	_text.text = "\n".join(_lines.map(func(line): return "%s: %s" % [line.username, line.text]))
