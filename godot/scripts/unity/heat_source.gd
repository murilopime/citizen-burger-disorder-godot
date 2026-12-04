class_name HeatSource
extends UnityComponent
## Shared logic of Grill.cs / Oven.cs: cooks every Food inside the parent
## trigger Area3D and plays the sizzle while food is on it.
##
## The original played the whole clip at a fixed point whenever food entered
## (AudioSource.PlayClipAtPoint), so it kept sizzling after the food was taken
## off. Here the sound loops while the food stays, follows it, and fades out
## as soon as it leaves.

const FADE_OUT := 0.3  ## seconds

var speed_modifier := 1.0
var sound_field := ""
var _area: Area3D
var _sound: AudioStream
var _playing := {}  ## food body -> AudioStreamPlayer3D


func _ready() -> void:
	_area = trigger_area()
	if _area == null:
		push_warning("%s: parent is not an Area3D trigger" % name)
		set_physics_process(false)
		return
	var path := str(field(sound_field, ""))
	if path.begins_with("res://"):
		_sound = load(path)
		if _sound is AudioStreamOggVorbis:
			_sound = _sound.duplicate()
			(_sound as AudioStreamOggVorbis).loop = true
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	for b in _area.get_overlapping_bodies():
		var food := Food.of(b)
		if food:
			food.cook(delta, speed_modifier)
	for b in _playing.keys():
		var p: AudioStreamPlayer3D = _playing[b]
		if not is_instance_valid(b) or not is_instance_valid(p):
			_stop(b)
		else:
			p.global_position = (b as Node3D).global_position


func _on_body_entered(b: Node3D) -> void:
	if _sound == null or Food.of(b) == null or _playing.has(b):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _sound
	spawn_in_world(p)
	p.global_position = b.global_position
	p.play()
	_playing[b] = p


func _on_body_exited(b: Node3D) -> void:
	_stop(b)


func _stop(b: Object) -> void:
	var p: AudioStreamPlayer3D = _playing.get(b)
	_playing.erase(b)
	if not is_instance_valid(p):
		return
	var tween := p.create_tween()
	tween.tween_property(p, "volume_db", -60.0, FADE_OUT)
	tween.tween_callback(p.queue_free)
