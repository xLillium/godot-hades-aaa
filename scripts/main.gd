extends Node2D

## Main root controller (bootstrap — wired to Title, Hub, Chamber Director, HUD, and GPU Capture Harness).

func _ready() -> void:
	await AssetRegistry.prewarm_on_node(self)
	if DisplayServer.get_name() == "headless":
		print("STYXBORN_BOOT_OK")
