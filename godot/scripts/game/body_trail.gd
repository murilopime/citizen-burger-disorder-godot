class_name BodyTrail
extends RefCounted
## Where a loose thing was lately in the host's game, by the host's clock
## (see Net.shown_time). A thing that lies still is not told about.

const STILL := 120  ## ms without news: it lay still in between...
const SET_OFF := 30  ## ...until this long before the next

var at_rest := true  ## the last place is where it stays

var _times: Array[int] = []
var _places: Array[Transform3D] = []


## Forgets the way up to `time`: the thing is put down at `place` then.
func start(time: int, place: Transform3D) -> void:
	while not _times.is_empty() and _times[0] <= time:
		_times.pop_front()
		_places.pop_front()
	_times.push_front(time)
	_places.push_front(place)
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
		return
	_times.insert(i, time)
	_places.insert(i, place)


func is_empty() -> bool:
	return _times.is_empty()


## Whether there is nothing more to show after `time`.
func is_over(time: float) -> bool:
	return at_rest and (_times.is_empty() or time >= _times[-1])


func at(time: float) -> Transform3D:
	while _times.size() > 1 and _times[1] <= time:
		_times.pop_front()
		_places.pop_front()
	if _times.size() == 1 or time <= _times[0]:
		return _places[0]
	var from := _times[0] if _times[1] - _times[0] <= STILL else _times[1] - SET_OFF
	return _places[0].interpolate_with(_places[1], maxf(time - from, 0.0) / (_times[1] - from))
