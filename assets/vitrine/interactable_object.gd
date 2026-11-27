extends Node3D
class_name interactable_object

## One examinable prop. Drop this on the prop's root and it registers itself —
## the player's InteractionSensor discovers it through the group, so there is no
## wiring to do in the scene and no per-prop Area3D to author.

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

## How close the detective has to be, in metres. Per-object on purpose: a vitrine
## reads from further away than a key dropped on the floor.
@export var interact_radius := 2.0
## Column (thread id) in the scenario CSV driving this prop — see
## global/scenario/scenario.gd. Mandatory: its cells drive the dialogue,
## visibility and story progression, and its "name" row the speaker.
@export var thread_name: String
@export var icon: CompressedTexture2D
@export_multiline var dialogue: String = "Etrange...\nCa a été brisé\npar l'interieur..."
## Uncheck to leave a prop in the scene but temporarily not examinable.
@export var enabled := true

## Fires after the prop has been examined — hang case/quest logic off this
## without the prop having to know anything about it.
signal interacted(obj: interactable_object)

var _meshes: Array[MeshInstance3D] = []
# Two independent reasons to be outlined. Colour and width are global and live
# on the InteractableOutline node, since one screen-space pass draws them all.
var _in_reach := false
var _revealed := false
var _outlined := false

func _ready() -> void:
	add_to_group(GROUP)
	# owned = false: the meshes come from the imported .blend instance, so they
	# are not owned by the scene this script sits in and the default filter
	# would return nothing.
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as MeshInstance3D)

	assert(not thread_name.is_empty(), "%s: interactable without a thread_name." % get_path())
	# get_thread() asserts the thread exists in the scenario.
	Scenario.get_thread(thread_name)
	Scenario.state_updated.connect(_on_scenario_updated)
	_on_scenario_updated(Scenario.state_index)

## Re-reads this prop's cell for the current story step.
func _on_scenario_updated(_state_index: int) -> void:
	var state := Scenario.get_state(thread_name)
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
