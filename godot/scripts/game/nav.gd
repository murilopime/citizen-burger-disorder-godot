class_name Nav
## Navigation meshes for NPCs and rats, in place of the hand-placed waypoint
## graphs of the original ("!NavigationGraph", "!RatGraph": only the markers
## for the door, the ways out of town and the rats' hole are left). Each body size
## has its own mesh (baked with its radius) on its own navigation map, so a
## rat fits through gaps an NPC does not. The meshes are baked offline by
## tools/bake_navmesh.gd; the maps are made on first use.

enum Kind { NPC, RAT }

const LEVEL := "res://assets/testArea01.tscn"
const DIR := "res://assets/nav"
const CELL_SIZE := 0.25
const CELL_HEIGHT := 0.25
## Baked a little wider than the bodies (NPC capsule radius 1, rat sphere
## 0.5): routes hug walls at exactly this distance, and a body drifting off
## the line (pushed by others) should still clear them.
const RADIUS := {Kind.NPC: 1.25, Kind.RAT: 0.75}
const HEIGHT := {Kind.NPC: 6.0, Kind.RAT: 1.0}
const MAX_CLIMB := {Kind.NPC: 0.75, Kind.RAT: 0.5}
## Static bodies on these layers are left out of the meshes: Player (8),
## InvisibleWall (12, it only stops players) and NPC (13). Everything else
## blocks, as it blocked the links of the original waypoint graphs
## (NavigationScript.CalcEdges); among them the "!Blockers" (15) and the
## restaurant front walls and windows (17, 18), which NPC and rat bodies do
## not collide with in the original: only the waypoints kept them out.
const BLOCKING_MASK := 0xFFFFFFFF & ~((1 << 8) | (1 << 12) | (1 << 13))
## The part of the city NPCs and rats use (the waypoint graphs span about
## x -185..192, z -192..42); the rest of the scenery is left out of the bake.
const PLAY_AREA := AABB(Vector3(-200.0, -20.0, -205.0), Vector3(400.0, 60.0, 260.0))
## How far below the body centre its feet are.
const FEET := {Kind.NPC: 3.0, Kind.RAT: 0.5}

static var _maps := {}
static var _regions: Array[RID] = []
static var _probe_points := {}  ## a point of each mesh, to tell when it has synced
static var _ready := {}  ## kinds whose map has synced
static var _owner: Node


static func mesh_path(kind: Kind) -> String:
	return "%s/%s_navmesh.res" % [DIR, String(Kind.keys()[kind]).to_lower()]


## An empty navigation mesh with the bake settings for `kind`.
static func new_mesh(kind: Kind) -> NavigationMesh:
	var m := NavigationMesh.new()
	m.cell_size = CELL_SIZE
	m.cell_height = CELL_HEIGHT
	m.agent_radius = RADIUS[kind]
	m.agent_height = HEIGHT[kind]
	m.agent_max_climb = MAX_CLIMB[kind]
	m.agent_max_slope = 45.0
	m.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	m.geometry_collision_mask = BLOCKING_MASK
	m.region_min_size = 4.0  # drop little islands (table and counter tops)
	m.filter_baking_aabb = PLAY_AREA
	return m


## The navigation map of `kind`, or an invalid RID if its mesh was never baked.
static func map(kind: Kind) -> RID:
	if _maps.has(kind):
		return _maps[kind]
	var rid := RID()
	if not ResourceLoader.exists(mesh_path(kind)):
		push_error("%s is missing: run tools/bake_navmesh.gd" % mesh_path(kind))
	else:
		var mesh: NavigationMesh = load(mesh_path(kind))
		rid = NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(rid, CELL_SIZE)
		NavigationServer3D.map_set_cell_height(rid, CELL_HEIGHT)
		var region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_navigation_mesh(region, mesh)
		NavigationServer3D.region_set_map(region, rid)
		NavigationServer3D.map_set_active(rid, true)
		_regions.append(region)
		if not mesh.vertices.is_empty():
			_probe_points[kind] = mesh.vertices[0]
		if _owner == null and Engine.get_main_loop():
			# Frees the maps when the game closes.
			_owner = _Owner.new()
			(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_owner)
	_maps[kind] = rid
	return rid


## Whether routes for `kind` come from its navigation mesh. False until the
## map has synced (a frame or two after it is made).
static func available(kind: Kind) -> bool:
	if _ready.has(kind):
		return true
	var m := map(kind)
	if not m.is_valid():
		return false
	# The region joins the map a sync or two after the map itself: ready once
	# a point of the mesh is found on it.
	if not _probe_points.has(kind) \
			or not NavigationServer3D.map_get_closest_point_owner(m, _probe_points[kind]).is_valid():
		return false
	_ready[kind] = true
	return true


static func free_maps() -> void:
	for r in _regions:
		NavigationServer3D.free_rid(r)
	for m in _maps.values():
		if m.is_valid():
			NavigationServer3D.free_rid(m)
	_regions.clear()
	_probe_points.clear()
	_ready.clear()
	_maps.clear()
	_owner = null


class _Owner extends Node:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			Nav.free_maps()


## Route for a body of `kind` whose centre is at `from` to the point `to`
## (both body centres): the corners to walk through, at body-centre height,
## without the starting point. Empty when there is no mesh.
static func path(kind: Kind, from: Vector3, to: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var m := map(kind)
	if not m.is_valid():
		return result
	var lift: Vector3 = Vector3.UP * float(FEET[kind])
	var a := NavigationServer3D.map_get_closest_point(m, from - lift)
	var b := NavigationServer3D.map_get_closest_point(m, to - lift)
	var points := NavigationServer3D.map_get_path(m, a, b, true)
	for i in range(1, points.size()):
		result.append(points[i] + lift)
	return result


## The nearest walkable point (at body-centre height) to `p`.
static func closest_point(kind: Kind, p: Vector3) -> Vector3:
	var m := map(kind)
	if not m.is_valid():
		return p
	var lift: Vector3 = Vector3.UP * float(FEET[kind])
	return NavigationServer3D.map_get_closest_point(m, p - lift) + lift


## Length of the route path() would give from `from` to `to`.
static func path_length(kind: Kind, from: Vector3, to: Vector3) -> float:
	var length := 0.0
	var last := closest_point(kind, from)
	for p in path(kind, from, to):
		length += last.distance_to(p)
		last = p
	return length
