class_name Lag
extends RefCounted
## How long ago another game is shown. What it tells comes in unevenly over
## the network, so it is shown a moment ago, in between things that did
## arrive: then everything moves evenly. On a bad connection that moment gets
## longer by itself.

const LEAST := 100.0  ## ms
const MOST := 400.0
const SPARE := 60.0  ## ms on top of how late things come: one of them may be lost
const CATCH_UP := 0.2  ## ms per message that the clock may move back
const CHANGE := 2.0  ## ms per message that `behind` may change: nobody sees that
const LEARN := 0.03  ## how much one message counts

var behind := LEAST

var _clock := INF  ## the least the other game's clock seemed to be behind this one
var _late := 0.0  ## how much later than the fastest messages they come, on average
var _uneven := 0.0  ## and how far from that they are


## A message came in at `now` that was sent at `time` by the other game's
## clock. (`is_steady`: one of those that come all the time and only once,
## not one that may have been sent again.)
func heard(time: float, now: float, is_steady := true) -> void:
	_clock = minf(_clock + CATCH_UP, now - time)
	if is_steady:
		var late := now - time - _clock
		_late = lerpf(_late, late, LEARN)
		_uneven = lerpf(_uneven, absf(late - _late), LEARN)
		behind = move_toward(behind, clampf(_late + 3.0 * _uneven + SPARE, LEAST, MOST), CHANGE)


## The time by the other game's clock that is shown at `now`.
func shown(now: float) -> float:
	return now - _clock - behind
