class_name PlayerState extends State

var fighter: Fighter

func _ready() -> void:
	await owner.ready
	fighter = owner as Fighter
	assert(fighter != null, "The PlayerState state type must be used only in the player scene. It needs the owner to be a Player node.")
	connect_signal()

func is_on_floor() -> bool:
	return fighter.is_on_floor()

const ANIM_END_LEAD := 0.15
## True once the playing clip has `lead_time` seconds of WALL CLOCK left.
## Emit the transition here rather than waiting for is_playing() to go false:
## the next state's play() then cross-fades over this clip's tail instead of
## over its frozen last pose. Pass a lead_time >= the set_blend_time registered
## for the pair, or the fade still starts after the clip has already stopped.
## `clip` guards against firing on whatever else happens to be playing.
func anim_about_to_finish(lead_time: float = ANIM_END_LEAD, clip: String = "") -> bool:
	var ap :AnimationPlayer= fighter.get_animation_player()
	if ap == null or not ap.is_playing():
		return false
	if not clip.is_empty() and not ap.current_animation.ends_with(clip):
		return false
	# A looping clip never reaches its end — position wraps instead.
	var anim := ap.get_animation(ap.current_animation)
	if anim == null or anim.loop_mode != Animation.LOOP_NONE:
		return false
	var total: float = ap.current_animation_length
	if total <= 0.0:
		return false
	# current_animation_position is in animation seconds; states play clips at
	# custom speeds (Stop runs at 1.5x), so convert the remainder to real time.
	var speed: float = absf(ap.get_playing_speed())
	if speed <= 0.0:
		return false
	return (total - ap.current_animation_position) / speed <= lead_time
