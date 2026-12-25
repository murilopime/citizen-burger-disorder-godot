class_name PoseTrail
extends RefCounted
## Where a player in another game was lately. Poses come in unevenly over
## the network, so the player is shown a moment ago, in between two poses
## that did arrive. When the next one is late too, they go on as they went.

const BEHIND := 100.0  ## ms
const GUESS := 100.0  ## ms to go on without news
const KEEP := 1000.0  ## ms
const TELEPORT := 8.0  ## further than this between two poses is not walked
const CATCH_UP := 0.2  ## ms per pose that the clock may move back

var _poses: Array[Array] = []
var _clock := INF  ## the least the other game's clock seemed to be behind this one


func is_empty() -> bool:
	return _poses.is_empty()


## A pose (see Player.pose) that came in at `now` (ms).
func add(pose: Array, now: float) -> void:
	_clock = minf(_clock + CATCH_UP, now - float(pose[0]))
	if not _poses.is_empty() and pose[0] <= _poses[-1][0]:
		return
	_poses.append(pose)
	while _poses.size() > 2 and _poses[0][0] < pose[0] - KEEP:
		_poses.pop_front()


## The pose to show at `now` (ms).
func at(now: float) -> Array:
	var time := now - _clock - BEHIND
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
