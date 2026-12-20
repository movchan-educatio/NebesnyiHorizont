class_name AsyncSceneLoader
extends Node

## Backwards-compatible facade over the persistent /root/SceneLoader autoload.
## All threaded manifest preloading, core scene pinning, and detached static
## coroutines have been removed to eliminate iOS Godot 4.7 deadlocks and RAM spikes.


static func _get_loader(tree: SceneTree = null) -> Node:
	var t := tree
	if t == null:
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			t = ml as SceneTree
	if t == null or t.root == null:
		return null
	return t.root.get_node_or_null("SceneLoader")


static func is_loading() -> bool:
	var loader := _get_loader()
	if loader != null and loader.has_method("is_loading"):
		return bool(loader.call("is_loading"))
	return false


static func get_last_load_metrics() -> Dictionary:
	var loader := _get_loader()
	if loader != null and loader.has_method("get_last_load_metrics"):
		return loader.call("get_last_load_metrics") as Dictionary
	return {}


static func load_level_async(tree: SceneTree, scene_path: String, map_id: String,
		mode: int, mission_id: int, difficulty: String = "",
		is_retry: bool = false) -> void:
	if tree == null or tree.root == null:
		return
	var loader := _get_loader(tree)
	if loader == null:
		push_error("[AsyncSceneLoader] SceneLoader autoload missing — falling back to direct scene change")
		tree.paused = false
		tree.change_scene_to_file(scene_path)
		return
	var started := bool(loader.call("start_level_load", scene_path, map_id, mode, mission_id, difficulty, is_retry))
	if started or bool(loader.call("is_loading")):
		await loader.load_finished


static func load_menu_async(tree: SceneTree, menu_scene_path: String) -> void:
	if tree == null or tree.root == null:
		return
	var loader := _get_loader(tree)
	if loader == null:
		push_error("[AsyncSceneLoader] SceneLoader autoload missing — falling back to direct menu change")
		tree.paused = false
		tree.change_scene_to_file(menu_scene_path)
		return
	var started := bool(loader.call("start_menu_load", menu_scene_path))
	if started or bool(loader.call("is_loading")):
		await loader.load_finished
