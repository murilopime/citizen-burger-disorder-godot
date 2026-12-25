class_name SpawnNPC
extends UnityComponent
## Port of SpawnNPC.cs: lives on each "NPC_Spawn" marker (disabled in the
## level; the game enables them, like SpawnPlayer did on the server).
## Every 20 s each spawner sends a passer-by across town; every ~35-75 s one
## spawner sends a group of 1-4 customers to the restaurant.

const NPC_SCENE := "res://assets/Resources/prefabs/npc/npc.tscn"
## Customers in or on their way to the restaurant at most. (The original
## counted everybody in town: passers-by took the customers' places.)
const MAX_CUSTOMERS := 20
const SPAWN_RADIUS := 6.0
const SPAWN_MIN_DELAY := 100.0
const SPAWN_MAX_RAND := 40.0
const CITIZEN_SPAWN_DELAY := 20.0
## More players, more customers: the delay is divided by how many play, but
## by at least 3.
const LEAST_PLAYERS := 3

## Shared by all spawners (static in Unity): when the next group is due.
static var _group_clock := 0.0
static var _next_group_at := 10.0
static var _group_spawner: SpawnNPC

var _scene: PackedScene
var _clock := 0.0
var _last_citizen_spawn := 0.0


static func reset() -> void:
	_group_clock = 0.0
	_next_group_at = 10.0
	_group_spawner = null
	NPC.npcs_waiting = 0


func _ready() -> void:
	_scene = load(NPC_SCENE)
	Nav.map(Nav.Kind.NPC)  # made with the level, so it has synced by the first route


func _physics_process(delta: float) -> void:
	_clock += delta
	if _clock > _last_citizen_spawn + CITIZEN_SPAWN_DELAY:
		_last_citizen_spawn = _clock
		if randf() > 0.999:
			spawn_npc(NPC.Wants.TO_EXIT_SCENE, 1, true)
		else:
			spawn_npc(NPC.Wants.TO_EXIT_SCENE, 1)

	# Restaurant customers: one spawner drives the shared timer.
	if _group_spawner == null or not is_instance_valid(_group_spawner):
		_group_spawner = self
	if _group_spawner != self:
		return
	_group_clock += delta
	if _group_clock < _next_group_at:
		return
	# Busier at some hours (TimeOfDay.SPAWN_MULTIPLIERS); 1 without a clock.
	var rate := TimeOfDay.spawn_multiplier() if TimeOfDay.instance else 1.0
	var players := maxi(Net.me.roster.size() if Net.hosting() else 1, LEAST_PLAYERS)
	var delay := SPAWN_MIN_DELAY * (1.0 / (rate + 0.001)) / players
	_next_group_at = _group_clock + delay + randf_range(0.0, SPAWN_MAX_RAND + 1.0)
	if customers() >= MAX_CUSTOMERS:
		return
	var size := 1
	var r := randf()
	if r > 0.9:
		size = 3
	elif r > 0.7:
		size = 4
	elif r > 0.2:
		size = 2
	var tg := TableGraph.instance
	var wants := NPC.Wants.TO_ENTER
	if tg == null or tg.find_unoccupied_table_for_group(size) == -1:
		wants = NPC.Wants.TO_EXIT_SCENE  # no room: they just walk past
	var from := _random_spawner()
	# A group walks together: everyone keeps the first one's pace, so they
	# reach the door at the same time instead of waiting for each other.
	var pace := 0.0
	for i in size:
		var npc := from.spawn_npc(wants, size)
		if npc == null:
			continue
		if pace == 0.0:
			pace = npc.walk_speed
		npc.walk_speed = pace


## Everyone who came to eat and is not on the way out yet.
static func customers() -> int:
	return NPC.all.filter(func(n: NPC): return n.currently_wants != NPC.Wants.TO_EXIT_SCENE).size()


func _random_spawner() -> SpawnNPC:
	var list: Array[SpawnNPC] = []
	for n in get_tree().get_nodes_in_group("Spawner"):
		var s := (n as Node).get_node_or_null("SpawnNPC") as SpawnNPC
		if s:
			list.append(s)
	return list.pick_random() if not list.is_empty() else self


func spawn_npc(wants: NPC.Wants, group_size := 1, easter_egg := false) -> NPC:
	var root := game_object()
	var offset := Vector2.from_angle(randf() * TAU) * SPAWN_RADIUS * sqrt(randf())
	var pos := root.global_position + Vector3(offset.x, 0.0, offset.y)
	var body := _scene.instantiate() as Node3D
	body.transform = Transform3D(Basis(Vector3.UP, root.global_rotation.y), pos)
	spawn_in_world(body)
	var npc := body.find_child("NPC", true, false) as NPC
	if npc == null:
		return null
	npc.set_skin(str(randi_range(1, 6)))
	if easter_egg:
		npc.set_skin(["jorji", "cookServe"].pick_random())
	npc.set_wants(wants)
	npc.desired_group_size = group_size
	return npc
