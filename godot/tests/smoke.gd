extends SceneTree


func _initialize() -> void:
	var packed := load("res://godot/main.tscn") as PackedScene
	if packed == null:
		push_error("Main scene could not be loaded")
		quit(1)
		return
	var scene := packed.instantiate()
	if scene.get_script() == null:
		push_error("Main scene is missing its game script")
		scene.free()
		quit(1)
		return
	scene.free()
	print("Godot main scene smoke test passed")
	quit(0)
