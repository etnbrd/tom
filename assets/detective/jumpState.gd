extends PlayerState
#Jump
@export var speed:float=3

func enter(previous_state_path: String, _data := {}) -> void:
	print("%s to Running" % previous_state_path)
	fighter.play_animation("Jump_Jump Over",1.75)

func process_update(_delta: float) -> void:
	var input: PlayerInputState = fighter.input_state()
	if input != null and not input.move.is_zero_approx():
		fighter.face_input_smooth(input.move, _delta)

func physics_update(_delta: float) -> void:
	fighter.apply_root_motion(_delta)
	fighter.move_and_slide()
	check_transition()
	
func check_transition()->bool:
	var input: PlayerInputState = fighter.input_state()
	if input == null:
		return false
		#Stop
	var ap=fighter.get_animation_player()
	
	if(ap.get_current_animation_position()>=ap.get_current_animation_length()-.45):
		finished.emit("Run")
		return true
	return false
