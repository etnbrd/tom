class_name Level
extends Node3D

## Root of a playable scene (museum, library, ...). Levels hold their
## environment, props and wraps only: the protagonist (detective, camera,
## dialogue UI, outline effect) lives in its own scene and is added here when the
## level loads, in front of the wrap she came through.
##
## Travel between levels goes through Level.travel(), usually from a Wrap.

const PROTAGONIST_SCENE := preload("res://scenes/protagonist.tscn")

## Where the protagonist appears, facing its +Z. Set it to the level's start
## point; travel() replaces it with the arrival point of the wrap she comes
## through, before the level enters the tree.
@export var spawn: Marker3D

## Set while a scene change is queued, so a body overlapping several wraps, or
## re-entering one before the change happens, does not queue a second one.
static var _travelling := false

## The fade between levels: out to black, then back in on the new level.
const FADE_DURATION := 0.3
## Frames drawn behind the black before fading in: a level's first frames are
## the likeliest to hitch.
const FADE_IN_DELAY_FRAMES := 3

## The black screen. On the tree's root, not on a level, so it survives the scene
## change; created on first use.
static var _fade_layer: CanvasLayer
static var _fade_rect: ColorRect

## Leaves the current level for the one holding the wrap named `wrap_name`, and
## appears in front of it.
static func travel(tree: SceneTree, wrap_name: StringName) -> void:
	if _travelling:
		return
	_travelling = true
	var scene: PackedScene = await Wrap.scene_of(tree, wrap_name)
	await _fade(tree, 1.0)
	# Built here rather than by change_scene_to_packed(), so it can be told where
	# she arrives before its _ready() runs: no state to pass across the change.
	var level := scene.instantiate() as Level
	assert(level != null, "%s: its root is not a Level." % scene.resource_path)
	var wrap := level.find_child(wrap_name) as Wrap
	assert(wrap != null, "%s: no wrap named '%s' to arrive at." % [scene.resource_path, wrap_name])
	level.spawn = wrap.arrival()
	# After the fade we are out of the physics callback (body_entered) that
	# triggered the travel, so the current scene can be freed right away.
	tree.change_scene_to_node(level)
	_travelling = false

## Fades the black screen to `alpha` (1 = black, 0 = clear).
static func _fade(tree: SceneTree, alpha: float) -> void:
	if not is_instance_valid(_fade_layer):
		_fade_layer = CanvasLayer.new()
		_fade_layer.layer = 100
		_fade_rect = ColorRect.new()
		_fade_rect.color = Color(0, 0, 0, 0)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_layer.add_child(_fade_rect)
		tree.root.add_child(_fade_layer)
	# Bound to the layer, which outlives the levels, so it runs across the change.
	var tween := _fade_layer.create_tween()
	tween.tween_property(_fade_rect, ^"color:a", alpha, FADE_DURATION)
	await tween.finished

func _ready() -> void:
	assert(spawn != null, "%s: set spawn on the level root." % scene_file_path)
	var protagonist := PROTAGONIST_SCENE.instantiate() as Node3D
	# Position only: the whole rig moves, camera included, so the camera starts
	# framed on the detective. Turning the rig would turn the camera angle too.
	protagonist.position = to_local(spawn.global_position)
	add_child(protagonist)
	# Turn the detective alone to the spawn point's heading, so she faces its +Z.
	# Heading only: a tilted or scaled marker must not tilt or scale her.
	var body := protagonist.get_node("CharacterBody3D") as Node3D
	body.global_rotation.y = spawn.global_rotation.y

	Wrap.preload_levels(get_tree())
	if is_instance_valid(_fade_rect) and _fade_rect.color.a > 0.0:
		for i in FADE_IN_DELAY_FRAMES:
			await get_tree().process_frame
		await _fade(get_tree(), 0.0)
