class_name BodyTrail
extends RefCounted
## Where a loose thing was lately in the host's game, by the host's clock
## (see Net.shown_time). A thing that lies still is not told about.

const SET_OFF := 30  ## ms before the next news that a thing at rest began to move

var at_rest := true  ## the last place is where it stays

var _times: Array[int] = []
var _places: Array[Transform3D] = []
var _stays: Array[bool] = []  ## it came to rest there; if not, news in between got lost


## Forgets the way up to `time`: the thing is put down at `place` then.
func start(time: int, place: Transform3D) -> void:
	while not _times.is_empty() and _times[0] <= time:
		_forget_first()
	_times.push_front(time)
	_places.push_front(place)
	_stays.push_front(false)
	if _times.size() == 1:
		at_rest = false


func add(time: int, place: Transform3D, final := false) -> void:
	var i := _times.size()
	while i > 0 and _times[i - 1] > time:
		i -= 1
	if i == _times.size():
		at_rest = final
	if i > 0 and _times[i - 1] == time:
		_places[i - 1] = place
		_stays[i - 1] = final
		return
	_times.insert(i, time)
	_places.insert(i, place)
	_stays.insert(i, final)


func is_empty() -> bool:
	return _times.is_empty()


## Whether there is nothing more to show after `time`.
func is_over(time: float) -> bool:
	return at_rest and (_times.is_empty() or time >= _times[-1])


func at(time: float) -> Transform3D:
	while _times.size() > 1 and _times[1] <= time:
		_forget_first()
	if _times.size() == 1 or time <= _times[0]:
		return _places[0]
	var from := maxi(_times[0], _times[1] - SET_OFF) if _stays[0] else _times[0]
	return _places[0].interpolate_with(_places[1], maxf(time - from, 0.0) / (_times[1] - from))


func _forget_first() -> void:
	_times.pop_front()
	_places.pop_front()
	_stays.pop_front()
