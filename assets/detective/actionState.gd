extends PlayerState
#Action

const CLIP := "talk_detective_TDontKnow"
## Hand off this many seconds BEFORE the clip ends so Idle's play() cross-fades
## over its tail. Keep it >= the CLIP -> Idle blend time registered in
## FighterAnimator.configure_blending_times().
const EXIT_LEAD := 0.25

func enter(previous_state_path: String, _data := {}) -> void:
	print("%s to Action" % previous_state_path)
	
	# With nothing in reach the same clip still reads fine — it is a shrug, which
	# is exactly what "there is nothing here" should look like.
	var target := fighter.interaction_target()
	if target != null:
		# The press may also close a line left open (e.g. she walked a bit, which
		# went back to Idle): nothing to react to then.
		if not target.interact():
			finished.emit("Idle")
			return
		fighter.play_animation("action_Reacting")
	else:
		if(previous_state_path=="Run"):
			finished.emit("Jump")
			return

		fighter.play_animation(CLIP)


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

	# She stays here while reacting (action_Reacting loops), so presses must be
	# handled here too: interact() skips the typing, or closes the line once it is
	# fully shown — and then she is done reacting.
	if input.just_pressed("action"):
		var target := fighter.interaction_target()
		if target != null and not target.interact():
			finished.emit("Idle")
			return true

	if input.move.length() > 0.1:
		finished.emit("Walk")
		return true

	if anim_about_to_finish(EXIT_LEAD, CLIP):
		finished.emit("Idle")
		return true
	return false
