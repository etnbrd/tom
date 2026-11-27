class_name PlayerInputState
extends RefCounted

## One player's input for a frame — a SOURCE-AGNOSTIC snapshot. Whatever drives
## the player (the local player, AI, network, replay) fills the raw intent below;
## then commit() derives edges + press history. Gameplay/behaviour states read
## only the query API (pressed / just_pressed / just_released / pressed_within /
## combo) plus the move & look vectors — they never touch an input device.
##
## This game is SINGLE-PLAYER: there is no per-device ownership. poll() reads the
## InputMap through the global Input singleton, which already merges the keyboard
## and EVERY connected joypad (the action events are bound with device = -1), so
## any controller or the keyboard drives the one and only player.

# --- Raw intent (a provider fills these each tick) ---------------------------
var move: Vector2 = Vector2.ZERO
var look: Vector2 = Vector2.ZERO
var jump   := false
var run   := false
var grab   := false
var action := false
var fire   := false

# --- Derived by commit() -----------------------------------------------------
## Button actions we derive edges/history for.
const BUTTONS := ["jump", "run", "grab", "action", "fire"]
## Seconds a press stays available for combos / buffering.
const COMBO_WINDOW := 0.6

var _was := {}                # held last tick
var _pressed := {}            # rising edge this tick
var _released := {}           # falling edge this tick
var _now: float = 0.0         # game time of the last commit (seconds)
var history: Array = []       # recent presses [{a, t}], oldest first


## Names of the InputMap actions backing each raw button, so renaming an action
## in Project Settings only has to be reflected here.
const ACTION_MAP := {
	"jump":   &"jump",
	"run":   &"run",
	"grab":   &"grab",
	"action": &"action",
	"fire":   &"fire",
}

# --- Local-player provider ---------------------------------------------------

## Read the keyboard + every connected joypad into the raw intent. Input's action
## queries are device-agnostic, so no device filtering happens (or should happen)
## here. Actions missing from the InputMap are simply left false rather than
## raising "nonexistent InputMap action", which keeps partially-bound projects
## running.
func poll() -> void:
	# get_vector applies the actions' deadzones and normalises the diagonal.
	# Order is (neg_x, pos_x, neg_y, pos_y): "down" before "up" so that pressing
	# up yields move.y = +1, matching the convention that move.y is FORWARD (-Z).
	move = Input.get_vector(&"left", &"right", &"down", &"up")
	for b in BUTTONS:
		var action_name: StringName = ACTION_MAP[b]
		set(b, InputMap.has_action(action_name) and Input.is_action_pressed(action_name))

## Poll the local devices and commit, advancing the internal clock by `delta`.
## Call once per fixed tick from whatever owns this state. Providers that are not
## the local player (AI, network, replay) skip this and call commit() themselves
## after writing the raw intent.
func advance(delta: float) -> void:
	poll()
	commit(_now + delta)

## Derive edges + press history from this tick's raw values. `now` is fixed-step
## game time in seconds (monotonic → deterministic for replay/netcode).
func commit(now: float) -> void:
	_now = now
	for b in BUTTONS:
		var held: bool = get(b)
		var was: bool = _was.get(b, false)
		_pressed[b] = held and not was
		_released[b] = was and not held
		if _pressed[b]:
			history.append({"a": b, "t": now})
		_was[b] = held
	while not history.is_empty() and now - history[0].t > COMBO_WINDOW:
		history.pop_front()

# --- Query API (what states / behaviours read) -------------------------------

## Held right now — use to CONTINUE an action (e.g. keep sliding).
func pressed(a: String) -> bool:       return get(a)
## Went down THIS tick — use to START/trigger.
func just_pressed(a: String) -> bool:  return _pressed.get(a, false)
## Went up THIS tick — use to react at the release instant (variable jump height).
func just_released(a: String) -> bool: return _released.get(a, false)

## Was `a` pressed within the last `window` seconds? (jump-buffer / leniency)
func pressed_within(a: String, window: float) -> bool:
	for i in range(history.size() - 1, -1, -1):
		if history[i].a == a:
			return _now - history[i].t <= window
	return false

## True if the most recent presses END with `seq` (e.g. ["dash","jump"]) within
## COMBO_WINDOW. Call consume_combo() after acting so it fires once.
func combo(seq: Array) -> bool:
	if history.size() < seq.size():
		return false
	var start := history.size() - seq.size()
	for i in seq.size():
		if history[start + i].a != seq[i]:
			return false
	return history[history.size() - 1].t - history[start].t <= COMBO_WINDOW

func consume_combo() -> void:
	history.clear()

# --- Serialization (for replay / netcode providers) --------------------------

func snapshot() -> Dictionary:
	var d := {"move": move, "look": look}
	for b in BUTTONS:
		d[b] = get(b)
	return d

func apply_snapshot(d: Dictionary) -> void:
	move = d.get("move", Vector2.ZERO)
	look = d.get("look", Vector2.ZERO)
	for b in BUTTONS:
		set(b, d.get(b, false))
