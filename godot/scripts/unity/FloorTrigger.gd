class_name FloorTrigger
extends UnityComponent
## Port of FloorTrigger.cs: the big trigger over the kitchen floor. Food that
## lands on the floor is marked (Food.food_been_on_floor); when some has been
## lying there for 30 s, up to three rats come out of the RATSPAWN, each sent
## to where a piece of food lies (at most 5 rats at a time).

const RAT_SCENE := "res://assets/Resources/prefabs/npc/rat.tscn"
const MAX_RATS := 5
const RATS_PER_WAVE := 3
const TIME_UNTIL_RATS := 30.0  ## food on the floor this long brings rats
const WAVE_COOLDOWN := 5.0

static var current_rats := 0
## FloorTrigger.foodDropPosition: food bodies lying on the floor right now.
static var food_on_floor: Array[Node3D] = []

var _area: Area3D
var _rat_spawn: Node3D
var _rat_scene: PackedScene
var _now := 0.0
var _floor_timer_start := 0.0
var _cooldown_start := -WAVE_COOLDOWN


static func reset() -> void:
	current_rats = 0
	food_on_floor.clear()


## The food left the floor some other way (a rat took it, it was freed).
static func forget_food(b: Node3D) -> void:
	food_on_floor.erase(b)


func _ready() -> void:
	Nav.map(Nav.Kind.RAT)  # made with the level, so it has synced by the first route
	_area = trigger_area()
	if _area == null:
		set_physics_process(false)
		return
	reset()
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	var graph := root.find_child("!RatGraph", true, false)
	if graph:
		_rat_spawn = graph.get_node_or_null("RATSPAWN") as Node3D
	_rat_scene = load(RAT_SCENE)
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func _on_body_entered(b: Node3D) -> void:
	var food := Food.of(b)
	if food and food.type != Food.Type.RAT and not food_on_floor.has(b):
		food.food_been_on_floor = true
		food_on_floor.append(b)
		_floor_timer_start = _now


func _on_body_exited(b: Node3D) -> void:
	food_on_floor.erase(b)


func _physics_process(delta: float) -> void:
	_now += delta
	food_on_floor = food_on_floor.filter(func(b): return is_instance_valid(b))
	if current_rats >= MAX_RATS or _now < _cooldown_start + WAVE_COOLDOWN:
		return
	if food_on_floor.is_empty():
		_floor_timer_start = _now
		return
	if _now < _floor_timer_start + TIME_UNTIL_RATS or _rat_spawn == null:
		return
	print("rats come for floor food: %s" % ", ".join(food_on_floor.map(
		func(b): return "%s at %s" % [b.name, b.global_position.snapped(Vector3.ONE * 0.1)])))
	for i in mini(food_on_floor.size(), RATS_PER_WAVE):
		if current_rats >= MAX_RATS:
			break
		var target: Vector3 = food_on_floor.pick_random().global_position
		spawn_rat(target)
	if randf() > 0.1:
		_cooldown_start = _now


func spawn_rat(target: Vector3) -> Rat:
	var rat_body := _rat_scene.instantiate() as Node3D
	rat_body.transform = Transform3D(Basis(), _rat_spawn.global_position)
	spawn_in_world(rat_body)
	current_rats += 1
	var rat := Rat.of(rat_body)
	if rat:
		rat.set_target_food(target)
	return rat
