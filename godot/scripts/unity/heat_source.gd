class_name HeatSource
extends UnityComponent
## Shared logic of Grill.cs / Oven.cs: cooks every Food inside the parent
## trigger Area3D and plays a sound when food enters.

var speed_modifier := 1.0
var sound_field := ""
## The original played the whole clip even after the food was taken off.
## Here the sound fades out slowly once the food that started it leaves.
var fade_on_exit := true
var fade_time := 4.0
var _playing := {}  ## food body -> its AudioStreamPlayer3D
var _area: Area3D
var _sound: AudioStream


func _ready() -> void:
	_area = trigger_area()
	if _area == null:
		push_warning("%s: parent is not an Area3D trigger" % name)
		set_physics_process(false)
		return
	var path := str(field(sound_field, ""))
	if path.begins_with("res://"):
		_sound = load(path)
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func is_for_show() -> bool:
	return true  # (it sizzles; the cooking is up to the host's game)


func notices_for_show() -> bool:
	return true


func _physics_process(delta: float) -> void:
	if Net.is_guest():
		return
	for b in _area.get_overlapping_bodies():
		var food := Food.of(b)
		if food:
			food.cook(delta, speed_modifier)


func _on_body_entered(b: Node3D) -> void:
	if _sound and Food.of(b):
		var p := _play_at(b.global_position)
		if fade_on_exit:
			if _playing.has(b):
				_fade_out(_playing[b])
			_playing[b] = p
			p.finished.connect(_forget_sound.bind(b, p))


func _forget_sound(b: Node3D, p: AudioStreamPlayer3D) -> void:
	if _playing.get(b) == p:
		_playing.erase(b)


func _on_body_exited(b: Node3D) -> void:
	if _playing.has(b):
		_fade_out(_playing[b])
		_playing.erase(b)


func _play_at(pos: Vector3) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _sound
	spawn_in_world(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Lowers the volume little by little, then stops the sound.
func _fade_out(p: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(p) or not p.playing:
		return
	var tw := p.create_tween()
	# Lowering the loudness (not the dB) evenly: it drops slowly at first and
	# only goes quiet near the end.
	tw.tween_property(p, "volume_linear", 0.0, fade_time).from(p.volume_linear)
	tw.tween_callback(p.queue_free)
