class_name QuestUI
extends Control

## The current hint, from the scenario's "quest" column. Follows the same cell
## rules as every other thread: an empty cell keeps the previous hint,
## "invisible" hides the box. Nothing shows until the first hint.

const THREAD := "quest"

## The pop when the hint changes: scaled up from the box's corner, with a little
## overshoot so the change catches the eye.
const POP_DURATION := 0.6
const POP_START_SCALE := Vector2(0.6, 0.6)

@onready var _label: Label = $Panel/Label

var _tween: Tween

func _ready() -> void:
	# Asserts the column exists.
	Scenario.get_thread(THREAD)
	_label.text = ""
	Scenario.state_updated.connect(_on_state_updated)
	_apply(Scenario.get_state(THREAD), false)

func _on_state_updated(_state_index: int) -> void:
	_apply(Scenario.get_state(THREAD), true)

func _apply(state: String, animate: bool) -> void:
	match state:
		Scenario.STATE_INVISIBLE:
			visible = false
			return
		Scenario.STATE_KEEP, Scenario.STATE_UPDATE:
			# No new hint: keep showing the previous one, if there is one.
			visible = not _label.text.is_empty()
			return
	visible = true
	if state == _label.text:
		return
	_label.text = state
	if animate:
		_pop()

func _pop() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# Anchored bottom-left: grow out of that corner.
	pivot_offset = Vector2(0, size.y)
	scale = POP_START_SCALE
	_tween = create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, ^"scale", Vector2.ONE, POP_DURATION)
