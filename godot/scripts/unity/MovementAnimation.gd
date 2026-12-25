extends UnityComponent
## Port of MovementAnimation.cs: the main menu camera's fly-through.
##
## Four shots, each from a start to an end pose: down onto the counter, along
## the staff, past the burger, and a long last move that ends on the view the
## menu rests on (it never leaves the fourth shot). The fog thickens at each
## cut and clears as the shot goes on; "PlayerRender" hides for the last one.
## A "lerp" shot eases in exponentially, the others move at a steady speed.

var start_positions: Array[Vector3] = []
var start_rotations: Array[Quaternion] = []
var end_positions: Array[Vector3] = []
var end_rotations: Array[Quaternion] = []
var speed: Array[float] = []
var lerp_shot: Array[bool] = []
var current_index := 0

var _node: Node3D
var _env: Environment
var _player_render: Node3D
var _start_time := 0.0
var _dist := 1.0
var _now := 0.0


func is_for_show() -> bool:
	return true


func _ready() -> void:
	_node = game_object()
	# The fields are raw Unity values: mirror Z like the converter does.
	for v in field("startPositions", []):
		start_positions.append(_pos(v))
	for v in field("endPositions", []):
		end_positions.append(_pos(v))
	for q in field("startRotation", []):
		start_rotations.append(_rot(q))
	for q in field("endRotation", []):
		end_rotations.append(_rot(q))
	for s in field("speed", []):
		speed.append(float(s))
	lerp_shot = _bools(field("lerp", ""), speed.size())
	current_index = int(field("currentIndex", 0))
	if start_positions.is_empty():
		set_process(false)
		return
	_find_scene_bits.call_deferred()
	_set_fog(0.07)
	if current_index == 2:
		_set_fog(0.3)
	_node.global_position = start_positions[current_index]
	_node.quaternion = start_rotations[current_index]
	_dist = maxf(_node.global_position.distance_to(end_positions[current_index]), 0.001)


func _find_scene_bits() -> void:
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	var we := root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we:
		_env = we.environment
		_set_fog(0.07 if current_index != 2 else 0.3)
	_player_render = root.find_child("PlayerRender", true, false) as Node3D


func _process(delta: float) -> void:
	_now += delta
	var i := current_index
	var end := end_positions[i]
	var magnitude := _node.global_position.distance_to(end)
	var t := (_now - _start_time) * speed[i] / _dist
	if lerp_shot[i]:
		_node.global_position = _node.global_position.lerp(end, minf(speed[i] * delta, 1.0))
	else:
		_node.global_position = start_positions[i].lerp(end, clampf(t, 0.0, 1.0))
	_node.quaternion = start_rotations[i].slerp(end_rotations[i], clampf(t, 0.0, 1.0))
	var since := _now - _start_time
	if i == 1 and since > 6.0 or i == 2 and since > 4.0:
		_set_fog(lerpf(_fog(), 0.07, speed[i] * 4.6 * delta))
	if i == 3 and since > 20.0:
		_set_fog(lerpf(_fog(), 0.06, speed[i] * 4.6 * delta))
	if magnitude < 0.8 and i != 3:
		_next_shot()


func _next_shot() -> void:
	current_index = (current_index + 1) % start_positions.size()
	var i := current_index
	_start_time = _now
	_node.global_position = start_positions[i]
	_node.quaternion = start_rotations[i]
	_dist = maxf(start_positions[i].distance_to(end_positions[i]), 0.001)
	_set_fog([0.085, 0.2, 0.3, 0.13][i] if i < 4 else 0.07)
	if _player_render:
		_player_render.visible = i != 3


func _fog() -> float:
	return _env.fog_density if _env else 0.07


func _set_fog(d: float) -> void:
	if _env:
		_env.fog_density = d


static func _pos(v: Variant) -> Vector3:
	var p: Vector3 = v
	return Vector3(p.x, p.y, -p.z)


static func _rot(v: Variant) -> Quaternion:
	var q: Quaternion = v
	return Quaternion(-q.x, -q.y, q.z, q.w)


## Unity wrote the List<bool> as hex bytes ("0100010001" = 01 00 01 00 01).
static func _bools(v: Variant, count: int) -> Array[bool]:
	var out: Array[bool] = []
	if v is Array:
		for b in v:
			out.append(bool(b))
	else:
		var s := str(v)
		if v is int and s.length() % 2 == 1:
			s = "0" + s  # the scene file dropped the leading zero
		for k in range(0, s.length() - 1, 2):
			out.append(s.substr(k, 2) != "00")
	while out.size() < count:
		out.append(false)
	return out
