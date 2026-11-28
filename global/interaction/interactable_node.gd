class_name InteractableNode
extends Node3D

## One examinable prop, wrapping whatever is modelled under it. Placed in a level
## scene with its model as a child (e.g. an instance of the prop's .blend), with
## `thread_name` set; the node's origin is where the camera focuses. It
##   - follows the matching column of the scenario CSV (dialogue, visibility,
##     story progression, speaker name) — see global/scenario/scenario.gd
##   - registers itself for the player's InteractionSensor through a group, so
##     there is no wiring to do in the scene and no per-prop Area3D to author.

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

## Column (thread id) in the scenario CSV driving this prop. Mandatory.
@export var thread_name: String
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
	add_to_group(GROUP)
	# owned = false: the meshes belong to the imported scene, not to the scene
	# this node is instanced in, so the default filter would return nothing.
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as MeshInstance3D)

	# get_thread() asserts the thread exists in the scenario.
	Scenario.get_thread(thread_name)
	Scenario.state_updated.connect(_on_scenario_updated)
	_on_scenario_updated(Scenario.state_index)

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

## Where the sensor measures reach from and the camera focuses, in world space:
## the object's origin as set in Blender, which the import gives this node. Put
## the origin where the focus should be (Object > Set Origin in Blender).
func interaction_point() -> Vector3:
	return global_position

func speaker() -> String:
	return Scenario.get_thread_label(thread_name)

## One press of the action key on this prop. Successive presses:
##   1. talk: advance the story if due, and show this thread's line
##   2. while the line is still typing: reveal it in full
##   3. once it is fully shown: close it, back to not interacting
## Returns whether a line is still on screen after the press, so the caller can
## leave its interacting state when it is not.
func interact() -> bool:
	# Looked up lazily rather than @onready so a UI that appears after the props
	# (a scene transition, a deferred HUD) still resolves.
	var ui := get_tree().get_first_node_in_group(UI_GROUP)
	if ui != null:
		# Neither of these updates the story nor restarts the line.
		if ui.is_typing():
			ui.skip_typing()
			return true
		if ui.is_open():
			ui.hide_interaction()
			return false
	# Advance the story first: if this thread's cell says "update", every thread
	# re-reads its state, us included, so we say the line of the NEW step.
	Scenario.update_state(thread_name)
	if ui != null:
		ui.display_interaction(speaker(), dialogue, icon)
	interacted.emit(self)
	return ui != null
