class_name TableNodes
extends UnityComponent
## Port of TableNodes.cs: one seat. It belongs to the nearest table mat
## (a "Table"-tagged trigger) and is either free or occupied.

var occupied := false
var occupied_start_time := 0.0

var _table: Table


func _ready() -> void:
	occupied = bool(field("occupied", false))


## The seat's position in the world.
func seat_position() -> Vector3:
	return game_object().global_position


## The nearest table mat (TableNodes.Awake).
func get_table() -> Table:
	if _table == null:
		var best := INF
		for t in get_tree().get_nodes_in_group("Table"):
			var comp := (t as Node).get_node_or_null("Table") as Table
			if comp == null:
				continue
			var d := (t as Node3D).global_position.distance_to(seat_position())
			if d < best:
				best = d
				_table = comp
		if _table:
			_table.my_table_node = self
	return _table


func set_occupied(occ: bool) -> void:
	occupied = occ
	occupied_start_time = Time.get_ticks_msec() / 1000.0
