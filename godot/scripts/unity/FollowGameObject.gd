extends UnityComponent
## Port of FollowGameObject.cs: keeps this object at `follow` + `distance`
## (a flame on the object that burns).

var follow: Node3D
var distance := Vector3.ZERO


func is_for_show() -> bool:
	return true


func _ready() -> void:
	var d: Variant = field("distance", Vector3.ZERO)
	distance = d if d is Vector3 else Vector3.ZERO
	process_priority = 100  # after the followed object moved this frame


func _process(_delta: float) -> void:
	if is_instance_valid(follow):
		game_object().global_position = follow.global_position + distance
