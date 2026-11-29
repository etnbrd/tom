@tool
class_name Wrap
extends Node3D

## A passage between levels: walking into its trigger sends the detective to the
## wrap named `target`, wherever it is, and she appears at that wrap's arrival
## point. Instance wrap.tscn in a level, place and turn it, name the node, set
## `target`.
##
## Wraps are identified by their node name, which must be unique across all the
## levels in LEVELS_DIR: the scene holding a target is found by reading those
## levels (see scene_of()), so a target is just a name.
##
## The arrival point sits `arrival_distance` in front of the trigger (local +Z),
## so it is outside it by construction: arriving never sends her straight back.
## @tool only so the trigger and arrival point follow these settings in the editor.

const SCENE_PATH := "res://global/level/wrap.tscn"
## Where the level scenes are read from to find a wrap by name.
const LEVELS_DIR := "res://scenes/"

## Name of the wrap to arrive at, in any level.
@export var target: StringName
## Size of the trigger zone, in metres. Its base sits on this node's origin.
@export var trigger_size := Vector3(1.5, 2.0, 0.5):
	set(value):
		trigger_size = value
		_update_layout()
## Gap between the front of the trigger and the arrival point. Keep it above the
## detective's radius (0.5 m), or she would appear inside the trigger.
@export var arrival_distance := 1.0:
	set(value):
		arrival_distance = value
		_update_layout()
## The trigger box and arrival disc always show in the editor; tick this to see
## them in the game too, e.g. to check a passage.
@export var show_debug_in_game := false

## Every level scene in LEVELS_DIR, by path, once loaded. Held so levels stay
## loaded, which makes travelling instant (their shaders already compiled).
static var _levels: Dictionary = {}
## Wrap name -> path of the level holding it, built by preload_levels().
static var _index: Dictionary = {}
## True while preload_levels() is loading and indexing the levels.
static var _loading := false

@onready var _shape: CollisionShape3D = $Trigger/CollisionShape3D
@onready var _trigger_debug: MeshInstance3D = $Trigger/Debug
@onready var _arrival: Marker3D = $Arrival

func _ready() -> void:
	# Per instance: the shape and box come from wrap.tscn, where they would be
	# shared by every wrap, so resizing one would resize them all.
	_shape.shape = _shape.shape.duplicate()
	_trigger_debug.mesh = _trigger_debug.mesh.duplicate()
	_update_layout()
	if Engine.is_editor_hint():
		return
	assert(not target.is_empty(), "%s: wrap without a target." % get_path())
	assert(arrival_distance > 0.5, "%s: arrival_distance must exceed the detective's radius (0.5 m)." % get_path())
	# Only reached in the game: the editor returned above, so it keeps them.
	_trigger_debug.visible = show_debug_in_game
	$Arrival/Debug.visible = show_debug_in_game
	$Trigger.body_entered.connect(_on_body_entered)

## Where the detective appears when arriving through this wrap, facing its +Z:
## into the room, her back to the wrap.
func arrival() -> Marker3D:
	# Not _arrival: travel() asks before this wrap is ready (its level is not in
	# the tree yet), when @onready variables are still unset.
	return $Arrival

func _on_body_entered(body: Node3D) -> void:
	if body is Fighter:
		Level.travel(get_tree(), target)

func _update_layout() -> void:
	if not is_node_ready():
		return
	(_shape.shape as BoxShape3D).size = trigger_size
	(_trigger_debug.mesh as BoxMesh).size = trigger_size
	_shape.position = Vector3(0, trigger_size.y / 2.0, 0)
	_trigger_debug.position = _shape.position
	_arrival.position = Vector3(0, 0, trigger_size.z / 2.0 + arrival_distance)

## Loads every level in the background, then indexes their wraps, once. Called
## when a level starts, without waiting for it: by the time the detective reaches
## a wrap, its target is loaded and (Godot 4.4+) the shaders it needs were
## compiled during the load rather than on the first frame drawn there, which
## used to freeze for seconds.
static func preload_levels(tree: SceneTree) -> void:
	if _loading or not _levels.is_empty():
		return
	_loading = true
	var paths := PackedStringArray()
	for file in ResourceLoader.list_directory(LEVELS_DIR):
		if file.get_extension() == "tscn":
			paths.append(LEVELS_DIR + file)
	for path in paths:
		var error := ResourceLoader.load_threaded_request(path)
		assert(error == OK, "Wrap: cannot load %s (%s)." % [path, error_string(error)])
	for path in paths:
		# One frame at a time, so the game keeps running while it loads.
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var scene: PackedScene = ResourceLoader.load_threaded_get(path)
		assert(scene != null, "Wrap: failed to load %s." % path)
		_levels[path] = scene
		_index_wraps(path, scene)
	_loading = false

## The level scene holding the wrap named `wrap_name`. A coroutine: if the levels
## are still loading (only if she reaches a wrap that fast), waits for them.
static func scene_of(tree: SceneTree, wrap_name: StringName) -> PackedScene:
	while _loading:
		await tree.process_frame
	assert(_index.has(wrap_name), "Wrap: no wrap named '%s' in the levels of %s." % [wrap_name, LEVELS_DIR])
	return _levels[_index[wrap_name]]

## Records the wraps instanced directly in `scene`, read from its SceneState
## without instantiating it.
static func _index_wraps(path: String, scene: PackedScene) -> void:
	var state := scene.get_state()
	for i in state.get_node_count():
		var instance := state.get_node_instance(i)
		if instance == null or instance.resource_path != SCENE_PATH:
			continue
		var wrap_name := state.get_node_name(i)
		assert(not _index.has(wrap_name), "Wrap: '%s' is used in both %s and %s; wrap names must be unique." % [wrap_name, _index.get(wrap_name), path])
		_index[wrap_name] = path
