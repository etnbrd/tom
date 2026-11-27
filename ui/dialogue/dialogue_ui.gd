class_name DialogueUI
extends Control

## The examine panel. Props reach it through the "dialogue_ui" group rather than
## a NodePath, so nothing in the 3D scene depends on this tree's shape.

## Optional children — add them under MarginContainer when you want a speaker
## line or the prop's icon, and this picks them up with no code change.
const SPEAKER_PATH := ^"DialogueRect/MarginContainer/VBox/Speaker"
const ICON_PATH := ^"DialogueRect/MarginContainer/VBox/Icon"

## The pop. Short and slightly overshooting so the panel reads as snapping into
## place rather than drifting in; closing is faster still, to stay out of the way.
const OPEN_DURATION := 0.18
const OPEN_START_SCALE := Vector2(0.85, 0.85)
const CLOSE_DURATION := 0.1
const CLOSE_END_SCALE := Vector2(0.9, 0.9)

## Sizing. The panel grows to whatever the text needs, up to MAX_WIDTH — past
## that the label wraps instead, so one long line cannot span the screen.
const MAX_WIDTH := 360.0
const MIN_SIZE := Vector2(80.0, 48.0)

@onready var _panel: NinePatchRect = $DialogueRect
@onready var _content: MarginContainer = $DialogueRect/MarginContainer
@onready var _label: Label = $DialogueRect/MarginContainer/Label
@onready var _speaker: Label = get_node_or_null(SPEAKER_PATH)
@onready var _icon: TextureRect = get_node_or_null(ICON_PATH)

var _tween: Tween
var _closing: bool = false
## Where the panel sits, as the centre of the rect the scene authored, so it
## grows evenly in every direction instead of drifting off one edge. Held as an
## offset from the panel's anchor (all four sit at 0.5), which is readable before
## the first layout pass has given the tree its real sizes.
var _anchor_centre: Vector2

func _ready() -> void:
	add_to_group(interactable_object.UI_GROUP)
	_anchor_centre = Vector2(
		(_panel.offset_left + _panel.offset_right) * 0.5,
		(_panel.offset_top + _panel.offset_bottom) * 0.5,
	)
	_panel.visible = false
	# Close on walking away. Found by group and left untyped on purpose: typing
	# it as InteractionSensor would close a class-reference cycle
	# (DialogueUI -> InteractionSensor -> interactable_object -> DialogueUI).
	var sensor: Node = get_tree().get_first_node_in_group(&"interaction_sensor")
	if sensor != null and sensor.has_signal(&"target_changed"):
		sensor.target_changed.connect(_on_target_changed)

func display_interaction(speaker: String, text: String, icon: Texture2D = null) -> void:
	_label.text = text
	if _speaker != null:
		_speaker.text = speaker
	if _icon != null:
		_icon.texture = icon
		_icon.visible = icon != null
	_fit_to_content()
	_play_open()

func hide_interaction() -> void:
	if not _panel.visible or _closing:
		return
	_closing = true
	_kill_tween()
	# Scale around the middle so the panel collapses onto itself.
	_panel.pivot_offset = _panel.size * 0.5
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.set_parallel(true)
	_tween.tween_property(_panel, ^"scale", CLOSE_END_SCALE, CLOSE_DURATION)
	_tween.tween_property(_panel, ^"modulate:a", 0.0, CLOSE_DURATION)
	_tween.chain().tween_callback(_finish_close)

func is_open() -> bool:
	return _panel.visible and not _closing

func _fit_to_content() -> void:
	# Measure the text straight from the font: a Label only reports the height of
	# wrapped text once it has been laid out at its final width, which is a frame
	# too late for the pop to start at the right size.
	var font: Font = _label.get_theme_font(&"font")
	var font_size: int = _label.get_theme_font_size(&"font_size")
	var padding := Vector2(
		_content.get_theme_constant(&"margin_left") + _content.get_theme_constant(&"margin_right"),
		_content.get_theme_constant(&"margin_top") + _content.get_theme_constant(&"margin_bottom"),
	)
	var wrap_width := MAX_WIDTH - padding.x
	var breaks := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
	var text_size := font.get_multiline_string_size(
		_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, -1, breaks
	)
	if text_size.x > wrap_width:
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_size = font.get_multiline_string_size(
			_label.text, HORIZONTAL_ALIGNMENT_LEFT, wrap_width, font_size, -1, breaks
		)
	else:
		_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	# Pinning the measured size on the label lets MarginContainer do the rest of
	# the arithmetic, so an added speaker line or icon widens the panel for free.
	_label.custom_minimum_size = text_size.ceil()
	var target := _content.get_combined_minimum_size().max(MIN_SIZE)
	var half := target * 0.5
	_panel.offset_left = _anchor_centre.x - half.x
	_panel.offset_right = _anchor_centre.x + half.x
	_panel.offset_top = _anchor_centre.y - half.y
	_panel.offset_bottom = _anchor_centre.y + half.y

func _play_open() -> void:
	_closing = false
	_kill_tween()
	# Scale about the middle of whatever size the text just settled on.
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = OPEN_START_SCALE
	_panel.modulate.a = 0.0
	_panel.visible = true
	_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(true)
	_tween.tween_property(_panel, ^"scale", Vector2.ONE, OPEN_DURATION)
	_tween.tween_property(_panel, ^"modulate:a", 1.0, OPEN_DURATION * 0.7)

func _finish_close() -> void:
	_closing = false
	_panel.visible = false
	_panel.scale = Vector2.ONE
	_panel.modulate.a = 1.0

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

func _on_target_changed(target: interactable_object) -> void:
	# Stepping away from the prop dismisses what it had to say.
	if target == null:
		hide_interaction()
