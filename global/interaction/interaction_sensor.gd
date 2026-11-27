class_name InteractionSensor
extends Node3D

## Resolves "what is the detective standing next to" down to ONE object.
##
## Deliberately not an Area3D: that would need an Area3D + CollisionShape3D
## child on every prop plus a layer/mask pair, and the reach would live on the
## shape rather than on the object that owns the behaviour. A room holds tens of
## props, so a few distance_squared_to() per tick costs less than the physics
## server bookkeeping it replaces. Swap to an Area3D only if a scene ever grows
## into the hundreds.

## Emitted whenever the winning candidate changes, including to null when the
## detective walks away. Drive the prompt/hint UI off this.
signal target_changed(target: interactable_object)

## How far off the facing direction a prop may sit and still be considered.
## 1.0 = must be dead ahead, 0.0 = a 90° cone, -1.0 = ignore facing entirely.
## Slightly negative keeps props just past the shoulders eligible, which feels
## far better than a strict cone when the camera is orbited.

@export_range(-1.0, 1.0, 0.05) var facing_tolerance := -0.2

## Detective vision: while this is held, EVERY enabled prop is outlined, not just
## the one in reach. Lives here rather than in its own node because this is
## already the one place that walks the interactable group.
@export var reveal_action: StringName = &"zoomout"

## The best candidate right now, or null. Read it, do not assign it.
var current: interactable_object = null

var _revealing := false

func _physics_process(_delta: float) -> void:
	_update_reveal()
	var best: interactable_object = null
	# Nearest wins, so track the smallest squared distance seen so far.
	var best_dist_sq := INF
	var origin := global_position
	var forward := global_basis.z

	for node in get_tree().get_nodes_in_group(interactable_object.GROUP):
		var obj := node as interactable_object
		if obj == null or not obj.enabled:
			continue

		var to_obj := obj.interaction_point() - origin
		var dist_sq := to_obj.length_squared()
		if dist_sq > obj.interact_radius * obj.interact_radius+5.0:
			continue

		# Flattened before the facing test: standing on a step above a prop
		# should not tilt it out of the cone.
		to_obj.y = 0.0
		if to_obj.length_squared() > 0.0001 and forward.dot(to_obj.normalized()) < facing_tolerance:
			continue

		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = obj

	if best != current:
		# The sensor owns "who is the target", so it owns showing that fact.
		# is_instance_valid because a prop can be freed while it is the target
		# (picked up, scene swapped) and `current` would still point at it.
		if is_instance_valid(current):
			current.set_highlighted(false)
		current = best
		if current != null:
			current.set_highlighted(true)
		target_changed.emit(current)

## Only touches the props on the frame the key goes down or up, so holding
## detective vision costs nothing per tick.
func _update_reveal() -> void:
	var wanted := Input.is_action_pressed(reveal_action)
	if wanted == _revealing:
		return
	_revealing = wanted
	for node in get_tree().get_nodes_in_group(interactable_object.GROUP):
		var obj := node as interactable_object
		if obj != null and obj.enabled:
			obj.set_revealed(wanted)
