class_name GraphScript
extends UnityComponent
## Port of GraphScript.cs + NavigationScript.cs: a waypoint graph. Every child
## of the graph GameObject that has a NavigationScript is a node; two nodes are
## linked when they are less than 50 units apart and a 0.6-radius sphere can
## travel between them without hitting the static world. Paths use A*.

const MAX_EDGE_LENGTH := 50.0
const EDGE_CLEARANCE := 0.6
## NavigationScript.CalcEdges mask: not Player, InvisibleWall, NPC.
const EDGE_LAYERS_IGNORED: Array[int] = [8, 12, 13]
## NPC.layerMask (seat / visibility checks): also not Node.
const SIGHT_LAYERS_IGNORED: Array[int] = [8, 12, 13, 14, 16]
## How close to a seat an NPC body has to get (it sits down from there).
const SEAT_MARGIN := 2.5
## Height of an NPC body (capsule), centred on the body position.
const BODY_HEIGHT := 6.0

## Graphs by GameObject name ("!NavigationGraph", "!RatGraph").
static var _graphs := {}

var nodes: Array[Node3D] = []
var edges: Array[PackedInt32Array] = []
var entrance: Node3D  ## the "Enterance" node, where customers queue up

var _edges_ready := false


func _ready() -> void:
	var go := game_object()
	_graphs[String(go.name)] = self
	for c in go.get_children():
		if c is Node3D and c.has_node("NavigationScript"):
			nodes.append(c)
	entrance = go.get_node_or_null("Enterance") as Node3D


func _exit_tree() -> void:
	var key := String(game_object().name)
	if _graphs.get(key) == self:
		_graphs.erase(key)


static func named(graph_name: String) -> GraphScript:
	var g: GraphScript = _graphs.get(graph_name)
	return g if is_instance_valid(g) else null


func position_of(i: int) -> Vector3:
	return nodes[i].global_position


## Index of the node nearest to `p`, optionally skipping node `skip`.
func closest_node(p: Vector3, skip := -1) -> int:
	var best := -1
	var best_d := INF
	for i in nodes.size():
		var d := nodes[i].global_position.distance_to(p)
		if d < best_d and i != skip:
			best_d = d
			best = i
	return best


## Index of the nearest node that can be seen from `p` (no static world in
## between) and is not right on top of `self_pos`. With `clearance` > 0 the
## node must be reachable by a sphere that wide (an NPC body), not just
## visible along a thin ray.
func closest_visible_node(p: Vector3, self_pos: Vector3, clearance := 0.0) -> int:
	var world := game_object().get_world_3d()
	var mask := mask_without(SIGHT_LAYERS_IGNORED)
	var best := -1
	var best_d := INF
	for i in nodes.size():
		var n := nodes[i].global_position
		var d := n.distance_to(p)
		if d >= best_d or n.distance_to(self_pos) <= 0.5:
			continue
		# Cast from the node (open floor) towards p, at p's height (a body
		# centre): a seat is right next to its table, so the body only has to
		# get close to it.
		var clear := body_clear(world, Vector3(n.x, p.y, n.z), p, clearance, mask, SEAT_MARGIN) if clearance > 0.0 \
				else UnityComponent.linecast(world, p, n, mask).is_empty()
		if clear:
			best_d = d
			best = i
	return best


## A* from node `start` to node `goal`; empty when there is no route.
func find_path(start: int, goal: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if start < 0 or goal < 0 or start >= nodes.size() or goal >= nodes.size():
		return result
	_ensure_edges()
	var came_from := {}
	var g_score := {start: 0.0}
	var open := {start: _h(start, goal)}  # node -> f score
	var closed := {}
	while not open.is_empty():
		var current: int = -1
		var best_f := INF
		for n in open:
			if open[n] < best_f:
				best_f = open[n]
				current = n
		if current == goal:
			var i := goal
			while true:
				result.push_front(nodes[i])
				if not came_from.has(i):
					break
				i = came_from[i]
			return result
		open.erase(current)
		closed[current] = true
		for e in edges[current]:
			if closed.has(e):
				continue
			var g: float = g_score[current] + _h(current, e)
			if not g_score.has(e) or g < g_score[e]:
				came_from[e] = current
				g_score[e] = g
				open[e] = g + _h(e, goal)
	return result


func _h(a: int, b: int) -> float:
	return nodes[a].global_position.distance_to(nodes[b].global_position)


## NavigationScript.CalcEdges for every node. Done on first use, when the
## physics world is ready.
func _ensure_edges() -> void:
	if _edges_ready:
		return
	_edges_ready = true
	var go := game_object()
	var space := go.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = EDGE_CLEARANCE
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.exclude = _moving_bodies()
	q.collision_mask = mask_without(EDGE_LAYERS_IGNORED)
	edges.clear()
	for i in nodes.size():
		var list := PackedInt32Array()
		var a := nodes[i].global_position
		for j in nodes.size():
			if i == j:
				continue
			var b := nodes[j].global_position
			if a.distance_to(b) >= MAX_EDGE_LENGTH:
				continue
			q.transform = Transform3D(Basis(), a)
			q.motion = b - a
			if space.cast_motion(q)[0] >= 1.0:
				list.append(j)
		edges.append(list)
	# Unity's SphereCast ignores colliders it starts inside, Godot's cast does
	# not, so a link can fail one way only. Count it both ways.
	for i in nodes.size():
		for j in edges[i]:
			if not edges[j].has(i):
				edges[j].append(i)


## Every non-static body in the world: only static geometry blocks edges.
func _moving_bodies() -> Array[RID]:
	var rids: Array[RID] = []
	var tree := get_tree()
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	for b in root.find_children("*", "PhysicsBody3D", true, false):
		if not (b is StaticBody3D):
			rids.append((b as PhysicsBody3D).get_rid())
	return rids


## Whether an NPC body (a capsule `radius` wide, from just above its feet to
## its head; `a` and `b` are body centres) can travel from `a` to within
## `margin` of `b` without hitting anything on `mask`. Low furniture (stools)
## counts, unlike with a thin ray or a sphere at chest height.
static func body_clear(world: World3D, a: Vector3, b: Vector3, radius: float, mask: int, margin := 0.0) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = BODY_HEIGHT - 0.4
	a += Vector3.UP * 0.2
	b += Vector3.UP * 0.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = mask
	q.transform = Transform3D(Basis(), a)
	q.motion = b - a
	var travelled: float = world.direct_space_state.cast_motion(q)[0] * a.distance_to(b)
	return travelled >= a.distance_to(b) - margin - 0.001
