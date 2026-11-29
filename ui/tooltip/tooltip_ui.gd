class_name TooltipUI
extends PanelContainer

## A small label with the name of the prop in reach (its "name" row in the
## scenario), floating on screen just above the prop. Follows the
## InteractionSensor's target: shows when a prop comes in reach, hides when the
## detective walks away.

## Gap between the top of the prop and the bottom of the tooltip, in pixels.
const GAP := 8.0
const POP_DURATION := 0.25
const POP_START_SCALE := Vector2(0.7, 0.7)

@onready var _label: Label = $Label

var _target: InteractableNode
var _tween: Tween

func _ready() -> void:
	visible = false
	# Found by group, like DialogueUI does: the sensor lives in the detective.
	var sensor: Node = get_tree().get_first_node_in_group(&"interaction_sensor")
	assert(sensor != null, "%s: no InteractionSensor in the 'interaction_sensor' group." % get_path())
	sensor.target_changed.connect(_on_target_changed)

func _on_target_changed(target: InteractableNode) -> void:
	_target = target
	if target == null:
		visible = false
		return
	_label.text = target.speaker()
	# Shrink back to the new name before measuring and placing it.
	size = Vector2.ZERO
	_follow()
	_pop()

func _process(_delta: float) -> void:
	if _target != null:
		_follow()

## Keeps the tooltip centred above the prop, on screen.
func _follow() -> void:
	if not is_instance_valid(_target):
		_target = null
		visible = false
		return
	var camera := get_viewport().get_camera_3d()
	var anchor := _target.tooltip_anchor()
	if camera == null or camera.is_position_behind(anchor):
		visible = false
		return
	visible = true
	var point := camera.unproject_position(anchor)
	position = point - Vector2(size.x / 2.0, size.y + GAP)

func _pop() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# Grow out of the point it hangs from.
	pivot_offset = Vector2(size.x / 2.0, size.y)
	scale = POP_START_SCALE
	_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, ^"scale", Vector2.ONE, POP_DURATION)
