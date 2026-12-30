extends SceneTree
## Runs every test_* method in tests/test_*.gd, without a window:  tools/test.sh [part of a name]
## A test calls ok(condition, "what should be true") and same(got, wanted, "what").

func _initialize() -> void:
	var want := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	var count := 0
	var bad: Array[String] = []
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")): continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate(): bad.append("%s does not load" % file); continue
		for m in script.get_script_method_list():
			var id := "%s %s" % [file.get_basename(), m.name]
			if not m.name.begins_with("test_") or (want and not id.contains(want)): continue
			var t: Test = script.new()
			t.call(m.name)
			count += 1
			if t.checks == 0: t.wrong.append("made no checks, so it probably stopped halfway")
			for w in t.wrong: bad.append("%s: %s" % [id, w])
	for b in bad: print("  WRONG  ", b)
	print("%d tests, %d problems" % [count, bad.size()])
	quit(1 if bad or count == 0 else 0)
