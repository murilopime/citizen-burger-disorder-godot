extends Node3D
## Loads the level and spawns the local player at the level's "Spawn" marker
## (port of SpawnPlayer.Spawn). Online, puts the other players in as well, and
## keeps them and the roster of Net the same.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const POSE_EVERY := 2  ## physics steps between telling the others where we are (30 a second)
## Players bump into each other, so everyone starts at a place of their own.
const SPOTS: Array[Vector3] = [Vector3.ZERO, Vector3(-2.5, 0, 0), Vector3(2.5, 0, 0), Vector3(0, 0, -2.5)]

@onready var level: Node3D = $Level

var players := {}  ## player id -> Player, this computer's own included
var notices: Notices
var _step := 0


func _ready() -> void:
	var level_camera := level.find_child("Main Camera", false, false) as Camera3D
	if level_camera:
		level_camera.current = false
	GameSettings.ensure_loaded()
	var player := _add_player(Net.my_id())
	FireAnimate.warm_up(player.camera)
	if not Net.is_guest():
		start_npc_spawners(level)
	place_notepad(level)
	place_whiteboard(level)
	add_child(PauseMenu.new())
	add_child(NavView.new())
	notices = Notices.new()
	add_child(notices)
	if Net.online():
		Net.me.roster_changed.connect(_on_roster_changed)
		Net.me.posed.connect(_on_posed)
		var world := SharedWorld.new()
		world.name = "World"  # (the same path in every game)
		add_child(world)
		world.begin(self, level)
		add_child(Chat.new())
		notices.say("Press Enter to talk to the others.")
		if Net.hosting():
			Net.me.open_door()
			notices.say("Press Esc to see the address your friends can join by.")


func _physics_process(_delta: float) -> void:
	_step += 1
	if Net.online() and _step % POSE_EVERY == 0:
		Net.me.tell_pose(players[Net.my_id()].pose())


## Another player comes in where their first `pose` says.
func _add_player(id: int, pose: Array = []) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	var who: Dictionary = Net.me.roster[id] if Net.online() else {}
	player.name = "Player%d" % id
	player.is_local = id == Net.my_id()
	player.username = who.get("name", GameSettings.username)
	player.skin = who.get("skin", Player.random_skin(GameSettings.username))
	players[id] = player
	# In its place before it is in the world: moved there afterwards, it would
	# sweep away what lies about on the way.
	var spawn := level.find_child("Spawn", false, false) as Node3D
	if not pose.is_empty():
		player.position = pose[1]
	elif spawn:
		player.position = spawn.to_global(SPOTS[who.get("spot", 0) % SPOTS.size()])
		player.rotation.y = spawn.global_rotation.y
	else:
		push_warning("Level has no 'Spawn' node; spawning player at the origin")
	add_child(player)
	return player


## Who is no longer in goes; who is new comes in with their first pose.
func _on_roster_changed() -> void:
	for id in players.keys():
		if not Net.me.roster.has(id) and id != Net.my_id():
			notices.say("%s left" % players[id].username)
			for arm: PlayerArm in [players[id].left_arm, players[id].right_arm]:
				if Net.hosting():
					arm.drop()
				else:
					arm.lose_hold()  # (the host tells where it falls)
			players[id].queue_free()
			players.erase(id)


func _on_posed(id: int, pose: Array) -> void:
	if not players.has(id):
		_add_player(id, pose)
		notices.say("%s is here" % players[id].username)
	players[id].trail.add(pose, Time.get_ticks_msec())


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
