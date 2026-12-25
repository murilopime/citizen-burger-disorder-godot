class_name Flamable
extends UnityComponent
## Port of Flamable.cs: an object that can catch fire.
##
## Food catches fire when its temperature (Food.food_temp, raised by grills,
## ovens and by burning) passes tempUntilIgniteFire. Any flamable also catches
## fire when its burn health drops below 0: burning objects within 3 units
## take 1 point about every second, and a flame touching it takes 4.
## While burning, the health keeps dropping; at burnoutAtHealth the fire goes
## out on its own. Water from the fire extinguisher and the sink put it out.
## When more than three fires burn close together, a big fire starts on the
## surface below them (FireWatch.CreateBigFireAnimate).

const FIRE_SCENE := "res://assets/Resources/prefabs/fire/fire.tscn"
const FIRE_SPREAD_RADIUS := 3.0
const DETECT_EVERY := 0.4
const FIRE_LAYER := 23
const FOOD_LAYER := 20

## Flamable.AllFires: every flamable that is burning right now.
static var all_fires: Array[Flamable] = []
## Every flamable in play, used to find the ones near a fire.
static var all: Array[Flamable] = []

var is_on_fire := false
var was_on_fire := false
var is_flamable_again := true
var reflamable := false
var fire_offset := Vector3.ZERO  ## fireOffsetLocaiton
var burn_health := 20.0
var burnout_at_health := -300.0
var current_burn_health := 20.0
var temp_until_ignite := 100.0
var start_temp := 10.0
var current_temp := 10.0
var near_big_fire := false
var near_flamables: Array[Flamable] = []
var fire_animate: FireAnimate

var body: Node3D
var food: Food
var _fire_scene: PackedScene
var _detect_timer := 0.0
var _spread_timer := 0.0
var _big_fire_check_timer := 0.0


static func of(node: Node) -> Flamable:
	if node and node.has_meta("flamable"):
		return node.get_meta("flamable") as Flamable
	return null


static func reset() -> void:
	all_fires.clear()
	all.clear()
	FireAnimate.all_big_fires.clear()


func _ready() -> void:
	reflamable = bool(field("reflamable", 0))
	is_flamable_again = bool(field("isFlamableAgain", 1))
	var off: Variant = field("fireOffsetLocaiton", Vector3.ZERO)
	fire_offset = off if off is Vector3 else Vector3.ZERO
	burn_health = float(field("burnHealth", 20.0))
	burnout_at_health = float(field("burnoutAtHealth", -300.0))
	temp_until_ignite = float(field("tempUntilIgniteFire", 100.0))
	start_temp = float(field("startTemp", 10.0))
	body = game_object()
	body.set_meta("flamable", self)
	_fire_scene = load(FIRE_SCENE)
	all.append(self)
	# Food is a sibling component that may not be ready yet.
	_link_food.call_deferred()


func _link_food() -> void:
	food = Food.of(body)
	if food:
		start_temp = food.food_temp
	current_temp = start_temp
	current_burn_health = burn_health


func _exit_tree() -> void:
	# PickupObject.DestroyObject puts the fire out before the object goes.
	if is_on_fire:
		fire_burn_out()
	all.erase(self)


func _physics_process(delta: float) -> void:
	if food:
		current_temp = food.food_temp
	if not is_on_fire:
		if was_on_fire and reflamable and not is_flamable_again:
			# As in the original: the lerp stalls a hair short of burn_health,
			# so in practice a fire that was put out does not start again.
			current_burn_health = lerpf(current_burn_health, burn_health, delta * 0.5)
			if current_burn_health == burn_health:
				is_flamable_again = true
		if not was_on_fire or (reflamable and is_flamable_again):
			if current_temp > temp_until_ignite or current_burn_health < 0.0:
				fire_ignite()
	if (is_on_fire and current_burn_health <= burnout_at_health) or current_temp < start_temp:
		if is_on_fire:
			fire_burn_out()
	if is_on_fire:
		current_burn_health -= delta
		if food:
			food.cook(delta)
		_fire_detect(delta)
		_fire_spread(delta)
		_big_fire_check_timer -= delta
		if _big_fire_check_timer <= 0.0:
			_big_fire_check_timer = randf_range(3.0, 8.0)
			check_near_big_fire()


## Flamable.FireDetect: every 0.4 s, look again for flamables around.
## (The original meant to skip the search until the fire moved, but never
## stored where it last looked, so it always searched.)
func _fire_detect(delta: float) -> void:
	_detect_timer -= delta
	if _detect_timer > 0.0:
		return
	_detect_timer = DETECT_EVERY
	var pos := body.global_position
	near_flamables.clear()
	for f in all:
		if is_instance_valid(f) and f.body and f.body.global_position.distance_to(pos) <= FIRE_SPREAD_RADIUS:
			near_flamables.append(f)


## Flamable.FireSpread: about every second, hurt the flamables around that
## are not burning yet, and start a big fire when many burn together.
func _fire_spread(delta: float) -> void:
	_spread_timer -= delta
	if _spread_timer > 0.0:
		return
	_spread_timer = randf_range(0.8, 1.2)
	var avg := Vector3.ZERO
	var local_fire_count := 0
	var counted := 0
	for f in near_flamables:
		if not is_instance_valid(f) or f.body == null:
			continue
		if f != self:
			if f.is_on_fire:
				local_fire_count += 1
			else:
				f.current_burn_health -= 1.0
		avg += f.body.global_position
		counted += 1
	if counted == 0:
		return
	avg /= counted
	if near_big_fire or local_fire_count <= 3 or check_near_big_fire():
		return
	var mask := mask_without([FOOD_LAYER, FIRE_LAYER])
	var q := PhysicsRayQueryParameters3D.create(avg + Vector3.UP, avg + Vector3.DOWN, mask)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var at: Vector3 = hit.position + Vector3(0, randf_range(-0.5, 0.5) + 1.0, 0)
	FireAnimate.create_big_fire(self, at)
	near_big_fire = true


func look() -> Variant:
	return is_on_fire


func show_look(what: Variant) -> void:
	if what and not is_on_fire:
		fire_ignite()
	elif not what and is_on_fire:
		fire_burn_out()


## Flamable.CheckNearBigFire.
func check_near_big_fire() -> bool:
	var pos := body.global_position
	near_big_fire = false
	for f in FireAnimate.all_big_fires:
		if is_instance_valid(f) and f.global_position.distance_to(pos) <= FIRE_SPREAD_RADIUS:
			near_big_fire = true
			break
	return near_big_fire


func fire_ignite() -> void:
	if is_on_fire:
		return
	is_on_fire = true
	_detect_timer = 0.0
	_spread_timer = randf_range(0.8, 1.2)
	_big_fire_check_timer = 0.0
	var fire: Node3D = _fire_scene.instantiate()
	spawn_in_world(fire)
	fire.global_position = body.global_position + fire_offset
	fire_animate = fire.get_node("FireAnimate") as FireAnimate
	fire_animate.fire_base = self
	var follow := fire.get_node_or_null("FollowGameObject")
	if follow:
		follow.follow = body
		follow.distance = fire_offset
	all_fires.append(self)


func fire_burn_out(reset_burn_temp := false) -> void:
	var was_burning := is_on_fire
	is_on_fire = false
	if was_burning:
		was_on_fire = true
		is_flamable_again = false
	if is_instance_valid(fire_animate):
		fire_animate.put_out(true)
	fire_animate = null
	if reset_burn_temp:
		current_burn_health = burn_health
		current_temp = start_temp
		if food:
			food.food_temp = start_temp
	all_fires.erase(self)
