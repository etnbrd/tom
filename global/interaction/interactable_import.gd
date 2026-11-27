@tool
extends EditorScenePostImport

## Import script for level .blend files (set as the "Import Script" in the
## .blend's import settings). Turns every Blender object carrying a `thread`
## custom property into an InteractableNode:
##
##     museum                      museum
##       Directeur  (thread=...)  ->  Directeur  (InteractableNode, thread_name=...)
##         StaticBody3D                Directeur  (the original mesh, untouched)
##                                       StaticBody3D
##
## The wrapper takes the object's name, place and transform; the object moves
## under it with an identity transform, so its mesh, children and collisions
## come along as they were.
##
## Blender custom properties reach Godot as glTF "extras", stored in the node's
## "extras" metadata (needs `blender/nodes/custom_properties`, on by default).
##
## Runs on every reimport, i.e. whenever the .blend is saved. Editing THIS script
## does not trigger one: reimport the .blend by hand from the Import dock.
## Whether the thread exists in the scenario is checked by InteractableNode at
## runtime, since the Scenario autoload does not run in the editor.

const EXTRAS_META := &"extras"
const THREAD_PROPERTY := "thread"

func _post_import(scene: Node) -> Object:
	# Collected first: wrapping reparents nodes, which must not happen while
	# walking the tree.
	var marked: Array[Node3D] = []
	for node in scene.find_children("*", "Node3D", true, false):
		var extras: Dictionary = node.get_meta(EXTRAS_META, {})
		if extras.has(THREAD_PROPERTY):
			marked.append(node)

	for node in marked:
		var thread: String = str(node.get_meta(EXTRAS_META)[THREAD_PROPERTY]).strip_edges()
		if thread.is_empty():
			# Returning null fails the whole import (the scene will not load), which
			# is much louder than an assert in an editor script.
			push_error("%s: object '%s' has an empty '%s' property." % [get_source_file(), node.name, THREAD_PROPERTY])
			return null
		_wrap(scene, node, thread)
	return scene

func _wrap(scene: Node, node: Node3D, thread: String) -> void:
	var parent := node.get_parent()
	var index := node.get_index()

	var wrapper := InteractableNode.new()
	wrapper.thread_name = thread
	wrapper.transform = node.transform

	# Detach first so the wrapper can take the object's name without a clash.
	# remove_child() keeps the owner, which Godot reports as inconsistent once the
	# node is re-added under a parent that is not yet owned: clear it meanwhile.
	parent.remove_child(node)
	node.owner = null
	wrapper.name = node.name
	parent.add_child(wrapper)
	parent.move_child(wrapper, index)
	wrapper.owner = scene
	wrapper.add_child(node)
	node.transform = Transform3D.IDENTITY

	# Only owned nodes are saved in the imported scene: re-own the moved subtree.
	node.owner = scene
	for child in node.find_children("*", "", true, false):
		child.owner = scene
