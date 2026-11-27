extends PlayerState
#IDLE

func enter(previous_state_path: String, _data := {}) -> void:
	print("%s to Idle" % previous_state_path)
	fighter.play_animation("Idle_Standing Idle")

func physics_update(_delta: float) -> void:
	fighter.apply_friction(_delta)
	fighter.apply_gravity(_delta)
	fighter.apply_root_motion(_delta)
	
	fighter.move_and_slide()
	if check_transition():
		return

func check_transition() -> bool:
	var input:PlayerInputState=fighter.input_state()

	if input == null:
		return false
	# The EDGE, not the held flag: input.action stays true while the key is down,
	# so it would re-enter Action (and re-open the dialogue) every single tick.
	if input.just_pressed("action"):
		finished.emit("Action")
		return true

	if input.move.length() > 0.1:
		finished.emit("Walk")
		return true
	return false
