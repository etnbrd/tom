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

## Wrap name -> level scene path, built on first use.
static var _index: Dictionary = {}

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

## Where the detective appears when arriving through this wrap.
func arrival_position() -> Vector3:
	return _arrival.global_position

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

## Path of the level scene holding the wrap named `wrap_name`.
static func scene_of(wrap_name: StringName) -> String:
	if _index.is_empty():
		_build_index()
	assert(_index.has(wrap_name), "Wrap: no wrap named '%s' in the levels of %s." % [wrap_name, LEVELS_DIR])
	return _index[wrap_name]

## Reads every scene in LEVELS_DIR without instantiating it (SceneState), and
## records the wraps instanced directly in each.
static func _build_index() -> void:
	for file in ResourceLoader.list_directory(LEVELS_DIR):
		if file.get_extension() != "tscn":
			continue
		var path := LEVELS_DIR + file
		var state := (load(path) as PackedScene).get_state()
		for i in state.get_node_count():
			var instance := state.get_node_instance(i)
			if instance == null or instance.resource_path != SCENE_PATH:
				continue
			var wrap_name := state.get_node_name(i)
			assert(not _index.has(wrap_name), "Wrap: '%s' is used in both %s and %s; wrap names must be unique." % [wrap_name, _index.get(wrap_name), path])
			_index[wrap_name] = path
