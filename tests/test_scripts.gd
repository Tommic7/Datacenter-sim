extends Test

func test_every_script_loads() -> void: _walk("res://")
func _walk(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir): if not d.begins_with(".") and d != "build": _walk(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			var s: GDScript = load(dir.path_join(f))
			ok(s and s.can_instantiate(), dir.path_join(f) + " loads")
