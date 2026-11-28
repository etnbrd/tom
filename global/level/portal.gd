class_name Portal
extends Area3D

## Sends the detective to another level when she walks in. Put the target
## level's spawn point OUTSIDE its own portals, or she would bounce straight back.

## Level scene to load.
@export_file("*.tscn") var target_scene: String
## Name of the Marker3D to appear at, in the target level.
@export var target_spawn: StringName

func _ready() -> void:
	assert(not target_scene.is_empty(), "%s: portal without a target_scene." % get_path())
	assert(not target_spawn.is_empty(), "%s: portal without a target_spawn." % get_path())
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body is Fighter:
		Level.travel(get_tree(), target_scene, target_spawn)
