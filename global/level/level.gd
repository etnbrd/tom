class_name Level
extends Node3D

## Root of a playable scene (museum, library, ...). Levels hold their
## environment, props and wraps only: the protagonist (detective, camera,
## dialogue UI, outline effect) lives in its own scene and is added here when the
## level loads, in front of the wrap she came through.
##
## Travel between levels goes through Level.travel(), usually from a Wrap.

const PROTAGONIST_SCENE := preload("res://scenes/protagonist.tscn")

## Where the protagonist appears when this level is the one the game starts in
## (run directly, not reached through a wrap).
@export var default_spawn: Marker3D

## Name of the wrap to arrive at in the next level, set by travel(). Static so
## it survives the scene change, which frees every node of the current level.
static var _pending_wrap: StringName = &""
## Set while a scene change is queued, so a body overlapping several wraps, or
## re-entering one before the change happens, does not queue a second one.
static var _travelling := false

## Leaves the current level for the one holding the wrap named `wrap_name`, and
## appears in front of it.
static func travel(tree: SceneTree, wrap_name: StringName) -> void:
	if _travelling:
		return
	_travelling = true
	_pending_wrap = wrap_name
	# Deferred: travel is triggered from physics callbacks (body_entered), during
	# which the current scene cannot be freed.
	tree.change_scene_to_file.call_deferred(Wrap.scene_of(wrap_name))

func _ready() -> void:
	var spawn_position: Vector3
	if _pending_wrap.is_empty():
		assert(default_spawn != null, "%s: set default_spawn on the level root." % scene_file_path)
		spawn_position = default_spawn.global_position
	else:
		var wrap := find_child(_pending_wrap) as Wrap
		assert(wrap != null, "%s: no wrap named '%s' to arrive at." % [scene_file_path, _pending_wrap])
		spawn_position = wrap.arrival_position()
	_pending_wrap = &""
	_travelling = false

	var protagonist := PROTAGONIST_SCENE.instantiate() as Node3D
	# Position only: the whole rig moves, camera included, so the camera starts
	# framed on the detective. Turning the rig would turn the camera angle too.
	protagonist.position = to_local(spawn_position)
	add_child(protagonist)
