extends Node

## The story, as a spreadsheet. Autoloaded as `Scenario`.
##
## Ported from the jam prototype (tom/state-machine.gd). The CSV is read sideways:
## every COLUMN is a thread (one character / prop), every "step" ROW is one step
## of the story, shared by all threads.
##
##     id,     Vitrine,           marta,         quest
##     name,   Vitrine,           Marta,         Quête
##     step,   "Etrange...",      update,        "explorer le musée"
##     step,   update,            "Salut !",     "parler à Marta"
##     step,   invisible,         ,              "..."
##
## - The first row's key ("id") names the row holding each thread's id — the id is
##   what an interactable's `thread_name` must match.
## - Other rows with a key (name, desc, ...) are per-thread properties. "name" is
##   mandatory and must be filled for every thread: it is the speaker label.
## - Rows keyed "step" are the story steps, in order. A cell means, at that step:
##     ""          nothing new: the thread keeps saying what it said before
##     "invisible" the thread is hidden and cannot be interacted with
##     "update"    interacting with this thread advances the story by one step
##     anything    the line of dialogue the thread says
##
## There is a single global `state_index`; threads only differ in what they do
## at each step.
##
## The file and these invariants (non-empty row keys, unique and non-empty ids,
## non-empty names) are asserted on load.

const SCENARIO_PATH := "res://scenario/scenario.csv"

const KEY_NAME := "name"
const KEY_STEP := "step"
const KEY_STATES := "states"
const STATE_KEEP := ""
const STATE_INVISIBLE := "invisible"
const STATE_UPDATE := "update"

## Emitted after the story moved forward. Threads re-read their state from here.
signal state_updated(state_index: int)

## Chime played when the story moves on, pitched randomly so repeats stay alive.
const UPDATE_SOUND := preload("res://sound/up.wav")
const UPDATE_PITCH_JITTER := 0.5

var state_index := 0
## thread id -> { <row key>: value, ..., "states": PackedStringArray }
var scenario: Dictionary = {}

# Lives on the autoload: the story moving on is a global event, heard in any level.
var _update_player: AudioStreamPlayer

func _init() -> void:
	scenario = parse_scenario(SCENARIO_PATH)

func _ready() -> void:
	_update_player = AudioStreamPlayer.new()
	_update_player.stream = UPDATE_SOUND
	add_child(_update_player)

func parse_scenario(file_path: String) -> Dictionary:
	var file := FileAccess.open(file_path, FileAccess.READ)
	assert(file != null, "Scenario: unable to open %s (%s)" % [file_path, error_string(FileAccess.get_open_error())])

	var threads: Array[Dictionary] = []
	var id_key := ""
	while not file.eof_reached():
		var line := file.get_csv_line(",")
		var key := line[0].strip_edges()
		var values := line.slice(1)
		# Discard empty lines (a trailing newline yields a single empty field).
		if values.is_empty():
			continue
		assert(not key.is_empty(), "Scenario: a row has no key, story rows must be keyed '%s'." % KEY_STEP)

		# The first row declares the threads.
		if id_key.is_empty():
			id_key = key
			for value in values:
				threads.append({ key: value.strip_edges(), KEY_STATES: PackedStringArray() })
			continue

		for i in threads.size():
			# Spreadsheets drop trailing empty cells on some rows.
			var value: String = values[i] if i < values.size() else ""
			if key == KEY_STEP:
				threads[i][KEY_STATES].append(value)
			else:
				threads[i][key] = value
	file.close()

	var result := {}
	for thread in threads:
		var id: String = thread[id_key]
		assert(not id.is_empty(), "Scenario: a column has no thread id.")
		assert(not result.has(id), "Scenario: duplicate thread id '%s'." % id)
		var thread_label: String = thread.get(KEY_NAME, "")
		assert(not thread_label.strip_edges().is_empty(), "Scenario: thread '%s' has no name." % id)
		result[id] = thread
	return result

func get_thread(thread_name: String) -> Dictionary:
	assert(scenario.has(thread_name), "Scenario: no thread named '%s'." % thread_name)
	return scenario[thread_name]

func get_thread_label(thread_name: String) -> String:
	return get_thread(thread_name)[KEY_NAME]

## The thread's cell at the current step. Past the last row, threads are
## considered to have nothing new to say.
func get_state(thread_name: String) -> String:
	var states: PackedStringArray = get_thread(thread_name)[KEY_STATES]
	if state_index >= states.size():
		return STATE_KEEP
	return states[state_index].strip_edges()

## Call when the player interacts with a thread. Advances the story while the
## thread's current cell says "update" — chained updates skip several steps.
func update_state(thread_name: String) -> void:
	var advanced := false
	while get_state(thread_name) == STATE_UPDATE:
		state_index += 1
		advanced = true
		state_updated.emit(state_index)
	# Once per interaction, however many steps were chained.
	if advanced:
		_update_player.pitch_scale = 1.0 + randf_range(-UPDATE_PITCH_JITTER, UPDATE_PITCH_JITTER)
		_update_player.play()
