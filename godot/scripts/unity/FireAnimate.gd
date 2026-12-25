class_name FireAnimate
extends UnityComponent
## Port of FireAnimate.cs (+ the fire spawning of FireWatch.cs): one flame.
##
## A small flame follows the Flamable that is burning (FollowGameObject).
## A big fire stands on its own where many fires burn together; it gives
## thick smoke and stays until it is put out with water. (In the original only
## big fires smoked; here burning food gives a thin trail of smoke too.)
## The flame flips its picture every 0.1 to 0.3 s, flickers its light, and
## hurts any flamable that comes into it (4 burn health).

const BIG_FIRE_SCALE := Vector3(3.5, 2.5, 2.5)
const TOUCH_DAMAGE := 4.0
const LIGHT_COLOR := Color(1.0, 0.55, 0.2)
const SMOKE_RISE := Vector3(0, 0.4, 0)  ## smoke starts this far over the flame

## FireWatch.AllFireAnimates for the big fires (Flamable.CheckNearBigFire).
static var all_big_fires: Array[Node3D] = []

## The looks of the flame and the smoke, kept so their shaders stay ready.
static var _ready_looks: Array[Resource] = []

var fire_base: Flamable
var is_large_fire := false
var _go: Area3D
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _smoke: CPUParticles3D
var _swap_timer := 0.0
var _render_timer := 0.0
var _put_out := false


static func of(fire: Node) -> FireAnimate:
	return fire.get_node_or_null("FireAnimate") as FireAnimate if fire is Area3D else null


static func is_big_fire(node: Node) -> bool:
	var anim := of(node)
	return anim != null and anim.is_large_fire


## FireWatch.CreateBigFireAnimate.
static func create_big_fire(spawner: Node, at: Vector3) -> FireAnimate:
	var fire := make_big_fire()
	fire.position = at
	var tree := spawner.get_tree()
	(tree.current_scene if tree.current_scene else tree.root).add_child(fire, true)
	return of(fire)


static func make_big_fire() -> Node3D:
	var fire := (load(Flamable.FIRE_SCENE) as PackedScene).instantiate() as Node3D
	of(fire).is_large_fire = true
	fire.scale *= BIG_FIRE_SCALE
	fire.get_node("FollowGameObject").free()
	return fire


## Shows a fire too small to see for a moment, before the game starts, so the
## graphics card has it ready: the first one used to freeze the game (half a
## second on a PC that had never drawn one).
static func warm_up(camera: Camera3D) -> void:
	var fire: Area3D = (load(Flamable.FIRE_SCENE) as PackedScene).instantiate()
	fire.monitoring = false  # it burns nothing
	fire.monitorable = false
	fire.scale *= 0.001
	camera.add_child(fire)
	fire.position = Vector3(0, 0, -1)
	var anim := fire.get_node("FireAnimate") as FireAnimate
	anim._light.visible = false
	_ready_looks = [anim._mesh.get_surface_override_material(0), anim._smoke.mesh]
	for i in 10:
		await camera.get_tree().process_frame
		if not is_instance_valid(fire):
			return
	fire.queue_free()


func is_for_show() -> bool:
	return true


func _ready() -> void:
	is_large_fire = is_large_fire or bool(field("isLargeFire", 0))
	_go = game_object() as Area3D
	_mesh = _go.get_node_or_null("Mesh") as MeshInstance3D
	if _mesh:
		var mat := _mesh.get_surface_override_material(0)
		if mat is StandardMaterial3D:
			mat = mat.duplicate()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_mesh.set_surface_override_material(0, mat)
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# FireAnimate.Start flips the flame upside down; RotateToLookAtCamera
		# (XFlip 180) turns it back up.
		_mesh.scale.y = -_mesh.scale.y
	_light = OmniLight3D.new()
	_light.light_color = LIGHT_COLOR
	_light.omni_range = 8.0 if is_large_fire else 4.0
	_light.light_energy = 2.0
	_go.add_child.call_deferred(_light)
	if is_large_fire:
		all_big_fires.append(_go)
	_smoke = _make_smoke(is_large_fire)
	_go.add_child.call_deferred(_smoke)
	_go.body_entered.connect(_on_body_entered)
	_go.area_entered.connect(_on_area_entered)


func _exit_tree() -> void:
	all_big_fires.erase(_go)


func _process(delta: float) -> void:
	if _smoke and _smoke.is_inside_tree() and not _put_out:
		_smoke.global_transform = Transform3D(Basis(), _go.global_position + SMOKE_RISE * _go.scale.y)
	# Flip the picture now and then so the flame seems to move.
	_swap_timer -= delta
	if _swap_timer <= 0.0 and _mesh:
		_swap_timer = randf_range(0.1, 0.3)
		_mesh.scale.x = -_mesh.scale.x
	if _light:
		_light.light_energy = (3.0 if is_large_fire else 1.5) + randf_range(-0.4, 0.4)
	# FireAnimate.RenderFires: a small flame inside a big fire is hidden,
	# unless somebody is holding what burns.
	_render_timer -= delta
	if _render_timer <= 0.0 and _mesh and not is_large_fire:
		_render_timer = 0.5
		var hide := false
		if fire_base and is_instance_valid(fire_base.body) and not fire_base.body.has_meta("held_by"):
			for f in all_big_fires:
				if is_instance_valid(f) and f.global_position.distance_to(_go.global_position) <= 1.0 * f.scale.x:
					hide = true
					break
		_mesh.visible = not hide


func _on_body_entered(b: Node3D) -> void:
	var f := Flamable.of(b)
	if f and not f.is_on_fire:
		f.current_burn_health -= TOUCH_DAMAGE


## The player's arms have no physics body, only a "FireCatcher" area.
func _on_area_entered(a: Area3D) -> void:
	_on_body_entered(a.get_parent() as Node3D)


## Water hit the flame (FireAnimate.OnParticleCollision with WaterEmitter).
func hit_by_water() -> void:
	put_out()


func put_out(sent_from_flamable := false) -> void:
	if _put_out:
		return
	_put_out = true
	all_big_fires.erase(_go)
	if not is_large_fire and not sent_from_flamable and is_instance_valid(fire_base):
		fire_base.fire_burn_out()
	if _smoke:
		if _smoke.is_inside_tree() and _go.get_parent():
			# Let the smoke drift away instead of vanishing with the fire.
			_smoke.emitting = false
			_leave_smoke.call_deferred(_smoke, _go.get_parent())
		else:
			_smoke.queue_free()
	_go.queue_free()


static func _leave_smoke(smoke: Variant, world: Variant) -> void:  # (both may be gone by now)
	if not is_instance_valid(smoke) or not is_instance_valid(world) or not smoke.is_inside_tree():
		return
	smoke.reparent(world)
	smoke.get_tree().create_timer(smoke.lifetime + 0.5).timeout.connect(smoke.queue_free)


## The original "Smoke" emitter: dark see-through squares, each turned its
## own way, that rise, spin slowly, grow and drift apart.
func _make_smoke(large: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 30 if large else 16
	p.lifetime = 3.0 if large else 2.5
	# The flame node is turned (it faces the camera, upside down), so the
	# smoke does not take its parent's transform: _process keeps it above.
	p.top_level = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2 if large else 0.1
	p.direction = Vector3.UP
	p.spread = 30.0
	p.gravity = Vector3(0, 0.4, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.1
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.3))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.025, 0.02, 0.85))
	grad.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
	grad.add_point(0.75, Color(0.03, 0.025, 0.02, 0.75))
	p.color_ramp = grad
	var quad := QuadMesh.new()
	# top_level: the fire's own scale (1.3, or 3.5 times that for a big
	# fire) has to be put in by hand.
	var k := absf(_go.scale.y)
	quad.size = Vector2.ONE * (0.6 if large else 0.7) * k
	p.emission_sphere_radius *= k
	p.initial_velocity_min *= k
	p.initial_velocity_max *= k
	p.gravity *= k
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true  # otherwise the scale settings are lost
	quad.material = mat
	p.mesh = quad
	return p
