class_name Notices
extends CanvasLayer
## Short messages at the top left of the screen that go away by themselves.

const SHOWN := 8.0  ## seconds
const FADE := 1.0

var _list: VBoxContainer


func _ready() -> void:
	_list = VBoxContainer.new()
	_list.theme = UIStyle.theme()
	_list.position = Vector2(16, 44)  # (under the clock)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list)


func say(text: String) -> void:
	var line := UIStyle.shadow_label(text, 20)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(line)
	var tween := line.create_tween()
	tween.tween_interval(SHOWN)
	tween.tween_property(line, "modulate:a", 0.0, FADE)
	tween.tween_callback(line.queue_free)
