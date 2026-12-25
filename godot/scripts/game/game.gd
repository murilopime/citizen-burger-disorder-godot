extends Node3D
## Single-player bootstrap: loads the level and spawns the local player at
## the level's "Spawn" marker (port of SpawnPlayer.Spawn for one player).

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

@onready var level: Node3D = $Level


func _ready() -> void:
	var level_camera := level.find_child("Main Camera", false, false) as Camera3D
	if level_camera:
		level_camera.current = false
	var spawn := level.find_child("Spawn", false, false) as Node3D
	var player := PLAYER_SCENE.instantiate() as Player
	GameSettings.ensure_loaded()
	player.skin = Player.random_skin(GameSettings.username)
	add_child(player)
	if spawn:
		player.global_position = spawn.global_position
		player.rotation.y = spawn.global_rotation.y
	else:
		push_warning("Level has no 'Spawn' node; spawning player at the origin")
	FireAnimate.warm_up(player.camera)
	start_npc_spawners(level)
	place_notepad(level)
	place_whiteboard(level)
	add_child(PauseMenu.new())


## The original had the notepad but never put it in the level: it lies on
## the long kitchen counter, page up, between the fire extinguishers and the
## plates.
const NOTEPAD_SCENE := "res://assets/Resources/prefabs/drawing/notepad.tscn"
const NOTEPAD_SPOT := Vector3(13.4, 3.5, 11.0)

static func place_notepad(world: Node) -> RigidBody3D:
	var pad := (load(NOTEPAD_SCENE) as PackedScene).instantiate() as RigidBody3D
	world.add_child(pad)
	# The page is the body's +Z face: it faces up, its top towards the wall, so
	# it reads the right way from the kitchen.
	pad.global_transform = Transform3D(Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP), NOTEPAD_SPOT)
	return pad


## On the empty stretch of wall over the long counter, across from the
## serving hatch, facing the kitchen.
const WHITEBOARD_SPOT := Vector3(2.0, 8.1, 13.6)

static func place_whiteboard(world: Node) -> Whiteboard:
	var board := Whiteboard.new()
	world.add_child(board)
	board.global_position = WHITEBOARD_SPOT
	return board


## SpawnPlayer enabled every "Spawner" on the server; this game is the server.
static func start_npc_spawners(world: Node) -> void:
	SpawnNPC.reset()
	for s in world.find_children("SpawnNPC", "Node", true, false):
		if s is SpawnNPC:
			s.process_mode = Node.PROCESS_MODE_INHERIT
