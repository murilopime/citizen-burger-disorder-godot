class_name FireInputController
extends UnityComponent
## Port of FireInputController.cs: the fire extinguisher.
##
## Hold it in one hand and press the grab button of the other hand to spray
## (held in the left hand: right mouse; in the right hand: left mouse).
## Unity's water particles put out every flame they collided with; here a
## sphere is swept along the spray each physics frame and every flame it
## touches is put out.

const SPRAY_RANGE := 9.0
const SPRAY_RADIUS := 0.7
const FIRE_LAYER := 23

var water_on := false
var force_spray := false  ## tools: spray without a player holding it
var body: RigidBody3D
var _nozzle: Node3D
var _water: CPUParticles3D
var _foam: CPUParticles3D


func _ready() -> void:
	body = game_object() as RigidBody3D
	var scaled := body.get_node_or_null("_Scaled")
	_nozzle = (scaled.get_node_or_null("WaterEmitter") if scaled else null) as Node3D
	if _nozzle == null:
		_nozzle = body
	_water = _make_spray(Color(0.85, 0.92, 1.0, 0.7), 0.25, 14.0, 60)
	_foam = _make_spray(Color(1, 1, 1, 0.9), 0.4, 9.0, 30)
	body.add_child.call_deferred(_water)
	body.add_child.call_deferred(_foam)


func _physics_process(_delta: float) -> void:
	water_on = force_spray
	var arm: Object = body.get_meta("held_by") if body.has_meta("held_by") else null
	if arm is PlayerArm:
		var other_grab := &"grab_right" if arm.side < 0 else &"grab_left"
		water_on = Input.is_action_pressed(other_grab)
	if water_on:
		spray()
	_update_particles()


## The direction the water flies: where the holder looks, else the way the
## extinguisher points.
func spray_direction() -> Vector3:
	var arm: Object = body.get_meta("held_by") if body.has_meta("held_by") else null
	if arm is PlayerArm and arm.player:
		return arm.player.camera_forward()
	return -body.global_basis.z.normalized()


func spray_origin() -> Vector3:
	return _nozzle.global_position


## Puts out every flame in the spray (towards `dir`, by default where the
## holder looks). Returns how many.
func spray(dir := Vector3.ZERO) -> int:
	var from := spray_origin()
	if dir == Vector3.ZERO:
		dir = spray_direction()
	var shape := SphereShape3D.new()
	shape.radius = SPRAY_RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 1 << FIRE_LAYER
	var space := body.get_world_3d().direct_space_state
	var put_out := 0
	var steps := int(SPRAY_RANGE / SPRAY_RADIUS)
	for i in steps + 1:
		var p := from + dir * (SPRAY_RANGE * i / steps)
		# Water stops at walls and counters.
		if i > 0 and not linecast(body.get_world_3d(), from, p).is_empty():
			break
		q.transform = Transform3D(Basis(), p)
		for hit in space.intersect_shape(q, 16):
			var area := hit.collider as Node
			var anim := area.get_node_or_null("FireAnimate") as FireAnimate if area else null
			if anim:
				anim.hit_by_water()
				put_out += 1
	return put_out


func _update_particles() -> void:
	for p in [_water, _foam]:
		if p == null or not p.is_inside_tree():
			continue
		p.emitting = water_on
		if water_on:
			p.global_transform = Transform3D(Basis.looking_at(spray_direction(), Vector3.UP), spray_origin())


func _make_spray(color: Color, size: float, speed: float, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.top_level = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.6
	p.direction = Vector3(0, 0, -1)
	p.spread = 8.0
	p.initial_velocity_min = speed * 0.8
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var grad := Gradient.new()
	grad.set_color(0, color)
	grad.set_color(1, Color(color, 0.0))
	p.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	p.mesh = quad
	return p
