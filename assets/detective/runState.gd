extends PlayerState
#RUNNING
@export var speed:float=3
var air_time:=0.0
var time_running:=0.0

func enter(previous_state_path: String, _data := {}) -> void:
	print("%s to Running" % previous_state_path)
	fighter.play_animation("run_Running",1.5,true)
	time_running=0.0
	$"../../GPUParticles3D".emitting=true

func process_update(_delta: float) -> void:
	var input: PlayerInputState = fighter.input_state()
	if input != null and not input.move.is_zero_approx():
		fighter.face_input_smooth(input.move, _delta)

func physics_update(_delta: float) -> void:
	fighter.apply_root_motion(_delta)
	fighter.move_and_slide()
	if check_transition():
		$"../../GPUParticles3D".emitting=false
		return 

func check_transition()->bool:
	var input: PlayerInputState = fighter.input_state()
	if input == null:
		return false
		#Stop
	if input.move.is_zero_approx():
		finished.emit("Stop")
		return true
	if !input.run:
		finished.emit("Walk")
		return true
	if input.just_pressed("action"):
		finished.emit("Action")
		return true
	return false
