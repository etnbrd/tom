class_name DialogueUI
extends Control

## The examine panel. Props reach it through the "dialogue_ui" group rather than
## a NodePath, so nothing in the 3D scene depends on this tree's shape.

## Optional children — add them under MarginContainer when you want a speaker
## line or the prop's icon, and this fills them in. The panel is sized from the
## text alone (see _fit_to_content), so account for them there if you add them.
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

@export_group("Typing")
## Random delay before each next character, in seconds: one value is drawn
## uniformly between these for every keystroke.
@export var char_delay_min := 0.02
@export var char_delay_max := 0.07
## Extra pause after a comma-like character, as when a person breathes.
@export var pause_comma := 0.15
## Extra pause after the end of a sentence, and after a line break.
@export var pause_sentence := 0.35
## Chance, per character, of a short hesitation, and how long it lasts at most.
@export_range(0.0, 1.0) var hesitation_chance := 0.04
@export var hesitation_max := 0.25

@export_group("Sound")
## Murmur played while the text types. Started at a random point so two lines
## never sound the same, and stopped as soon as the typing ends.
@export var talking_sound: AudioStream = preload("res://sound/talking.wav")
@export var talking_volume_db := 0.0

const COMMA_CHARS := ",;:"
const SENTENCE_CHARS := ".!?…\n"

@onready var _panel: NinePatchRect = $DialogueRect
@onready var _content: MarginContainer = $DialogueRect/MarginContainer
@onready var _label: Label = $DialogueRect/MarginContainer/Label
@onready var _speaker: Label = get_node_or_null(SPEAKER_PATH)
@onready var _icon: TextureRect = get_node_or_null(ICON_PATH)

var _tween: Tween
var _closing: bool = false
## The typing animation in flight, if any. Killing it cancels the typing: a killed
## tween runs none of its remaining steps, nor its `finished`.
var _type_tween: Tween
var _talking: AudioStreamPlayer
## Where the panel sits, as the centre of the rect the scene authored, so it
## grows evenly in every direction instead of drifting off one edge. Held as an
## offset from the panel's anchor (all four sit at 0.5), which is readable before
## the first layout pass has given the tree its real sizes.
var _anchor_centre: Vector2

func _ready() -> void:
	add_to_group(InteractableNode.UI_GROUP)
	_anchor_centre = Vector2(
		(_panel.offset_left + _panel.offset_right) * 0.5,
		(_panel.offset_top + _panel.offset_bottom) * 0.5,
	)
	_panel.visible = false
	# Lay the WHOLE text out, then hide the characters not typed yet. The default
	# (before shaping) lays out the visible part only: lines appear one by one and
	# line breaks can move while typing.
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_talking = AudioStreamPlayer.new()
	_talking.stream = talking_sound
	_talking.volume_db = talking_volume_db
	_talking.finished.connect(_on_talking_finished)
	add_child(_talking)
	# Close on walking away. Found by group and left untyped on purpose: typing
	# it as InteractionSensor would close a class-reference cycle
	# (DialogueUI -> InteractionSensor -> InteractableNode -> DialogueUI).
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
	_type_text()

## Reveals the label one character at a time, at an irregular, human pace. The
## panel was already sized for the full text, and the label lays the full text
## out before hiding characters (VC_CHARS_AFTER_SHAPING), so nothing moves while
## typing.
func _type_text() -> void:
	_stop_typing()
	var text := _label.text
	# A tween with no steps is an error, and there is nothing to type anyway.
	if text.is_empty():
		_label.visible_characters = -1
		return
	_label.visible_characters = 0
	# The whole line is laid out upfront: one random pause, then one more
	# character, per keystroke.
	_type_tween = create_tween()
	for i in text.length():
		_type_tween.tween_interval(_keystroke_delay(text[i - 1] if i > 0 else ""))
		_type_tween.tween_callback(_label.set_visible_characters.bind(i + 1))
	_type_tween.finished.connect(_finish_typing)
	_play_talking()

## Cancels the typing in flight, leaving the text as far as it got.
func _stop_typing() -> void:
	if _type_tween != null:
		_type_tween.kill()
		_type_tween = null
	_talking.stop()

## The line is fully shown, whether typed to the end or skipped.
func _finish_typing() -> void:
	_type_tween = null
	_label.visible_characters = -1
	_talking.stop()

## Starts the murmur somewhere in its first part, so it has room to run.
func _play_talking() -> void:
	var length := talking_sound.get_length()
	_talking.play(randf_range(0.0, length * 0.5))

## A long line can outlast the clip: pick it up again elsewhere.
func _on_talking_finished() -> void:
	if is_typing():
		_play_talking()

## How long to wait before typing the next character, given the previous one.
func _keystroke_delay(previous: String) -> float:
	var delay := randf_range(char_delay_min, char_delay_max)
	if previous.is_empty():
		return delay
	if previous in SENTENCE_CHARS:
		delay += pause_sentence
	elif previous in COMMA_CHARS:
		delay += pause_comma
	if randf() < hesitation_chance:
		delay += randf_range(0.0, hesitation_max)
	return delay

func is_typing() -> bool:
	return _type_tween != null and _type_tween.is_running()

## Shows the whole line at once, cutting the typing animation short.
func skip_typing() -> void:
	if not is_typing():
		return
	_stop_typing()
	_finish_typing()

func hide_interaction() -> void:
	if not _panel.visible or _closing:
		return
	_closing = true
	_stop_typing()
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
	# Width from the font: a wrapping Label cannot tell how wide it would like to
	# be, only how tall it is at a given width.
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
	var width := ceilf(text_size.x)
	_label.size.x = width
	var label_size := Vector2(width, _label.get_minimum_size().y)
	# Pinned so the container lays the label out at the width it was measured at.
	_label.custom_minimum_size = label_size
	var target := (label_size + padding).max(MIN_SIZE)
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

func _on_target_changed(target: InteractableNode) -> void:
	# Stepping away from the prop dismisses what it had to say.
	if target == null:
		hide_interaction()
