class_name Game
extends Node3D

## The running game, and the main scene. The detective, her camera, the HUD and
## the music live here and persist; levels are swapped in and out of the Level
## node underneath.
##
## A level is a plain scene in LEVELS_DIR: its environment, props and wraps, no
## script. A level the game can start in has a Marker3D named "Start" (START),
## where the detective appears facing its +Z; the others are only reached
## through a wrap.
##
## Travel: walking into a Wrap calls travel() with the name of the wrap to arrive
## at. Every level in LEVELS_DIR is loaded in the background when the game
## starts, and its wraps indexed by name, so the target level is found from that
## name alone and is ready by the time she gets there (with Godot 4.4+, its
## shaders were also compiled during the load, instead of freezing the first
## frame drawn there).

## Wraps reach the game through this group.
const GROUP := &"game"
## Where the level scenes are, and only them.
const LEVELS_DIR := "res://scenes/levels/"
## Name of the Marker3D where the game starts, in start_level.
const START := ^"Start"

## The fade between levels (and at startup): out to black, then back in.
const FADE_DURATION := 0.3
## Frames drawn behind the black before fading in: a level's first frames are
## the likeliest to hitch.
const FADE_IN_DELAY_FRAMES := 3
## Music volume at full black.
const MUSIC_SILENT_DB := -60.0

## The level the game starts in: set it to the one to test. It needs a START
## marker.
@export var start_level: PackedScene

@onready var _level_slot: Node3D = $Level
@onready var _detective: CharacterBody3D = $CharacterBody3D
@onready var _camera_rig: Node3D = $cameraRig
@onready var _outline: InteractableOutline = $VFX/Outline
@onready var _dialogue: DialogueUI = $UI
@onready var _music: AudioStreamPlayer = $Music
@onready var _black: ColorRect = $Fade/Black

var _level: Node3D
## Level scene path -> PackedScene, once loaded. Held so levels stay loaded.
var _levels: Dictionary = {}
## Wrap name -> path of the level holding it.
var _index: Dictionary = {}
var _loading := false
## Set while travelling, so a second wrap during the fade is ignored.
var _travelling := false
## The music's volume as set in the scene, restored after each fade.
var _music_db: float

func _ready() -> void:
	add_to_group(GROUP)
	assert(start_level != null, "%s: set start_level." % get_path())
	_preload_levels()
	# Start on black and silent, then fade in once the first level is drawn.
	_music_db = _music.volume_db
	_black.color.a = 1.0
	_music.volume_db = MUSIC_SILENT_DB
	_music.play()
	var level := start_level.instantiate() as Node3D
	var start := level.get_node_or_null(START) as Marker3D
	assert(start != null, "%s: no Marker3D named '%s' to start the game at." % [start_level.resource_path, START])
	_enter(level, start)
	await _fade_in()

## Leaves the current level for the one holding the wrap named `wrap_name`, and
## appears at that wrap's arrival point.
func travel(wrap_name: StringName) -> void:
	if _travelling:
		return
	_travelling = true
	var scene := await _scene_of(wrap_name)
	_dialogue.hide_interaction()
	await _fade(1.0)
	var level := scene.instantiate() as Node3D
	var wrap := level.find_child(wrap_name) as Wrap
	assert(wrap != null, "%s: no wrap named '%s' to arrive at." % [scene.resource_path, wrap_name])
	_enter(level, wrap.arrival())
	# The new level's outlined props need their pipelines warmed up too.
	_outline.prewarm()
	await _fade_in()
	_travelling = false

## Swaps `level` in, and places the detective at `spawn`, facing its +Z.
func _enter(level: Node3D, spawn: Marker3D) -> void:
	if _level != null:
		_level_slot.remove_child(_level)
		_level.queue_free()
	_level = level
	_level_slot.add_child(level)
	_detective.velocity = Vector3.ZERO
	_detective.global_position = spawn.global_position
	# Heading only: a tilted or scaled marker must not tilt or scale her.
	_detective.global_rotation.y = spawn.global_rotation.y
	# Teleported: following her smoothly would sweep the camera across the level.
	_camera_rig.snap()

func _fade_in() -> void:
	for i in FADE_IN_DELAY_FRAMES:
		await get_tree().process_frame
	await _fade(0.0)

## Fades the screen to `black` (1 = black, 0 = clear), the music along with it.
func _fade(black: float) -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(_black, ^"color:a", black, FADE_DURATION)
	tween.tween_property(_music, ^"volume_db", lerpf(_music_db, MUSIC_SILENT_DB, black), FADE_DURATION)
	await tween.finished

## Loads every level in the background, indexing its wraps as it arrives.
func _preload_levels() -> void:
	_loading = true
	var paths := PackedStringArray()
	for file in ResourceLoader.list_directory(LEVELS_DIR):
		if file.get_extension() == "tscn":
			paths.append(LEVELS_DIR + file)
	for path in paths:
		var error := ResourceLoader.load_threaded_request(path)
		assert(error == OK, "Game: cannot load %s (%s)." % [path, error_string(error)])
	for path in paths:
		# One frame at a time, so the game keeps running while it loads.
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var scene: PackedScene = ResourceLoader.load_threaded_get(path)
		assert(scene != null, "Game: failed to load %s." % path)
		_levels[path] = scene
		_index_wraps(path, scene)
	_loading = false

## The level scene holding the wrap named `wrap_name`. Waits for the background
## loads if still running (only if she reaches a wrap that fast).
func _scene_of(wrap_name: StringName) -> PackedScene:
	while _loading:
		await get_tree().process_frame
	assert(_index.has(wrap_name), "Game: no wrap named '%s' in the levels of %s." % [wrap_name, LEVELS_DIR])
	return _levels[_index[wrap_name]]

## Records the wraps instanced directly in `scene`, read from its SceneState
## without instantiating it. Wrap names must be unique across all levels.
func _index_wraps(path: String, scene: PackedScene) -> void:
	var state := scene.get_state()
	for i in state.get_node_count():
		var instance := state.get_node_instance(i)
		if instance == null or instance.resource_path != Wrap.SCENE_PATH:
			continue
		var wrap_name := state.get_node_name(i)
		assert(not _index.has(wrap_name), "Game: '%s' is used in both %s and %s; wrap names must be unique." % [wrap_name, _index.get(wrap_name), path])
		_index[wrap_name] = path
