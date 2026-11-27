class_name FighterAnimator
extends AnimationPlayer

## Playback API for the fighter. Two ways to play:
##   play_action("idle")            → a random (or hinted) variant of an action
##   play_animation("Idle_Idle")    → one exact clip
## Both accept bare names and work whether the library is [Global] or named.

# action key ("idle","run","jump"…) -> [full clip names in that group]
var _variants: Dictionary = {}
# bare name ("Idle_Idle") -> full name ("full_locomotion/Idle_Idle")
var _by_name: Dictionary = {}

func _ready():
	_index_animations()
	configure_blending_times()

# --- Playback ----------------------------------------------------------------

## Play a variant of an action — the clip-name prefix before the first "_"
## (so "Idle_Idle", "run_Running course", "jump_Front Flip" → idle/run/jump).
## `hint` picks a specific variant by substring; otherwise one at random.
## `speed` scales playback.
func play_action(action: String, hint := "", speed := 1.0) -> void:
	var pool: Array = _variants.get(action.to_lower(), [])
	if pool.is_empty():
		return
	var clip := ""
	if not hint.is_empty():
		for c in pool:
			if hint.to_lower() in String(c).to_lower():
				clip = c
				break
	if clip.is_empty():
		clip = pool[randi() % pool.size()]
	play(clip, -1, speed)

## Play one exact clip. Accepts a bare name ("Idle_Idle") or a full one
## ("full_locomotion/Idle_Idle"); no-op if it doesn't exist.
func play_animation(anim: String, speed := 1.0) -> void:
	var full: String = _by_name.get(anim, anim)
	if has_animation(full):
		play(full, -1, speed)

## True while a variant of `action` is the current clip.
func is_playing_action(action: String) -> bool:
	return current_animation.get_file().to_lower().begins_with(action.to_lower())

# --- Indexing ----------------------------------------------------------------

## Group every clip by prefix (for play_action) and map bare -> full (for
## play_animation), so both work whether the library is named or [Global].
func _index_animations() -> void:
	_variants.clear()
	_by_name.clear()
	for full in get_animation_list():
		var bare := full.get_file()   # strips any "lib/" prefix
		_by_name[bare] = full
		var key := bare.split("_")[0].to_lower()
		if not _variants.has(key):
			_variants[key] = []
		_variants[key].append(full)

# --- Blend times -------------------------------------------------------------

## Blend rules written against ACTION PREFIXES (the part before the first "_"),
## the same keys play_action uses. One row covers every variant in a group, so
## "dance" already means both Hip Hop clips and a variant added to the group
## later inherits its timings without touching this table.
##
## Each side is a prefix, an exact clip name ("stop_Stop Walking") to single one
## variant out of its group, or an Array mixing both.
##   [from, to, seconds, symmetric] — symmetric also registers the to -> from
## leg, which is the one that is easy to forget and shows up as a pop on the
## way back.
const BLEND_RULES := [
	["idle",              "walk",    0.15, true],
	["walk",              "run",     0.15, true],
	[["walk","run"],      "stop",    0.25, false],
	["stop",              "idle",    0.35, false],
	["stop",              "walk",    0.25, false],
	["idle",              "dance",   0.35, false],
	["dance",             "walk",    0.35, false],
	["jump",              "run",    0.45, true],
	["jump",              ["walk","run"],    0.2, true],

	[["talk", "talking"], ["idle","walk","stop"],    0.25, true],
]

## Baseline applied to every pair before the rules run, so a clip group nobody
## wrote a rule for (sitting, reaction) still fades instead of hard-cutting.
## Set to 0.0 for explicit-rules-only.
const DEFAULT_BLEND := 0.2

func configure_blending_times() -> void:
	if DEFAULT_BLEND > 0.0:
		_blend_every_pair(DEFAULT_BLEND)
	for rule in BLEND_RULES:
		blend_actions(rule[0], rule[1], rule[2], rule[3])

## Register `time` between every clip of the `from` group and every clip of the
## `to` group, and back again when `symmetric`.
func blend_actions(from_action, to_action, time: float, symmetric := false) -> void:
	var from_clips := _clips_for(from_action)
	var to_clips := _clips_for(to_action)
	# set_blend_time accepts names that do not exist without complaining, so a
	# typo would otherwise just silently never blend.
	if from_clips.is_empty() or to_clips.is_empty():
		push_warning("FighterAnimator: blend rule %s -> %s matches no clip" % [from_action, to_action])
		return
	for a in from_clips:
		for b in to_clips:
			if a == b:
				continue
			set_blend_time(a, b, time)
			if symmetric:
				set_blend_time(b, a, time)

## Resolve a rule token to full clip names. An exact clip name wins over a
## prefix, so one variant can be given its own timing inside its group.
func _clips_for(token) -> Array:
	if token is Array:
		var merged: Array = []
		for t in token:
			for c in _clips_for(t):
				if c not in merged:
					merged.append(c)
		return merged
	var key := String(token)
	if _by_name.has(key):
		return [_by_name[key]]
	return (_variants.get(key.to_lower(), []) as Array).duplicate()

func _blend_every_pair(time: float) -> void:
	var all := get_animation_list()
	for a in all:
		for b in all:
			if a != b:
				set_blend_time(a, b, time)
