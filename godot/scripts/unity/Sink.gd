extends UnityComponent
## Port of Sink.cs: spawns soap bubbles on whatever enters the water and
## slowly washes dirty plates that stay in it.

const BUBBLES := "res://assets/Resources/prefabs/dishwashing/bubbles.tscn"
const WASH_SPEED := 0.1  ## dirt removed per second
const BUBBLE_LIFETIME := 3.0

var _area: Area3D
var _bubbles: PackedScene


func _ready() -> void:
	_area = trigger_area()
	if _area == null:
		set_physics_process(false)
		return
	if ResourceLoader.exists(BUBBLES):
		_bubbles = load(BUBBLES)
	_area.body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	for b in _area.get_overlapping_bodies():
		var plate := Plate.of(b)
		if plate and plate.get_dirt() > 0.0:
			plate.set_dirt(plate.get_dirt() - delta * WASH_SPEED)


func _on_body_entered(b: Node3D) -> void:
	if _bubbles:
		var fx: Node3D = _bubbles.instantiate()
		spawn_in_world(fx)
		fx.global_transform = b.global_transform
		get_tree().create_timer(BUBBLE_LIFETIME).timeout.connect(fx.queue_free)
	# A rat dropped in the water lets go of its loot and drowns (stops moving).
	var rat := Rat.of(b)
	if rat:
		rat.drown()
	# Burning objects are put out.
	var flamable := Flamable.of(b)
	if flamable and flamable.is_on_fire:
		flamable.fire_burn_out()
