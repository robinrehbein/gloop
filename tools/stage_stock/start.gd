extends SceneTree
## Builds one phase and lets it run for a moment, for collect.py, which reads along what gets loaded.


func _initialize() -> void:
	await process_frame
	print("@@BEGIN")
	var stage: Node = load(OS.get_cmdline_user_args()[0]).new()
	root.add_child(stage)
	for i: int in range(60):
		await process_frame
	quit()
