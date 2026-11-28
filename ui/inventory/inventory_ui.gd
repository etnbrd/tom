class_name InventoryUI
extends Control

## What the detective carries, from the scenario's "inventaire" column, shown as
## a row of icons.
##
## Unlike the other columns, each cell is the WHOLE inventory at that step, and
## an empty cell means an empty inventory (not "keep the previous one"). A cell
## lists words separated by commas, semicolons, spaces or line breaks; each word
## is the name of an image in IMAGES_DIR (`scotch` -> scotch.png).

const THREAD := "inventaire"
const IMAGES_DIR := "res://assets/images/"
const ICON_SIZE := Vector2(72, 72)

## The pop when the contents change, scaled up from the box's corner.
const POP_DURATION := 0.6
const POP_START_SCALE := Vector2(0.6, 0.6)

@onready var _items: HBoxContainer = $Panel/Items

var _words := PackedStringArray()
var _tween: Tween
static var _word_pattern := RegEx.create_from_string("[^,;\\s]+")

func _ready() -> void:
	# Every word of the whole column is checked now, so a typo in the sheet shows
	# up at startup rather than at the step that uses it.
	for cell in Scenario.get_thread(THREAD)[Scenario.KEY_STATES]:
		for word in parse(cell):
			assert(ResourceLoader.exists(image_path(word)), "Inventory: no image %s for '%s'." % [image_path(word), word])
	Scenario.state_updated.connect(_on_state_updated)
	_apply(false)

func _on_state_updated(_state_index: int) -> void:
	_apply(true)

func _apply(animate: bool) -> void:
	var words := parse(Scenario.get_state(THREAD))
	visible = not words.is_empty()
	if words == _words:
		return
	_words = words
	for child in _items.get_children():
		_items.remove_child(child)
		child.queue_free()
	for word in words:
		var icon := TextureRect.new()
		icon.texture = load(image_path(word))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = ICON_SIZE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.name = word
		_items.add_child(icon)
	if animate and visible:
		_pop()

func _pop() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# Anchored bottom-right: grow out of that corner.
	pivot_offset = size
	scale = POP_START_SCALE
	_tween = create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, ^"scale", Vector2.ONE, POP_DURATION)

static func parse(cell: String) -> PackedStringArray:
	var words := PackedStringArray()
	for m in _word_pattern.search_all(cell):
		words.append(m.get_string())
	return words

static func image_path(word: String) -> String:
	return IMAGES_DIR + word + ".png"
