class_name Fighter
extends CharacterBody3D

var player_data: PlayerData

@export var interest:Node3D


@export_group("Movement")
## Braking rate (m/s²) used by apply_friction in the non-root-motion states.
## Without it Idle/Stop call move_and_slide() with the last frame's walk velocity
## still in `velocity`, so the character keeps gliding after you let go.
@export var deceleration := 20.0
## Per-frame turn factor used by face_input (frame-rate dependent).
@export_range(0.0, 1.0) var rotation_speed := 0.2
## Turn easing rate for face_input_smooth — higher = snappier. Frame-rate independent.
@export var turn_sharpness := 12.0



@export_group("Wiring")
@export var animation_player_path: NodePath = ^"AnimationPlayer"
@export var state_machine_path: NodePath = ^"StateMachine"
@export var interaction_sensor_path: NodePath = ^"InteractionSensor"


@export var collision_shape: CollisionShape3D
@export var bone_names: Array[StringName] = [
"root","Hips", "HeadTop_End", "LeftLeg", "RightLeg", "LeftToeBase", "RightToeBase"
]
@export var skeleton: Skeleton3D
@export var collision_base_y := 0.0   ## fixed capsule bottom (feet level); only the top tracks the skeleton
var _bone_ids: Array[int]
var gravity=9.0

@onready var animation_player: FighterAnimator = $chara_anim/AnimationPlayer#get_node(animation_player_path) as FighterAnimator
@onready var state_machine: StateMachine = get_node_or_null(state_machine_path)
@onready var interaction: InteractionSensor = get_node_or_null(interaction_sensor_path)

func _ready() -> void:
	# Single player: nobody assigns player_data from a lobby any more, so the
	# fighter provides its own. Assign player_data before _ready() (e.g. from a
	# spawner) to override this.
	if player_data == null:
		player_data = PlayerData.new()
		player_data.init(0)
	# Advance the animation on the PHYSICS tick so root motion accumulates once
	# per physics frame — the same frame we read it and move_and_slide(). Left on
	# the default (idle) the mixer accumulates per *rendered* frame while we still
	# divide by the physics delta, so root_velocity comes out scaled by
	# (physics_fps / render_fps) and the character crawls.
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	# Root motion is expressed in the mixer root's local space; that node carries
	# the model's own scale, which the body does not.
	_cache_root_motion_scale()
	if state_machine:
		state_machine.init()
	# Put the detective's meshes on the outline-occluder layer so the interactable
	# outline is cut away where she stands in front of a prop. owned = false: the
	# meshes live inside the imported .blend instance.
	for node in find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).layers |= InteractableNode.OUTLINE_OCCLUDER_LAYER

func _process(delta: float) -> void:
	update_interest()
	# States own their own move_and_slide(); just forward the tick.
	if state_machine:
		state_machine.process_update(delta)
func update_interest():
	# World space on purpose: interactables live inside imported levels (museum/...),
	# so their local position is relative to the level, not to the scene.
	interest.global_position=global_position
	if(interaction.current):
		interest.global_position=global_position.lerp(interaction.current.interaction_point(),.75)

func _physics_process(delta: float) -> void:
	# Refresh the input snapshot FIRST, on the fixed tick, so every state this
	# frame reads the same committed edges (just_pressed fires exactly once).
	if player_data:
		player_data.input_state.advance(delta)
	# Sample root motion here (physics rate) before the state moves the body.
	process_rootbone(delta)
	if state_machine:
		state_machine.physics_update(delta)
	# Torso runs AFTER the legs: the legs own move_and_slide(), so the hold point
	# is only at its final world position once the body has been moved.

func input_state() -> PlayerInputState:
	return player_data.input_state if player_data else null

func get_player_data() -> PlayerData:
	return player_data
func get_animation_player()->AnimationPlayer:
	return animation_player

## The prop the detective could examine right now, or null. States read this
## instead of running their own proximity checks.
func interaction_target() -> InteractableNode:
	return interaction.current if interaction != null else null
# --- Movement helpers states call -------------------------------------------
func apply_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = -gravity * delta   # small constant push so is_on_floor() stays stable
	else:
		velocity.y -= gravity * delta   # accumulate while airborne

## Horizontal velocity from the animation's root motion, vertical from gravity.
## Root motion for locomotion is planar — its Y is intentionally ignored so
## natural gravity fully owns the vertical.
func apply_root_motion(delta: float) -> void:
	velocity.x = root_velocity.x
	velocity.z = root_velocity.z
	apply_gravity(delta)

## Brake horizontal velocity toward zero at a fixed rate so the character
## slides to a natural stop instead of coasting forever (or snapping dead).
func apply_friction(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)

func play_action(action: String, hint := "", speed := 1.0) -> void:
	animation_player.play_action(action, hint, speed)

## Play one exact clip by name ("Idle_Idle").
func play_animation(anim: String, speed := 1.0,random=false) -> void:
	animation_player.play_animation(anim, speed)
	if random:
		animation_player.seek(randf_range(0.0,1.0))

## True while a variant of `action` is the current clip.
func is_playing_action(action: String) -> bool:
	return animation_player.is_playing_action(action)

## Rotate the body to face the movement direction (move.y = forward = -Z).
func face_input(dir: Vector2, _delta: float) -> void:
	if dir.is_zero_approx():
		return
	var world_dir := Vector3(dir.x, 0.0, -dir.y)
	rotation.y = lerp_angle(rotation.y, atan2(world_dir.x, world_dir.z), rotation_speed)

## Same as face_input, but FRAME-RATE-INDEPENDENT and eased: the turn takes the
## same time at any FPS and settles smoothly (no fixed per-frame snap). Tune with
## turn_sharpness — higher = snappier.
func face_input_smooth(dir: Vector2, delta: float,sharpness=-1) -> void:
	if dir.is_zero_approx():
		return
	var world_dir := Vector3(dir.x, 0.0, -dir.y)
	var target := atan2(world_dir.x, world_dir.z)
	if sharpness==-1:
		rotation.y = lerp_angle(rotation.y, target, 1.0 - exp(-turn_sharpness * delta))
	else:
		rotation.y = lerp_angle(rotation.y, target, 1.0 - exp(-sharpness * delta))

## Locomotion driven by the animation's root bone. Requires the AnimationPlayer's
## Root Motion Track to point at the skeleton root, else stays zero.
var root_velocity: Vector3 = Vector3.ZERO

## Extra tuning on top of the automatic model-scale correction — bump it to make
## the character cover more ground per stride than the animation actually does.
@export var root_motion_scale := 1.0
## Auto-detected at _ready(): the mixer root's scale relative to this body.
## get_root_motion_position() returns a displacement in the mixer root's LOCAL
## space, so on a scaled model (chara_anim is 1.905x here) the raw value is that
## many times too small and the feet slide badly.
var _model_scale := 1.0

func _cache_root_motion_scale() -> void:
	var anim_root := animation_player.get_node_or_null(animation_player.root_node) as Node3D
	if anim_root == null:
		return
	# Scale of the mixer root expressed relative to this body, so any intermediate
	# scaled node is accounted for and a 1:1 rig stays exactly 1.0.
	var rel := global_basis.inverse() * anim_root.global_basis
	_model_scale = rel.get_scale().y

func process_rootbone(delta: float) -> void:
	# Displacement baked into this frame of animation, in the mixer root's space.
	var current_pos: Vector3 = animation_player.get_root_motion_position() * _model_scale * root_motion_scale
	# Snapshot the body's orientation BEFORE we add this frame's root rotation —
	# the displacement belongs to the pose we were in while it was accumulated.
	var current_rot: Quaternion = get_quaternion()
	# Order matters (quaternions do not commute): undo the accumulated root spin
	# in ANIMATION space first, then lift the result into WORLD space with the
	# body's rotation. Doing it the other way round steers the character away from
	# the direction it is facing.
	root_velocity = (current_rot * (animation_player.get_root_motion_rotation_accumulator().inverse() * current_pos)) / delta

	# apply the bone's own rotation to the body
	set_quaternion(current_rot * animation_player.get_root_motion_rotation())
