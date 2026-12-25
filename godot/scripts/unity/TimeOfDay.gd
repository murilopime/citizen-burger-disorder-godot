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
##
## It also puts up the sky: the "Skybox" of the original's Main Camera
## (Sunny2: blue with clouds), which the converter does not translate.

const START_HOUR := 8.0
const END_HOUR := 22.0
const SECONDS_PER_HOUR := 60.0
const TELL_EVERY := 2.0  ## seconds between telling the guests the time
const MAY_DIFFER := 0.5  ## seconds a guest's clock may be off
const NIGHT_AMBIENT := Color(0.05, 0.05, 0.05)
const NIGHT_LIGHT_FLOOR := 0.25
const NIGHT_SKY_FLOOR := 0.12
const SKY_SHADER := "res://scripts/game/cloudy_sky.gdshader"
const SKY_PICTURE := "res://assets/Texture2D/Sunny2_%s.png"
const SKY_SIDES: Array[String] = ["front", "back", "left", "right", "up", "down"]
## SpawnNPC.timeOfDaySpawnMultipliers: customer rate over the day, from
## opening (first) to closing (last).
const SPAWN_MULTIPLIERS: Array[float] = [0.5, 1.0, 1.2, 0.5, 2.0, 0.9, 1.5, 1.0]

static var instance: TimeOfDay
## TimeOfDay.currentTimeOfDay: hours, e.g. 13.5 = 13:30.
static var current_time := START_HOUR

var _elapsed := 0.0
var _env: Environment
var _day_ambient := Color.WHITE
var _lights: Array[DirectionalLight3D] = []
var _light_energy: Array[float] = []
var _clock: Label


func is_for_show() -> bool:
	return true


## (Told every now and then: the clocks of the guests run by themselves.)
func look() -> Variant:
	return floorf(_elapsed / TELL_EVERY) * TELL_EVERY


func show_look(what: Variant) -> void:
	if absf(_elapsed - what) > MAY_DIFFER:
		_elapsed = what


func _ready() -> void:
	instance = self
	current_time = START_HOUR
	var root := _world_root()
	var we := root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		_env = we.environment.duplicate()  # do not edit the shared resource
		we.environment = _env
		_day_ambient = _env.ambient_light_color
		_put_up_sky()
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


func _put_up_sky() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(SKY_SHADER)
	for side in SKY_SIDES:
		mat.set_shader_parameter(side, load(SKY_PICTURE % side))
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32  # only looked at, never reflected
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	# As in Unity, the sky neither lights the level nor is hidden by the fog
	# (so thin over the length of the level that it does not show).
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.fog_enabled = false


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
		_env.background_energy_multiplier = lerpf(NIGHT_SKY_FLOOR, 1.0, d)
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
