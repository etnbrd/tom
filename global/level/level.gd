class_name Level
extends Node3D

## Root of a playable scene (museum, boat, ...). Levels hold their environment,
## props, portals and spawn points only: the protagonist (detective, camera,
## dialogue UI, outline effect) lives in its own scene and is added here when the
## level loads, at the Marker3D it should appear at.
##
## Travel between levels goes through Level.travel(), usually from a Portal.

const PROTAGONIST_SCENE := preload("res://scenes/protagonist.tscn")

## Where the protagonist appears when this level is the one the game starts in
## (run directly, not reached through a portal).
@export var default_spawn: Marker3D

## Spawn point name the next level should use, set by travel(). Static so it
## survives the scene change, which frees every node of the current level.
static var _pending_spawn: StringName = &""
## Set while a scene change is queued, so a body overlapping several portals, or
## re-entering one before the change happens, does not queue a second one.
static var _travelling := false

## Leaves the current level for `scene_path`, appearing at the Marker3D named
## `spawn` there.
static func travel(tree: SceneTree, scene_path: String, spawn: StringName) -> void:
	if _travelling:
		return
	_travelling = true
	_pending_spawn = spawn
	# Deferred: travel is triggered from physics callbacks (body_entered), during
	# which the current scene cannot be freed.
	tree.change_scene_to_file.call_deferred(scene_path)

func _ready() -> void:
	var spawn := default_spawn
	if not _pending_spawn.is_empty():
		spawn = find_child(_pending_spawn) as Marker3D
		assert(spawn != null, "%s: no Marker3D named '%s' to spawn at." % [scene_file_path, _pending_spawn])
	assert(spawn != null, "%s: set default_spawn on the level root." % scene_file_path)
	_pending_spawn = &""
	_travelling = false

	var protagonist := PROTAGONIST_SCENE.instantiate() as Node3D
	# Position only: the whole rig moves, camera included, so the camera starts
	# framed on the detective. Turning the rig would turn the camera angle too.
	protagonist.position = to_local(spawn.global_position)
	add_child(protagonist)
