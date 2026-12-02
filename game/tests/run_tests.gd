extends SceneTree
## Test runner. GODOT --headless --path game -s res://tests/run_tests.gd [-- --only=name]

var passed := 0
var failed := 0
var current := ""
var _errors := ScriptErrorCounter.new()


## A script error inside a test silently ends that test early, so the checks
## after it never run. Counting them turns that into a failure.
class ScriptErrorCounter extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			count += 1


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL [%s] %s" % [current, msg])


func near(a: float, b: float, eps: float, msg: String) -> void:
	check(absf(a - b) <= eps, "%s (got %s, want %s)" % [msg, a, b])


func _initialize() -> void:
	load("res://combat/fighter.gd").glancing = false
	_run.call_deferred()


func _run() -> void:
	await process_frame
	OS.add_logger(_errors)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var files: Array = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.contains(only)):
			files.append(f)
	files.sort()
	for f in files:
		current = f
		var s = load("res://tests/" + f)
		if s == null or not s.can_instantiate():
			failed += 1
			print("  FAIL [%s] did not load" % f)
			continue
		var inst = s.new()
		var errors_before := _errors.count
		await inst.run(self)
		if _errors.count > errors_before:
			failed += 1
			print("  FAIL [%s] aborted by a script error; later checks did not run" % f)
	print("PASS %d / FAIL %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
