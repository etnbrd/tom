class_name State
extends Node

# Base State class for the node-based FSM.
#
# A state is a Node that lives as a child of a StateMachine. It owns one
# slice of behavior — Idle, Move, Jump, Punch, etc. — and exposes lifecycle
# methods the StateMachine calls on it. States NEVER touch _process /
# _physics_process / _input directly: that would let multiple states run
# concurrently and defeat the whole point of a state machine.
#
# Transition rules:
#   * A state never changes state directly.
#   * To request a transition, it emits `finished(next_state_name)`.
#   * The StateMachine receives that signal and performs the actual switch
#     (exit current → swap → enter new).
# This keeps states fully decoupled from each other and from the SM internals.

## Emit this with the target state's Node name when this state wants to
## hand off to another. The StateMachine validates the name and runs the
## transition. Emitting from a state that's not currently active is ignored
## (handled by the StateMachine via source-identity check).
@warning_ignore("unused_signal")
signal finished(next_state_name: StringName)

## Called once after the StateMachine has cached its child states. Receive
## the "owner" context (e.g. the FighterController) so states can reach
## controller methods without get_parent() chains. Subclasses typecast the
## context to whatever they need.
func setup(_context: Node) -> void:
	pass

## Called when this state becomes active. previous_state_name is empty on
## the initial transition.
func enter(previous_state_path: String, _data := {}) -> void:
	pass

func exit() -> void:
	pass

## Called every frame the state is active (forwarded by the StateMachine
## from its own _unhandled_input).
func handle_input(_event: InputEvent) -> void:
	pass

## Called every _process tick (forwarded by the StateMachine).
func process_update(_delta: float) -> void:
	pass

## Called every _physics_process tick (forwarded by the StateMachine).
func physics_update(_delta: float) -> void:
	pass

func connect_signal() -> void:
	pass
