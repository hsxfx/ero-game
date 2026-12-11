extends SceneTree
## Headless test runner:
##   godot --headless --path runtime -s res://tests/run_tests.gd
## Runs every test_*() method in res://tests/test_*.gd. Exit code = number of failures.


func _init() -> void:
	var failures := 0
	var passed := 0
	var files: Array = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			failures += 1
			print("  FAIL %s: script failed to compile" % f)
			continue
		for m in script.get_script_method_list():
			var mname: String = m.name
			if not mname.begins_with("test_"):
				continue
			var inst = script.new()
			inst.set_meta("errors", [])
			inst.call(mname)
			var errs: Array = inst.get_meta("errors")
			if errs.is_empty():
				passed += 1
				print("  ok   %s::%s" % [f, mname])
			else:
				failures += 1
				print("  FAIL %s::%s" % [f, mname])
				for e in errs:
					print("         " + str(e))
	print("\n%d passed, %d failed" % [passed, failures])
	quit(failures)
