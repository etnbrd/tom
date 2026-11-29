extends Node3D

@onready var character: Fighter = $"../CharacterBody3D"
var ofset
var last_pos
@onready var camera:Camera3D=$Camera3D
var og_fov
var og_rot
@export var interest:Node3D

@export_group("Run lead")
## How far ahead of the detective the rig drifts while she is running (metres).
@export var run_lead_distance := 1.5
## How fast the rig pushes out to that lead while running — higher = snappier.
@export var run_lead_gain := 1.5
## How fast the lead bleeds back to zero once she stops running. Deliberately
## much slower than the gain, so the camera eases home instead of snapping back.
@export var run_lead_return := 0.6

## Current lead offset, in world space. Added on top of `ofset` so the normal
## follow behaviour is untouched when it is zero.
var _lead := Vector3.ZERO
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	camera=$Camera3D
	og_fov=camera.fov
	ofset=global_position-character.global_position
	last_pos=character.global_position
	og_rot=rotation
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	update_lead(delta)
	#global_position=ofset+interest.global_position
	global_position=lerp(global_position,ofset+interest.global_position+_lead,delta*2.0)
	camera.fov=lerp(camera.fov,og_fov+remap(character.global_position.distance_to(last_pos),0,1,0,5),delta*4.0)
	last_pos=character.global_position
	
	if Input.is_action_pressed("zoomout"):
		zoomOut(delta)
	else:
		rotation=lerp(rotation,og_rot,delta*5.0)

## Jumps straight to its resting framing on the detective, e.g. after she was
## teleported: following her smoothly would sweep across the whole level, and the
## zoom, which reacts to how far she moved in a frame, would jump.
func snap() -> void:
	_lead = Vector3.ZERO
	interest.global_position = character.global_position
	global_position = ofset + character.global_position
	last_pos = character.global_position
	camera.fov = og_fov
	rotation = og_rot

## Push the rig ahead of the detective while she runs, then let it drift home.
## Both moves are exponential easings (frame-rate independent), with the return
## rate well below the gain so getting ahead reads as a burst and coming back
## reads as a slow settle.
func update_lead(delta: float) -> void:
	var target := Vector3.ZERO
	if is_running():
		# She always faces her movement direction (face_input_smooth), so the
		# flattened facing is a steadier lead axis than the raw velocity.
		var forward := character.global_transform.basis.z
		forward.y = 0.0
		if not forward.is_zero_approx():
			target = forward.normalized() * run_lead_distance
	var rate: float = run_lead_gain if target != Vector3.ZERO else run_lead_return
	_lead = _lead.lerp(target, 1.0 - exp(-rate * delta))

func is_running() -> bool:
	var sm: StateMachine = character.state_machine
	return sm != null and sm.state != null and sm.state.name == &"Run"

func zoomOut(delta):
	camera.fov=lerp(camera.fov,60.0,delta*10.0)
	rotation=lerp(rotation,Vector3(deg_to_rad(-8),0,deg_to_rad(-8)),delta*10.0)
	
