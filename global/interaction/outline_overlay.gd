class_name InteractableOutline
extends Control

## Draws the screen-space outline for whichever props are currently on
## interactable_object.OUTLINE_LAYER -- the one in reach, or all of them while
## detective vision is held. The props decide; this only renders.
##
## The mask is a SubViewport SHARING the main World3D, with a camera culled to
## that layer. Nothing is duplicated: the very same MeshInstance3D nodes render
## into it, so there are no clones to build, free, or keep in sync. The
## silhouette comes from ALPHA -- opaque geometry writes 1, the transparent
## background stays 0 -- which is why no material override is needed.
##
## Known limit: props outline THROUGH walls. Occlusion would need the level in
## the mask pass, and the level would then fill the mask. For detective vision
## that is usually the wanted behaviour.

## Authoritative: _ready() pushes this onto the material, so editing the colour
## on OutlineRect's material does nothing at runtime — change it here.
@export var outline_color: Color = Color(1.0, 0.897, 0.23)
@export_range(0.5, 8.0, 0.5) var thickness := 2.0
@export var fade_time := 0.12
## Render one throwaway frame of the whole effect at load. Without it the first
## keypress stalls: that is when the render targets get allocated, the canvas
## shader compiles, and every material in the mask needs a fresh pipeline for a
## render pass with a different sample count and no TAA.
@export var warm_up := true

@onready var _mask_viewport: SubViewport = $MaskViewport
@onready var _mask_camera: Camera3D = $MaskViewport/MaskCamera
@onready var _occluder_viewport: SubViewport = $OccluderViewport
@onready var _occluder_camera: Camera3D = $OccluderViewport/OccluderCamera
@onready var _rect: ColorRect = $OutlineRect

var _material: ShaderMaterial
var _active := false
var _fade_tween: Tween
var _warming := false

func _ready() -> void:
	# The camera moves in _process; run after it or the mask trails the view by
	# a frame whenever the camera is moving -- which is exactly when zoomout is
	# held, since camera_3d.gd lerps the FOV on the same action.
	process_priority = 100

	_mask_viewport.world_3d = get_viewport().world_3d
	_mask_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mask_camera.cull_mask = interactable_object.OUTLINE_LAYER

	_occluder_viewport.world_3d = get_viewport().world_3d
	_occluder_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_occluder_camera.cull_mask = interactable_object.OUTLINE_OCCLUDER_LAYER

	_material = _rect.material as ShaderMaterial
	_material.set_shader_parameter(&"mask_tex", _mask_viewport.get_texture())
	_material.set_shader_parameter(&"occluder_tex", _occluder_viewport.get_texture())
	_material.set_shader_parameter(&"outline_color", outline_color)
	_material.set_shader_parameter(&"thickness", thickness)
	_material.set_shader_parameter(&"fade", 0.0)
	_rect.visible = false

	get_viewport().size_changed.connect(_match_viewport_size)
	_match_viewport_size()

	if warm_up:
		_warm_up()

## Draws the real thing for two frames at fade 0 — invisible, but enough to make
## the GPU allocate both targets and compile every pipeline the effect needs.
## The props are put on the outline layer for the duration, otherwise the mask
## renders nothing and their pipelines are never built, which is most of the cost.
func _warm_up() -> void:
	_warming = true
	await get_tree().process_frame   # let every prop's _ready() register it

	var props := get_tree().get_nodes_in_group(interactable_object.GROUP)
	for node in props:
		var obj := node as interactable_object
		if obj != null:
			obj.set_revealed(true)

	_sync_camera()
	_material.set_shader_parameter(&"fade", 0.0)
	_rect.visible = true
	_mask_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_occluder_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	# Two frames: one to render the masks, one to draw the canvas pass that
	# samples them.
	await get_tree().process_frame
	await get_tree().process_frame

	_rect.visible = false
	_mask_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_occluder_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for node in props:
		var obj := node as interactable_object
		if obj != null:
			obj.set_revealed(false)
	_warming = false

func _process(_delta: float) -> void:
	if _warming:
		return
	# O(1): the props maintain the count as they join and leave the layer, so
	# nothing is scanned here.
	var wanted := interactable_object.outlined_count > 0
	if wanted != _active:
		_set_active(wanted)
	if _active:
		_sync_camera()

func _match_viewport_size() -> void:
	# 1:1 with the screen, so one mask pixel is one screen pixel and `thickness`
	# means the same thing at every resolution.
	var screen := get_viewport().get_visible_rect().size
	_mask_viewport.size = screen
	_occluder_viewport.size = screen

func _set_active(on: bool) -> void:
	_active = on
	if on:
		_mask_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_occluder_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_rect.visible = true
		_sync_camera()   # aim them before the first mask frame renders

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_material, ^"shader_parameter/fade", 1.0 if on else 0.0, fade_time)
	if not on:
		# Stop paying for the mask pass the moment it stops being visible.
		_fade_tween.finished.connect(_shut_down, CONNECT_ONE_SHOT)

func _shut_down() -> void:
	_rect.visible = false
	_mask_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_occluder_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _sync_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_copy_camera(cam, _mask_camera)
	# The two masks are compared per pixel, so any drift between the cameras
	# would misalign the cut-out against the outline.
	_copy_camera(cam, _occluder_camera)

func _copy_camera(from: Camera3D, to: Camera3D) -> void:
	# Copy the whole projection, not just the transform: camera_3d.gd lerps fov
	# while zoomout is held, so a stale fov would slide the mask off the props.
	to.global_transform = from.global_transform
	to.projection = from.projection
	to.fov = from.fov
	to.size = from.size
	to.near = from.near
	to.far = from.far
	to.keep_aspect = from.keep_aspect
