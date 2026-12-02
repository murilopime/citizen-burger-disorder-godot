class_name HeatSource
extends UnityComponent
## Shared logic of Grill.cs / Oven.cs: cooks every Food inside the parent
## trigger Area3D and plays a sound when food enters.

var speed_modifier := 1.0
var sound_field := ""
var _area: Area3D
var _sound: AudioStream


func _ready() -> void:
	_area = game_object() as Area3D
	if _area == null:
		push_warning("%s: parent is not an Area3D trigger" % name)
		set_physics_process(false)
		return
	var path := str(field(sound_field, ""))
	if path.begins_with("res://"):
		_sound = load(path)
	_area.body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	for b in _area.get_overlapping_bodies():
		var food := Food.of(b)
		if food:
			food.cook(delta, speed_modifier)


func _on_body_entered(b: Node3D) -> void:
	if _sound and Food.of(b):
		_play_at(b.global_position)


func _play_at(pos: Vector3) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _sound
	(get_tree().current_scene if get_tree().current_scene else get_tree().root).add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
