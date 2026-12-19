class_name TruckContents
extends UnityComponent
## Port of TruckContents.cs: remembers the "Physics" objects inside the truck
## bed, so boxes nobody took are removed when the truck drives off.

var _area: Area3D
var _inside: Array[Node3D] = []


func _ready() -> void:
	_area = trigger_area()
	if _area == null:
		return
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func _on_body_entered(b: Node3D) -> void:
	if b.is_in_group("Physics") and not _inside.has(b):
		_inside.append(b)


func _on_body_exited(b: Node3D) -> void:
	_inside.erase(b)


## TruckContents.DestroyBoxesInsideTruck: everything left in the bed that
## nobody is holding goes away with the truck.
func destroy_boxes_inside_truck() -> int:
	var removed := 0
	for b in _inside:
		if is_instance_valid(b) and b.is_in_group("Physics") and not b.has_meta("held_by"):
			b.queue_free()
			removed += 1
	_inside.clear()
	return removed
