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
	add_child(PauseMenu.new())


## SpawnPlayer enabled every "Spawner" on the server; this game is the server.
static func start_npc_spawners(world: Node) -> void:
	SpawnNPC.reset()
	for s in world.find_children("SpawnNPC", "Node", true, false):
		if s is SpawnNPC:
			s.process_mode = Node.PROCESS_MODE_INHERIT
