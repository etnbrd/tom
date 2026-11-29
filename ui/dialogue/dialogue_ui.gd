class_name DialogueUI
extends Control

## The speech bubble. While a prop is in reach it hangs above it as a small
## tooltip with the prop's thumbnail (if any) and name. Talking to the prop turns
## that same bubble into the dialogue box: it slides to the middle of the screen,
## then the line types in under that header, the bubble growing one line at a
## time. Its final, full
## height is centred on screen: the top edge stays put while it grows.
## Closing the line sends the bubble back above the prop as a tooltip.
##
## Props reach it through the "dialogue_ui" group rather than a NodePath, so
## nothing in the 3D scene depends on this tree's shape.

enum State { HIDDEN, TOOLTIP, DIALOGUE }

## Gap between the top of the prop and the bottom of the tooltip, in pixels.
const TOOLTIP_GAP := 8.0
## Inner margins of the bubble, around the name and the text.
const MARGIN := Vector2(14, 10)
## Past this width (margins included), the text wraps.
const MAX_WIDTH := 380.0

## Sliding between the tooltip and the dialogue spot.
const MOVE_DURATION := 0.25
## The tooltip popping in, and the bubble fading out when nothing is in reach.
const POP_DURATION := 0.18
const POP_START_SCALE := Vector2(0.8, 0.8)
const FADE_DURATION := 0.12
## How fast the bubble's height catches up with the lines typed so far.
const GROW_SHARPNESS := 25.0

## Where the dialogue box is centred, relative to the centre of the screen.
@export var dialogue_offset := Vector2.ZERO

@export_group("Typing")
## Random delay before each next character, in seconds: one value is drawn
## uniformly between these for every keystroke.
@export var char_delay_min := 0.01
@export var char_delay_max := 0.03
## Extra pause after a comma-like character, as when a person breathes.
@export var pause_comma := 0.05
## Extra pause after the end of a sentence, and after a line break.
@export var pause_sentence := 0.07
## Chance, per character, of a short hesitation, and how long it lasts at most.
@export_range(0.0, 1.0) var hesitation_chance := 0.04
@export var hesitation_max := 0.07

@export_group("Sound")
## Murmur played while the text types. Started at a random point so two lines
## never sound the same, and stopped as soon as the typing ends.
@export var talking_sound: AudioStream = preload("res://sound/talking.wav")
@export var talking_volume_db := 0.0

const COMMA_CHARS := ",;:"
const SENTENCE_CHARS := ".!?…\n"
## Same breaks as the text Label's AUTOWRAP_WORD_SMART, to find its lines.
const WRAP_BREAKS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

@onready var _bubble: NinePatchRect = $Bubble
@onready var _content: VBoxContainer = $Bubble/Content
@onready var _header: HBoxContainer = $Bubble/Content/Header
@onready var _thumbnail: TextureRect = $Bubble/Content/Header/Thumbnail
@onready var _name: Label = $Bubble/Content/Header/Name
@onready var _text: Label = $Bubble/Content/Text

var _state := State.HIDDEN
## The prop in reach, from the InteractionSensor.
var _target: InteractableNode

## Sliding: the bubble goes from _move_from to its destination as _move_t goes
## 0 -> 1. The destination is recomputed every frame, so a tooltip it slides back
## to can move with the camera meanwhile.
var _move_from: Rect2
var _move_t := 1.0
var _move_tween: Tween
var _pop_tween: Tween

## Tooltip size: the header alone (thumbnail and name).
var _tooltip_size: Vector2
## Dialogue box: top-left corner (fixed) and width, and the heights it goes
## through: name only, then name + the lines typed so far.
var _dialogue_position: Vector2
var _dialogue_width: float
var _header_height: float
var _wanted_height: float
var _full_height: float
## For each text line: index just past its last character, and its bottom edge
## measured from the top of the text.
var _line_ends := PackedInt32Array()
var _line_bottoms := PackedFloat32Array()

## The typing animation in flight, if any. Killing it cancels the typing: a killed
## tween runs none of its remaining steps, nor its `finished`.
var _type_tween: Tween
var _talking: AudioStreamPlayer

func _ready() -> void:
	add_to_group(InteractableNode.UI_GROUP)
	_bubble.visible = false
	_content.position = MARGIN
	# Lay the WHOLE text out, then hide the characters not typed yet: lines never
	# move while typing, and the bubble (which clips) reveals them as it grows.
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talking = AudioStreamPlayer.new()
	_talking.stream = talking_sound
	_talking.volume_db = talking_volume_db
	_talking.finished.connect(_on_talking_finished)
	add_child(_talking)
	# Found by group and left untyped on purpose: typing it as InteractionSensor
	# would close a class-reference cycle
	# (DialogueUI -> InteractionSensor -> InteractableNode -> DialogueUI).
	var sensor: Node = get_tree().get_first_node_in_group(&"interaction_sensor")
	assert(sensor != null, "%s: no InteractionSensor in the 'interaction_sensor' group." % get_path())
	sensor.target_changed.connect(_on_target_changed)

func _process(delta: float) -> void:
	if _state == State.HIDDEN:
		return
	var dest: Rect2
	if _state == State.TOOLTIP:
		if not is_instance_valid(_target):
			_hide_now()
			return
		var camera := get_viewport().get_camera_3d()
		var anchor := _target.tooltip_anchor()
		if camera == null or camera.is_position_behind(anchor):
			_bubble.visible = false
			return
		var point := camera.unproject_position(anchor)
		dest = Rect2(point - Vector2(_tooltip_size.x / 2.0, _tooltip_size.y + TOOLTIP_GAP), _tooltip_size)
	else:
		dest = Rect2(_dialogue_position, Vector2(_dialogue_width, _wanted_height))
	_bubble.visible = true
	if _move_t < 1.0:
		_bubble.position = _move_from.position.lerp(dest.position, _move_t)
		_bubble.size = _move_from.size.lerp(dest.size, _move_t)
	elif _state == State.DIALOGUE:
		_bubble.position = dest.position
		_bubble.size = Vector2(dest.size.x, lerpf(_bubble.size.y, dest.size.y, 1.0 - exp(-GROW_SHARPNESS * delta)))
	else:
		_bubble.position = dest.position
		_bubble.size = dest.size

# --- API used by InteractableNode ---------------------------------------------

## Turns the bubble into the dialogue box for `text`, said by `speaker`.
func display_interaction(speaker: String, text: String, thumbnail: Texture2D = null) -> void:
	_stop_typing()
	var was_shown := _bubble.visible and _state != State.HIDDEN
	_state = State.DIALOGUE
	_set_header(speaker, thumbnail)
	_text.text = text
	_text.visible = true
	_text.visible_characters = 0
	_layout_dialogue()
	_wanted_height = _header_height
	if was_shown:
		_slide()
	else:
		# Nothing to slide from (the prop's tooltip was off screen): pop in place.
		_bubble.position = _dialogue_position
		_bubble.size = Vector2(_dialogue_width, _header_height)
		_move_t = 1.0
		_pop(Vector2(_dialogue_width / 2.0, 0.0))
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.finished.connect(_type_text, CONNECT_ONE_SHOT)
	else:
		_type_text()

func is_typing() -> bool:
	return _type_tween != null and _type_tween.is_running()

## Shows the whole line at once, cutting the typing animation short.
func skip_typing() -> void:
	if not is_typing():
		return
	_stop_typing()
	_finish_typing()

func is_open() -> bool:
	return _state == State.DIALOGUE

## Closes the dialogue: back to the prop's tooltip if it is still in reach.
func hide_interaction() -> void:
	if _state != State.DIALOGUE:
		return
	_stop_typing()
	if is_instance_valid(_target):
		_become_tooltip()
		_slide()
	else:
		_fade_out()

# --- Tooltip ------------------------------------------------------------------

func _on_target_changed(target: InteractableNode) -> void:
	_target = target
	if _state == State.DIALOGUE:
		# Walking away (or to another prop) ends the conversation.
		hide_interaction()
	elif target == null:
		_fade_out()
	else:
		_become_tooltip()
		_move_t = 1.0
		_bubble.visible = true
		_pop(Vector2(_tooltip_size.x / 2.0, _tooltip_size.y))

## Sets the bubble's content to the target's header alone.
func _become_tooltip() -> void:
	_state = State.TOOLTIP
	_set_header(_target.speaker(), _target.thumbnail())
	_text.visible = false
	var header_size := _header.get_combined_minimum_size()
	_tooltip_size = header_size + MARGIN * 2.0
	_content.size = header_size

## The header: thumbnail on the left (hidden without one), name on the right.
func _set_header(speaker: String, thumbnail: Texture2D) -> void:
	_name.text = speaker
	_thumbnail.texture = thumbnail
	_thumbnail.visible = thumbnail != null

# --- Dialogue layout ----------------------------------------------------------

## Sizes the dialogue box for its full text, centred on screen, and finds where
## each line of text ends, to grow the box line by line while typing.
func _layout_dialogue() -> void:
	var font: Font = _text.get_theme_font(&"font")
	var font_size: int = _text.get_theme_font_size(&"font_size")
	var header_size := _header.get_combined_minimum_size()
	var natural := font.get_multiline_string_size(_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var text_width := ceilf(minf(maxf(natural, header_size.x), MAX_WIDTH - MARGIN.x * 2.0))

	# The same lines as the Label: same font, width and break rules.
	var paragraph := TextParagraph.new()
	paragraph.break_flags = WRAP_BREAKS
	paragraph.add_string(_text.text, font, font_size)
	paragraph.width = text_width
	var spacing := _text.get_theme_constant(&"line_spacing")
	_line_ends.clear()
	_line_bottoms.clear()
	var bottom := 0.0
	for i in paragraph.get_line_count():
		bottom += paragraph.get_line_size(i).y + (spacing if i > 0 else 0)
		_line_ends.append(paragraph.get_line_range(i).y)
		_line_bottoms.append(bottom)

	var gap := float(_content.get_theme_constant(&"separation"))
	_header_height = header_size.y + MARGIN.y * 2.0
	_full_height = _header_height + (gap + bottom if not _line_ends.is_empty() else 0.0)
	_dialogue_width = text_width + MARGIN.x * 2.0
	_text.custom_minimum_size = Vector2(text_width, 0)
	# Laid out at full size from the start; the bubble clips what is not shown yet.
	_content.size = Vector2(text_width, _full_height - MARGIN.y * 2.0)
	var centre := get_viewport_rect().size / 2.0 + dialogue_offset
	_dialogue_position = centre - Vector2(_dialogue_width, _full_height) / 2.0

## Bubble height showing the first `count` characters of the text.
func _height_for(count: int) -> float:
	if count <= 0 or _line_ends.is_empty():
		return _header_height
	var gap := float(_content.get_theme_constant(&"separation"))
	for i in _line_ends.size():
		if count <= _line_ends[i]:
			return _header_height + gap + _line_bottoms[i]
	return _full_height

# --- Animations ---------------------------------------------------------------

## Slides from where the bubble is now to its current destination.
func _slide() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_from = Rect2(_bubble.position, _bubble.size)
	_move_t = 0.0
	_move_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, ^"_move_t", 1.0, MOVE_DURATION)

## Scales the bubble up from `pivot` (in the bubble's own coordinates).
func _pop(pivot: Vector2) -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_bubble.modulate.a = 1.0
	_bubble.pivot_offset = pivot
	_bubble.scale = POP_START_SCALE
	_pop_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_bubble, ^"scale", Vector2.ONE, POP_DURATION)

func _fade_out() -> void:
	_stop_typing()
	if _state == State.HIDDEN:
		return
	_state = State.HIDDEN
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_property(_bubble, ^"modulate:a", 0.0, FADE_DURATION)
	_pop_tween.tween_callback(_hide_now)

func _hide_now() -> void:
	_state = State.HIDDEN
	_bubble.visible = false
	_bubble.modulate.a = 1.0
	_bubble.scale = Vector2.ONE

# --- Typing -------------------------------------------------------------------

## Reveals the text one character at a time, at an irregular, human pace,
## growing the bubble whenever the typing reaches a new line.
func _type_text() -> void:
	_stop_typing()
	var text := _text.text
	# A tween with no steps is an error, and there is nothing to type anyway.
	if text.is_empty():
		_finish_typing()
		return
	_reveal(0)
	# The whole line is laid out upfront: one random pause, then one more
	# character, per keystroke.
	_type_tween = create_tween()
	for i in text.length():
		_type_tween.tween_interval(_keystroke_delay(text[i - 1] if i > 0 else ""))
		_type_tween.tween_callback(_reveal.bind(i + 1))
	_type_tween.finished.connect(_finish_typing)
	_play_talking()

func _reveal(count: int) -> void:
	_text.visible_characters = count
	_wanted_height = _height_for(count)

## Cancels the typing in flight, leaving the text as far as it got.
func _stop_typing() -> void:
	if _type_tween != null:
		_type_tween.kill()
		_type_tween = null
	_talking.stop()

## The line is fully shown, whether typed to the end or skipped.
func _finish_typing() -> void:
	_type_tween = null
	_text.visible_characters = -1
	_wanted_height = _full_height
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
