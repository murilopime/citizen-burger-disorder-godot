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
	add_child(player)
	if spawn:
		player.global_position = spawn.global_position
		player.rotation.y = spawn.global_rotation.y
	else:
		push_warning("Level has no 'Spawn' node; spawning player at the origin")
	start_npc_spawners(level)
	place_notepad(level)
	add_child(PauseMenu.new())


## The original had the notepad but never put it in the level: it lies on
## the long kitchen counter, page up, between the grill and the plates.
const NOTEPAD_SCENE := "res://assets/Resources/prefabs/drawing/notepad.tscn"
const NOTEPAD_SPOT := Vector3(-9.0, 3.5, 11.0)

static func place_notepad(world: Node) -> RigidBody3D:
	var pad := (load(NOTEPAD_SCENE) as PackedScene).instantiate() as RigidBody3D
	world.add_child(pad)
	# The page is the body's +Z face: turn it to face up.
	pad.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), NOTEPAD_SPOT)
	return pad


## SpawnPlayer enabled every "Spawner" on the server; this game is the server.
static func start_npc_spawners(world: Node) -> void:
	SpawnNPC.reset()
	for s in world.find_children("SpawnNPC", "Node", true, false):
		if s is SpawnNPC:
			s.process_mode = Node.PROCESS_MODE_INHERIT
