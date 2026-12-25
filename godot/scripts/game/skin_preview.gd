class_name SkinPreview
extends SubViewportContainer
## The body that players and customers share, wearing a picture as its skin, in
## the light of the restaurant at noon. Drag it with the mouse to turn it.

const PLAYER := "res://scenes/player/player.tscn"
const DISTANCE := 8.2
const TURN := 0.6  ## degrees per pixel
const MAX_TILT := 80.0  ## degrees

var body: MeshInstance3D
var badge: Node3D

var _turned: Node3D
var _tilted: Node3D
var _skin: StandardMaterial3D


func _ready() -> void:
	stretch = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.26, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.58, 0.57)  # (the level's)
	world.environment = env
	view.add_child(world)
	var light := DirectionalLight3D.new()
	light.light_color = Color(0.55, 0.63, 0.66)
	light.light_energy = 0.63
	light.rotation_degrees = Vector3(-35.0, 150.0, 0.0)
	view.add_child(light)
	var camera := Camera3D.new()
	camera.fov = 45.0
	camera.position = Vector3(0.0, 0.0, -DISTANCE)
	camera.rotation.y = PI  # (a body's front is -Z)
	view.add_child(camera)
	_tilted = Node3D.new()
	view.add_child(_tilted)
	_turned = Node3D.new()
	_tilted.add_child(_turned)
	# Only the looks of the player: a whole one would be a player in the game.
	var player := (load(PLAYER) as PackedScene).instantiate()
	body = player.get_node("Body") as MeshInstance3D
	player.remove_child(body)
	player.free()
	body.owner = null
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_turned.add_child(body)
	_skin = body.get_surface_override_material(0).duplicate()
	body.set_surface_override_material(0, _skin)
	var tag := (load(Player.NAME_TAG) as PackedScene).instantiate() as NameTag
	_turned.add_child(tag)
	tag.write(GameSettings.username if GameSettings.username != "" else "Cook")
	(tag.get_node("Overhead") as Node3D).visible = false
	badge = tag


func wear(image: Image) -> void:
	_skin.albedo_texture = ImageTexture.create_from_image(image)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turned.rotation.y += deg_to_rad(event.relative.x * TURN)
		_tilted.rotation.x = clampf(_tilted.rotation.x - deg_to_rad(event.relative.y * TURN), -deg_to_rad(MAX_TILT), deg_to_rad(MAX_TILT))
