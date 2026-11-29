@tool
class_name Wrap
extends Node3D

## A passage between levels: walking into its trigger sends the detective to the
## wrap named `target`, wherever it is, and she appears at that wrap's arrival
## point, facing into the room. Instance wrap.tscn in a level, place and turn it,
## name the node, set `target`.
##
## Wraps are identified by their node name, which must be unique across all the
## levels: the Game indexes them, so a target is just a name.
##
## The arrival point sits `arrival_distance` in front of the trigger (local +Z),
## so it is outside it by construction: arriving never sends her straight back.
## @tool only so the trigger and arrival point follow these settings in the editor.

const SCENE_PATH := "res://global/level/wrap.tscn"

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
		var game := get_tree().get_first_node_in_group(Game.GROUP) as Game
		assert(game != null, "%s: no Game to travel with; run the game scene." % get_path())
		game.travel(target)

func _update_layout() -> void:
	if not is_node_ready():
		return
	(_shape.shape as BoxShape3D).size = trigger_size
	(_trigger_debug.mesh as BoxMesh).size = trigger_size
	_shape.position = Vector3(0, trigger_size.y / 2.0, 0)
	_trigger_debug.position = _shape.position
	_arrival.position = Vector3(0, 0, trigger_size.z / 2.0 + arrival_distance)
