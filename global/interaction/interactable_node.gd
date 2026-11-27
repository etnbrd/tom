@tool
class_name InteractableNode
extends Node3D

## One examinable prop, built from its thread name alone: drop an InteractableNode
## in a level, set `thread_name`, and it
##   - instantiates the matching Blender asset, res://assets/<thread>/<thread>.blend
##   - follows the matching column of the scenario CSV (dialogue, visibility,
##     story progression, speaker name) — see global/scenario/scenario.gd
##   - registers itself for the player's InteractionSensor through a group, so
##     there is no wiring to do in the scene and no per-prop Area3D to author.
##
## Asset-wide tweaks (materials, collisions, ...) belong in the .blend's import
## settings, so every instance gets them: the model is rebuilt at load and is
## never saved in the level, so per-instance overrides on it would be lost.
##
## @tool only so the model shows in the editor viewport; nothing else runs there.

## Where a thread's model lives, formatted with the thread name twice.
const ASSET_PATH := "res://assets/%s/%s.blend"
## Name of the instantiated model under this node.
const MODEL_NAME := &"Model"

## Every interactable puts itself here; InteractionSensor scans it each tick.
const GROUP := &"interactable"
## The dialogue panel is found through this, so props never hold a hard NodePath
## into the UI tree.
const UI_GROUP := &"dialogue_ui"
## Visual layer (bit 2) the outline mask camera culls to. A prop joins it while
## it should be outlined and leaves when it should not, so layer membership IS
## the on/off switch — there is no per-prop material to build or free. Always
## OR'd in, never assigned, so layer 1 survives and the prop keeps rendering
## normally in the main view.
const OUTLINE_LAYER := 1 << 1
## Visual layer for things that should HIDE the outline where they cover it —
## the detective herself. Rendered into a second mask the outline shader
## subtracts. Lives here rather than on InteractableOutline because that script
## already depends on this one, and the reverse would be a cyclic reference.
const OUTLINE_OCCLUDER_LAYER := 1 << 2

## How many props are on the outline layer right now. InteractableOutline reads
## this to decide whether the mask pass has to run at all, which keeps that
## check O(1) instead of a group scan every frame.
static var outlined_count := 0

## Column (thread id) in the scenario CSV driving this prop, and name of its
## asset folder and .blend. Mandatory.
@export var thread_name: String:
	set(value):
		thread_name = value
		if is_node_ready():
			_load_model()
## How close the protagonist has to be, in metres. Per-object on purpose: a vitrine
## reads from further away than a key dropped on the floor.
@export var interact_radius := 2.0
@export var icon: CompressedTexture2D

## Fires after the prop has been examined — hang case/quest logic off this
## without the prop having to know anything about it.
signal interacted(obj: InteractableNode)

## What the prop says when examined; driven by the scenario.
var dialogue := ""
## False while the scenario hides the prop; the sensor skips it.
var enabled := true

var _meshes: Array[MeshInstance3D] = []
# Two independent reasons to be outlined. Colour and width are global and live
# on the InteractableOutline node, since one screen-space pass draws them all.
var _in_reach := false
var _revealed := false
var _outlined := false

func _ready() -> void:
	assert(not thread_name.is_empty(), "%s: interactable without a thread_name." % get_path())
	_load_model()
	if Engine.is_editor_hint():
		return

	add_to_group(GROUP)
	# owned = false: the meshes belong to the instantiated model, not to the
	# scene this node sits in, so the default filter would return nothing.
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as MeshInstance3D)

	# get_thread() asserts the thread exists in the scenario.
	Scenario.get_thread(thread_name)
	Scenario.state_updated.connect(_on_scenario_updated)
	_on_scenario_updated(Scenario.state_index)

## (Re)builds the model child from the thread name.
func _load_model() -> void:
	var old := get_node_or_null(NodePath(MODEL_NAME))
	if old != null:
		remove_child(old)
		old.queue_free()

	var path := ASSET_PATH % [thread_name, thread_name]
	if Engine.is_editor_hint() and not ResourceLoader.exists(path):
		# Tolerated while typing the name in the inspector; asserted at runtime.
		push_warning("%s: no asset at %s" % [name, path])
		return
	assert(ResourceLoader.exists(path), "%s: no asset for thread '%s' at %s" % [get_path(), thread_name, path])

	var model := (load(path) as PackedScene).instantiate()
	model.name = MODEL_NAME
	# No owner on purpose: the model is rebuilt from the thread name on every
	# load, so it must not be saved into the level (nor listed in the scene dock).
	add_child(model)

## Re-reads this prop's cell for the current story step.
func _on_scenario_updated(_state_index: int) -> void:
	var state: String = Scenario.get_state(thread_name)
	match state:
		Scenario.STATE_KEEP, Scenario.STATE_UPDATE:
			# Keep the previous line. "update" is not a line either: it only means
			# talking to us now moves the story on (see interact()).
			_set_present(true)
		Scenario.STATE_INVISIBLE:
			_set_present(false)
		_:
			_set_present(true)
			dialogue = state

## Hides the prop and takes it out of the sensor's candidates, or brings it back.
## Disabling processing also pulls the model's collision bodies out of physics.
func _set_present(on: bool) -> void:
	visible = on
	enabled = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if not on:
		# Drop any outline now: the sensor only ever touches enabled props, so it
		# would never clear this one and outlined_count would stay above zero.
		set_highlighted(false)
		set_revealed(false)

## Called by InteractionSensor when this prop becomes (or stops being) the
## current target.
func set_highlighted(on: bool) -> void:
	if _in_reach == on:
		return
	_in_reach = on
	_refresh_outline()

## Called by InteractionSensor while detective vision is held.
func set_revealed(on: bool) -> void:
	if _revealed == on:
		return
	_revealed = on
	_refresh_outline()

func _refresh_outline() -> void:
	var on := _in_reach or _revealed
	if on == _outlined:
		return
	_outlined = on
	outlined_count += 1 if on else -1
	for mesh in _meshes:
		if on:
			mesh.layers |= OUTLINE_LAYER
		else:
			mesh.layers &= ~OUTLINE_LAYER

func _exit_tree() -> void:
	# A prop freed while outlined would otherwise leave the count above zero and
	# keep the mask pass rendering forever.
	if _outlined:
		_outlined = false
		outlined_count -= 1

## Where the sensor measures from. Override when the prop's origin sits far from
## where the detective should actually stand (a long table, a wall panel).
func interaction_point() -> Vector3:
	return global_position

func speaker() -> String:
	return Scenario.get_thread_label(thread_name)

func interact() -> void:
	# Advance the story first: if this thread's cell says "update", every thread
	# re-reads its state, us included, so we say the line of the NEW step.
	Scenario.update_state(thread_name)
	# Looked up lazily rather than @onready so a UI that appears after the props
	# (a scene transition, a deferred HUD) still resolves.
	var ui := get_tree().get_first_node_in_group(UI_GROUP)
	if ui != null and ui.has_method(&"display_interaction"):
		ui.display_interaction(speaker(), dialogue, icon)
	interacted.emit(self)
