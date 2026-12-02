class_name TableGraph
extends UnityComponent
## Port of TableGraph.cs: groups the seats under "!TableNodes" by table
## number so customer groups can find a table with enough free seats.

static var instance: TableGraph

## tables[tableNumber - 1] = the seats of that table.
var tables: Array[Array] = []
var _built := false


func _ready() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _build() -> void:
	if _built:
		return
	_built = true
	var seats: Array[TableNodes] = []
	var count := 0
	for c in game_object().get_children():
		var seat := c.get_node_or_null("TableNodes") as TableNodes
		if seat and seat.get_table():
			seats.append(seat)
			count = maxi(count, seat.get_table().table_number)
	tables.clear()
	for i in count:
		tables.append([])
	for seat in seats:
		tables[seat.get_table().table_number - 1].append(seat)


## Seats of table `table_number` (1-based).
func seats_of(table_number: int) -> Array:
	_build()
	return tables[table_number - 1]


## First table (1-based number) with room for the whole group and nobody
## sitting at it, or -1.
func find_unoccupied_table_for_group(group_size: int) -> int:
	_build()
	for i in tables.size():
		var seats: Array = tables[i]
		if seats.size() < group_size:
			continue
		var taken := false
		for s in seats:
			if s.occupied:
				taken = true
				break
		if not taken:
			return i + 1
	return -1
