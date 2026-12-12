class_name TimeOfDay
extends UnityComponent
## Port of TimeOfDay.cs: the restaurant's day runs from 8:00 to 22:00, one
## game hour per minute, then starts over. The light fades out in the evening
## (16:00-19:00) and back in in the morning (8:00-10:00), and SpawnNPC sends
## more or fewer customers depending on the hour.
##
## The original only faded the ambient light; the Godot level is lit mostly
## by its directional lights, so those are dimmed along with it (never below
## NIGHT_LIGHT_FLOOR, so the kitchen stays playable), and so is the sky.

const START_HOUR := 8.0
const END_HOUR := 22.0
const SECONDS_PER_HOUR := 60.0
const NIGHT_AMBIENT := Color(0.05, 0.05, 0.05)
const NIGHT_LIGHT_FLOOR := 0.25
const NIGHT_SKY_FLOOR := 0.12
## SpawnNPC.timeOfDaySpawnMultipliers: customer rate over the day, from
## opening (first) to closing (last).
const SPAWN_MULTIPLIERS: Array[float] = [0.5, 1.0, 1.2, 0.5, 2.0, 0.9, 1.5, 1.0]

static var instance: TimeOfDay
## TimeOfDay.currentTimeOfDay: hours, e.g. 13.5 = 13:30.
static var current_time := START_HOUR

var _elapsed := 0.0
var _env: Environment
var _day_ambient := Color.WHITE
var _day_background := Color.WHITE
var _day_fog := Color.WHITE
var _lights: Array[DirectionalLight3D] = []
var _light_energy: Array[float] = []
var _clock: Label


func _ready() -> void:
	instance = self
	current_time = START_HOUR
	var root := _world_root()
	var we := root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		_env = we.environment.duplicate()  # do not edit the shared resource
		we.environment = _env
		_day_ambient = _env.ambient_light_color
		_day_background = _env.background_color
		_day_fog = _env.fog_light_color
	for l in root.find_children("*", "DirectionalLight3D", true, false):
		_lights.append(l)
		_light_energy.append((l as DirectionalLight3D).light_energy)
	_make_clock()
	_apply()


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _world_root() -> Node:
	var tree := get_tree()
	return tree.current_scene if tree.current_scene else tree.root


func _process(delta: float) -> void:
	_elapsed += delta
	current_time = START_HOUR + _elapsed / SECONDS_PER_HOUR
	if current_time >= END_HOUR:
		_elapsed = 0.0
		current_time = START_HOUR
	_apply()


## 1 = full daylight, 0 = night (TimeOfDay.Update's two lerps).
static func daylight(hours: float) -> float:
	if hours > 12.0:
		return 1.0 - clampf((hours - 16.0) / 3.0, 0.0, 1.0)
	return clampf((hours - 8.0) / 2.0, 0.0, 1.0)


## SpawnNPC: how busy the restaurant is at this hour.
static func spawn_multiplier(hours: float = current_time) -> float:
	var f := clampf((hours - START_HOUR) / (END_HOUR - START_HOUR), 0.0, 1.0)
	return SPAWN_MULTIPLIERS[roundi(f * (SPAWN_MULTIPLIERS.size() - 1))]


static func clock_text(hours: float) -> String:
	var h := int(hours)
	var m := int((hours - h) * 60.0)
	return "%02d:%02d" % [h, m]


func _apply() -> void:
	var d := daylight(current_time)
	if _env:
		_env.ambient_light_color = NIGHT_AMBIENT.lerp(_day_ambient, d)
		# The sky is the background colour seen through the fog: darken it too.
		var sky := lerpf(NIGHT_SKY_FLOOR, 1.0, d)
		_env.background_color = _day_background * Color(sky, sky, sky)
		_env.fog_light_color = _day_fog * Color(sky, sky, sky)
	for i in _lights.size():
		if is_instance_valid(_lights[i]):
			_lights[i].light_energy = _light_energy[i] * lerpf(NIGHT_LIGHT_FLOOR, 1.0, d)
	if _clock:
		_clock.text = clock_text(current_time)


## The original printed "Time of day: 12.3" with OnGUI; a small clock in the
## corner until the real UI is ported (phase 5).
func _make_clock() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TimeOfDayClock"
	add_child(layer)
	_clock = Label.new()
	_clock.position = Vector2(12, 8)
	_clock.add_theme_font_size_override("font_size", 22)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 6)
	layer.add_child(_clock)
