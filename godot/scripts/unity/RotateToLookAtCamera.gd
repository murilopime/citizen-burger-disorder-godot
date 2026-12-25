extends UnityComponent
## Port of RotateToLookAtCamera.cs: keeps a sign (the order speech bubble)
## turned towards the camera.

var _y_flip := -180.0
var _x_flip := 0.0


func is_for_show() -> bool:
	return true


func _ready() -> void:
	_y_flip = float(field("YFlip", -180.0))
	_x_flip = float(field("XFlip", 0.0))


func _process(_delta: float) -> void:
	var go := game_object()
	var cam := get_viewport().get_camera_3d()
	if cam == null or go == null or go.global_position.is_equal_approx(cam.global_position):
		return
	var scale := go.global_basis.get_scale()
	# Unity LookAt points +Z at the camera, then YFlip turns it around. Z is
	# mirrored in the port, so the same result is -Z towards the camera, turned.
	var b := Basis.looking_at(cam.global_position - go.global_position, Vector3.UP)
	b = b * Basis.from_euler(Vector3(deg_to_rad(-_x_flip), deg_to_rad(-_y_flip), 0.0))
	go.global_basis = b.scaled_local(scale)
