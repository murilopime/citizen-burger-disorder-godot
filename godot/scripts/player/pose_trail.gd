class_name PoseTrail
extends RefCounted
## Where a player in another game was lately, shown a moment ago (Lag). When
## the next pose is not there even then, they go on as they went.

const GUESS := 100.0  ## ms to go on without news
const KEEP := 1000.0  ## ms
const TELEPORT := 8.0  ## further than this between two poses is not walked

var lag := Lag.new()
var _poses: Array[Array] = []


func is_empty() -> bool:
	return _poses.is_empty()


## A pose (see Player.pose) that came in at `now` (ms).
func add(pose: Array, now: float) -> void:
	lag.heard(pose[0], now)
	if not _poses.is_empty() and pose[0] <= _poses[-1][0]:
		return
	_poses.append(pose)
	while _poses.size() > 2 and _poses[0][0] < pose[0] - KEEP:
		_poses.pop_front()


## The pose to show at `now` (ms).
func at(now: float) -> Array:
	var time := lag.shown(now)
	var next := 0
	while next < _poses.size() and _poses[next][0] <= time:
		next += 1
	if next == 0 or _poses.size() == 1:
		return _poses[0]
	if next == _poses.size():
		next -= 1
		time = minf(time, _poses[-1][0] + GUESS)
	var a: Array = _poses[next - 1]
	var b: Array = _poses[next]
	var t: float = (time - a[0]) / float(b[0] - a[0])
	if a[1].distance_to(b[1]) > TELEPORT:
		return a if t < 1.0 else b
	return [time, a[1].lerp(b[1], t), lerp_angle(a[2], b[2], t), lerpf(a[3], b[3], t), a[4] if t < 1.0 else b[4]]
