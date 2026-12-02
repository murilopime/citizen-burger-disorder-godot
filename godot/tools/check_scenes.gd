extends SceneTree
# Loads every converted scene, instantiates it and prints a short summary.
func _init():
	var files := []
	_collect("res://assets", files)
	var bad := 0
	for f in files:
		var ps = load(f)
		if ps == null:
			print("FAIL load ", f); bad += 1; continue
		var inst = ps.instantiate()
		if inst == null:
			print("FAIL inst ", f); bad += 1; continue
		var counts := {}
		_count(inst, counts)
		if f.ends_with(".unity.tscn") or f.get_file() in ["testArea01.tscn", "MainMenu.tscn", "globalgamemanagers.tscn"]:
			print(f, " ", counts)
		inst.free()
	var m = load("res://assets/Mesh/Cube.obj")
	print("Cube.obj -> ", m, " surfaces=", m.get_surface_count() if m else -1)
	print("checked ", files.size(), " scenes, failures=", bad)
	quit()

func _collect(dir: String, out: Array):
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn"): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)

func _count(n: Node, c: Dictionary):
	c[n.get_class()] = c.get(n.get_class(), 0) + 1
	for k in n.get_children(): _count(k, c)
