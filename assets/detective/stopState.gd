extends PlayerState
#stop

func enter(previous_state_path: String, _data := {}) -> void:
	print("%s to Stop" % previous_state_path)
	fighter.play_animation("stop_Stop Walking",1.5,true)

func physics_update(_delta: float) -> void:
	fighter.apply_root_motion(_delta)

	fighter.apply_gravity(_delta)
	fighter.move_and_slide()
	if check_transition():
		return

func check_transition() -> bool:
	var input:PlayerInputState=fighter.input_state()

	if input == null:
		return false
	if input.action:
		finished.emit("Action")
		return true

	if !fighter.get_animation_player().is_playing():
		finished.emit("Idle")
		return true

	if input.move.length() > 0.1:
		finished.emit("Walk")
		return true

	return false
