extends SceneTree

## UI smoke test + still capture harness for scenes/ui/ui_root.tscn.
##   Headless smoke:  godot_console --headless --path . --script res://scripts/ui/tools/ui_capture.gd
##   Stills (GPU):    godot_console --path . --resolution 1920x1080 --script res://scripts/ui/tools/ui_capture.gd -- --out=C:/abs/dir
## Prints UI_SMOKE_OK on success; exits non-zero if any state fails.
## Bootstrap only: the runner is loaded at runtime so autoload identifiers resolve.

const RUNNER_PATH: String = "res://scripts/ui/tools/ui_capture_runner.gd"


func _initialize() -> void:
	var runner_script: Script = load(RUNNER_PATH) as Script
	if runner_script == null:
		push_error("UI_SMOKE: cannot load runner")
		quit(1)
		return
	var runner: Node = Node.new()
	runner.name = "UiCaptureRunner"
	runner.set_script(runner_script)
	root.add_child.call_deferred(runner)
