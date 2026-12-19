class_name TruckDriving
extends UnityComponent
## Port of TruckDriving.cs: the delivery truck ordered on the kitchen monitor.
##
## It drives along the "TruckGoal" markers (sorted by distance from where it
## starts). The original took 1.75 s per leg and arrived in about 6 s; here
## the legs up to the stop are stretched so it arrives in ARRIVE_TIME.
## At "!TruckGoalSTOP" it bounces to a halt, drops 4-8 boxes of the ordered
## supplier into its bed and waits 30 s; then it clears the boxes nobody
## took and drives on, 4 s per leg, until "!TruckGoalEND", where it
## disappears.

const BOX := "res://assets/Resources/prefabs/misc/box.tscn"
const WAIT_TIME := 30.0
const ARRIVE_TIME := 10.0  ## seconds from the order to the stop

static var trucks: Array[TruckDriving] = []

var contents := 0  ## Box.Contents of the boxes it brings
var reached_stop := false
var truck_goals: Array[Node3D] = []
var travel_time_between_nodes := 1.75
var wait_time := WAIT_TIME
var root: Node3D
var _truck_contents: TruckContents
var _current_goal: Node3D
var _current_index := 0
var _goal_start_pos := Vector3.ZERO
var _goal_start_rot := Vector3.ZERO
var _elapsed_wait := 0.0
var _elapsed := 0.0
var _box_scene: PackedScene


func _ready() -> void:
	root = game_object()
	contents = int(field("contents", contents))
	_truck_contents = root.find_child("TruckContents", true, false) as TruckContents
	_box_scene = load(BOX)
	trucks.append(self)
	# The truck's bodies are moved by hand, like Unity's kinematic rigidbodies.
	for b in root.find_children("*", "RigidBody3D", true, false):
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
	_start.call_deferred()


func _exit_tree() -> void:
	trucks.erase(self)


func _start() -> void:
	_find_goals()
	_goal_start_pos = root.global_position
	_goal_start_rot = root.global_rotation
	if truck_goals.is_empty():
		push_warning("TruckDriving: no TruckGoal markers in the level")
		set_physics_process(false)
		return
	_current_goal = truck_goals[_current_index]
	var legs := 0
	for g in truck_goals:
		legs += 1
		if g.name.contains("STOP"):
			break
	travel_time_between_nodes = ARRIVE_TIME / maxi(legs, 1)


func _physics_process(delta: float) -> void:
	if _current_goal == null:
		return
	var at_stop := _current_goal.name.contains("STOP")
	if not reached_stop or _elapsed_wait >= wait_time:
		_travel_to_goal(3 if at_stop else 0)
	if _elapsed >= travel_time_between_nodes:
		if at_stop:
			if _elapsed_wait >= wait_time:
				if _truck_contents:
					_truck_contents.destroy_boxes_inside_truck()
				travel_time_between_nodes = 4.0
				_next_goal()
			if not reached_stop:
				reached_stop = true
				_spawn_boxes_inside_truck()
			_elapsed_wait += delta
		elif _current_goal.name.contains("END"):
			root.queue_free()
			set_physics_process(false)
			return
		else:
			_next_goal()
	_elapsed += delta


func _next_goal() -> void:
	_current_index = (_current_index + 1) % truck_goals.size()
	_current_goal = truck_goals[_current_index]
	_goal_start_pos = root.global_position
	_goal_start_rot = root.global_rotation
	_elapsed = 0.0


## TruckDriving.SpawnBoxesInsideTruck: 4-8 boxes in a 2 x 6 x 2 grid in the
## bed, each spot taken with a 60% chance (a miss ends that row).
func _spawn_boxes_inside_truck() -> int:
	var up := root.global_basis.y.normalized()
	var right := root.global_basis.x.normalized()
	var forward := -root.global_basis.z.normalized()  # Unity's transform.forward
	var origin := root.global_position + up * 7.5
	var wanted := randi_range(4, 8)
	var count := 0
	for i in 2:
		for j in 6:
			for k in 2:
				if count >= wanted or randf() > 0.6:
					break
				var pos := origin + right * 2.5 * j - forward * 2.5 + forward * 5.0 * i + up * 2.5 * k
				var box: RigidBody3D = _box_scene.instantiate()
				spawn_in_world(box)
				var yaw := deg_to_rad(randf_range(-20, 20))
				box.global_transform = Transform3D(root.global_basis.orthonormalized() * Basis(Vector3.UP, yaw), pos)
				var b := Box.of(box)
				if b:
					b.contents = contents as Box.Contents
				count += 1
	return count


## TruckDriving.FindGoals: every TruckGoal, nearest first.
func _find_goals() -> void:
	truck_goals.clear()
	for g in get_tree().get_nodes_in_group("TruckGoal"):
		if g is Node3D:
			truck_goals.append(g)
	var from := root.global_position
	truck_goals.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(from) < b.global_position.distance_to(from))


func _travel_to_goal(style: int) -> void:
	var t := _elapsed / travel_time_between_nodes
	var target_pos := _current_goal.global_position
	var target_rot := _current_goal.global_basis.orthonormalized().get_euler()
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	for a in 3:
		var w := berp(t) if style == 3 else clampf(t, 0.0, 1.0)
		pos[a] = lerpf(_goal_start_pos[a], target_pos[a], w)
		# Unity lerped Euler angles; turn the short way round.
		rot[a] = _goal_start_rot[a] + wrapf(target_rot[a] - _goal_start_rot[a], -PI, PI) * w
	root.global_position = pos
	root.global_rotation = rot


## TruckDriving.Berp: overshoots and settles, so the truck bounces to a stop.
static func berp(value: float) -> float:
	value = clampf(value, 0.0, 1.0)
	return (sin(value * PI * (0.2 + 2.5 * value * value * value)) * pow(1.0 - value, 2.2) + value) * (1.0 + 1.2 * (1.0 - value))
