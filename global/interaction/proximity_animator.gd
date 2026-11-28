class_name ProximityAnimator
extends Node3D

## Plays an animation when the detective walks into an area, and another when she
## walks out: a door opening and closing, a display lighting up, ...
##
## Expects, under this node:
##   - a model (e.g. an instance of a .blend) with an AnimationPlayer anywhere
##     inside it, holding the two animations named below;
##   - an Area3D direct child, with a CollisionShape3D: the zone that triggers.
##
## Leaving halfway through the enter animation starts the exit one from the
## matching point, and vice versa, so the motion never jumps. That assumes the
## exit animation is the enter one in reverse, as for an opening and closing.

## Played when the detective enters the area.
@export var enter_animation: StringName = &"in"
## Played when the detective leaves the area.
@export var exit_animation: StringName = &"out"

var _player: AnimationPlayer

func _ready() -> void:
	var players := find_children("*", "AnimationPlayer", true, false)
	assert(players.size() == 1, "%s: expects exactly one AnimationPlayer in its model, found %d." % [get_path(), players.size()])
	_player = players[0]
	assert(_player.has_animation(enter_animation), "%s: no animation '%s' in %s." % [get_path(), enter_animation, _player.get_path()])
	assert(_player.has_animation(exit_animation), "%s: no animation '%s' in %s." % [get_path(), exit_animation, _player.get_path()])

	var areas := get_children().filter(func(child: Node) -> bool: return child is Area3D)
	assert(areas.size() == 1, "%s: expects exactly one Area3D child, found %d." % [get_path(), areas.size()])
	var area: Area3D = areas[0]
	assert(not area.find_children("*", "CollisionShape3D", false, false).is_empty(), "%s: no CollisionShape3D under it." % area.get_path())
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	if body is Fighter:
		_play(enter_animation, exit_animation)

func _on_body_exited(body: Node3D) -> void:
	if body is Fighter:
		_play(exit_animation, enter_animation)

## Plays `animation`; if `opposite` is still running, starts from the point that
## mirrors how far it got.
func _play(animation: StringName, opposite: StringName) -> void:
	var start := 0.0
	if _player.is_playing() and _player.current_animation == opposite:
		var progress := _player.current_animation_position / _player.current_animation_length
		start = (1.0 - progress) * _player.get_animation(animation).length
	_player.play(animation)
	_player.seek(start, true)
