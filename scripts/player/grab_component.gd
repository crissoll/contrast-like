class_name GrabComponent
extends Node3D

## Emitted when the player starts holding a block (either canGrab or canPush).
signal grabbed(body: RigidBody3D)
## Emitted when the player releases the currently held block.
signal released(body: RigidBody3D)

enum GrabMode {
	NONE,
	GRAB, # Free carry in front of the player's face (group: canGrab)
	PUSH, # Same hold base as canGrab, constrained to forward/backward + orbit/rotate (group: canPush)
}

#region References
@export_group("References")
## Reference to the parent Player node.
@export var player: Player
## RayCast3D used to detect objects in front of the player in "canGrab" or "canPush".
@export var grab_raycast: RayCast3D
## Optional Area3D on the player used as a proximity fallback to detect blocks.
@export var grab_area: Area3D
## Marker3D representing the target position in front of the player where the object is held.
@export var grab_pos: Marker3D
## Optional CollisionShape3D on the player used to mirror the grabbed object's shape.
@export var alt_collision: CollisionShape3D
#endregion

#region Settings
@export_group("Grab Settings")
## Input action that must be held to grab/push an object (right mouse button by default).
@export var drag_action: StringName = &"drag_object"
## Group name for freely draggable blocks.
@export var grabbable_group: StringName = &"canGrab"
## Group name for push/pull/orbit blocks.
@export var pushable_group: StringName = &"canPush"
## If a wall keeps the block farther than this from its target position, drop it automatically.
@export var break_distance := 1.5
## Minimum horizontal distance between the player's center and the held block's center.
@export var min_hold_distance := 1.4

@export_group("Push / Orbit Settings")
## Movement speed (m/s) while pushing or pulling a canPush block (0 = use player.walk_speed).
@export_range(0.0, 30.0, 0.1) var push_move_speed := 4.5
## Rotation speed (rad/s) when pressing left/right to orbit around a canPush block and rotate it.
@export_range(0.0, 20.0, 0.1) var orbit_speed := 2.2
## Distance from the grabbed cube face center where the player snaps on grab (for canPush).
@export var player_snap_gap := 0.55
@export var push_forward_action: StringName = &"push_forward"
@export var push_backward_action: StringName = &"push_backward"
@export var push_left_action: StringName = &"push_left"
@export var push_right_action: StringName = &"push_right"

@export_group("Wall Contact")
## Speed multiplier used when the held block slides along a wall or another block.
@export_range(0.0, 1.0) var wall_slide_factor := 0.15
## If the movement direction is within this angle from the wall's perpendicular, stop completely.
@export_range(0.0, 89.0) var head_on_stop_angle_deg := 15.0

## Maximum number of slide steps per physics frame when resolving collisions.
const MAX_SLIDES := 4
## Contacts with normal.y below this threshold are treated as walls rather than floors/ceilings.
const WALL_NORMAL_MAX_Y := 0.7

@export_group("Visuals")
## Emission strength used to highlight the block while it is being held.
@export var grabbed_emission_energy := 0.6
#endregion

#region Runtime state
## The RigidBody3D currently held by the player (null when not holding anything).
var _picked: RigidBody3D = null
## Active interaction mode for the currently held block.
var _mode: GrabMode = GrabMode.NONE
## Horizontal distance between the player center and the block center while held.
var _hold_distance := 1.4
## Height of the block relative to the player at the moment of the grab.
var _hold_height := 0.0
## Block yaw relative to the player's facing direction at the moment of the grab.
var _relative_yaw := 0.0
## Current orbit/facing yaw of the player around the block in PUSH mode.
var _push_yaw := 0.0
## Cached material reference for toggling the grab highlight on the held block.
var _picked_material: StandardMaterial3D = null
## Cached mesh reference for restoring material_override on release.
var _picked_mesh: MeshInstance3D = null
## Original material_override before applying the grab highlight.
var _original_material_override: Material = null
## Original emission energy multiplier before the block was grabbed.
var _original_emission_energy := 0.0
#endregion


#region Lifecycle
func _ready() -> void:
	if player == null and get_parent() is Player:
		player = get_parent() as Player

	if alt_collision:
		alt_collision.visible = false
		alt_collision.disabled = true

	process_physics_priority = 100


func _physics_process(delta: float) -> void:
	if player == null:
		return

	_sync_raycast_and_grab_pos()

	if is_holding():
		if not Input.is_action_pressed(drag_action) or not _can_player_hold():
			release_object()
			return

		if _mode == GrabMode.PUSH:
			_process_push_mode(delta)
		else:
			_follow_face()
	else:
		if Input.is_action_just_pressed(drag_action) and _can_player_hold():
			_try_grab()
#endregion


#region Grab / Release
## Returns true while the player is holding an object.
func is_holding() -> bool:
	return _picked != null


## Tries to find a RigidBody3D in "canGrab" or "canPush" via RayCast3D first, then via GrabArea.
func _try_grab() -> void:
	if is_holding():
		return
	var hit := _find_target_with_normal()
	var target: RigidBody3D = hit.get("body", null)
	if target == null:
		return

	var face_normal: Vector3 = hit.get("normal", Vector3.ZERO)
	grab_object(target, face_normal)


## Returns a dictionary with "body" and outward horizontal "normal" of the hit cube face.
func _find_target_with_normal() -> Dictionary:
	# 1. RayCast3D directly in front of the player.
	if grab_raycast:
		grab_raycast.force_raycast_update()
		if grab_raycast.is_colliding():
			var collider := grab_raycast.get_collider()
			if collider is RigidBody3D and _is_supported_body(collider as RigidBody3D):
				var normal := _compute_nearest_face_normal(collider as RigidBody3D)
				return {"body": collider as RigidBody3D, "normal": normal}

	# 2. Fallback: closest supported body overlapping GrabArea.
	if grab_area:
		var closest: RigidBody3D = null
		var closest_dist_sq := INF
		for body in grab_area.get_overlapping_bodies():
			if body is RigidBody3D and _is_supported_body(body as RigidBody3D):
				var dist_sq := player.global_position.distance_squared_to(body.global_position)
				if dist_sq < closest_dist_sq:
					closest_dist_sq = dist_sq
					closest = body as RigidBody3D
		if closest:
			return {"body": closest, "normal": _compute_nearest_face_normal(closest)}

	return {}


## Computes the outward horizontal normal of the cube face closest to the player.
func _compute_nearest_face_normal(body: RigidBody3D) -> Vector3:
	var to_player := player.global_position - body.global_position
	to_player.y = 0.0
	var local_dir := body.global_basis.inverse() * to_player

	var face_local := Vector3.ZERO
	if absf(local_dir.x) >= absf(local_dir.z):
		face_local = Vector3(signf(local_dir.x) if local_dir.x != 0.0 else 1.0, 0.0, 0.0)
	else:
		face_local = Vector3(0.0, 0.0, signf(local_dir.z) if local_dir.z != 0.0 else 1.0)

	var face_world := body.global_basis * face_local
	face_world.y = 0.0
	if face_world.length_squared() < 0.0001:
		return -_get_face_direction()
	return face_world.normalized()


## Returns the half-extent of the block's BoxShape3D along the given local axis direction (fallback 0.5).
func _get_face_half_extent(body: RigidBody3D, face_world_normal: Vector3) -> float:
	var local_n := (body.global_basis.inverse() * face_world_normal).abs()
	for child in body.get_children():
		if child is CollisionShape3D:
			var cs := child as CollisionShape3D
			if cs.shape is BoxShape3D:
				var half := (cs.shape as BoxShape3D).size * 0.5
				if local_n.x >= local_n.z:
					return half.x
				return half.z
	return 0.5


## Starts holding the given RigidBody3D and snaps the player to face the center of the nearest cube face.
func grab_object(body: RigidBody3D, face_normal: Vector3 = Vector3.ZERO) -> void:
	if body == null:
		return
	if _picked != null:
		if _picked == body:
			return
		release_object()
	_lock_other_push_blocks(body, true)

	_picked = body
	_mode = GrabMode.PUSH if (body.is_in_group(pushable_group) or body.is_in_group(&"canPushGlass")) else GrabMode.GRAB

	# Always resolve the outward normal of the cube face closest to the player.
	var normal := face_normal
	normal.y = 0.0
	if normal.length_squared() < 0.0001:
		normal = _compute_nearest_face_normal(body)
	else:
		normal = normal.normalized()

	# Face straight into the center of the grabbed cube face.
	var look_dir := -normal
	player.snap_visuals_to(look_dir)

	# Compute hold distance from the cube face center.
	var half_extent := _get_face_half_extent(_picked, normal)
	var snap_distance := maxf(half_extent + player_snap_gap, min_hold_distance)

	if _mode == GrabMode.PUSH:
		# Attach the player directly in front of the nearest face center of the cube.
		var target_player_pos := _picked.global_position + normal * snap_distance
		target_player_pos.y = player.global_position.y
		player.global_position = target_player_pos
		_hold_distance = snap_distance
		_push_yaw = atan2(look_dir.x, look_dir.z)
	else:
		var to_block := _picked.global_position - player.global_position
		to_block.y = 0.0
		_hold_distance = maxf(to_block.length(), min_hold_distance)

	_hold_height = _picked.global_position.y - player.global_position.y
	_relative_yaw = angle_difference(_get_face_yaw(), _picked.global_rotation.y)

	# Freeze the body in kinematic mode so gravity and external forces stop affecting it.
	_picked.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	_picked.linear_velocity = Vector3.ZERO
	_picked.angular_velocity = Vector3.ZERO
	_picked.freeze = true
	_picked.sleeping = true

	# Mirror the picked object's CollisionShape3D onto alt_collision if assigned.
	if alt_collision:
		for child in _picked.get_children():
			if child is CollisionShape3D:
				alt_collision.shape = (child as CollisionShape3D).shape
				alt_collision.visible = true
				alt_collision.disabled = false
				break

	_apply_highlight(_picked, true)
	grabbed.emit(_picked)


## Stops holding the current object and restores its normal physics state.
func release_object() -> void:
	_lock_other_push_blocks(null, false)
	if _picked == null:
		return

	var released_body := _picked
	_apply_highlight(released_body, false)

	released_body.freeze = false
	released_body.linear_velocity = Vector3.ZERO
	released_body.angular_velocity = Vector3.ZERO
	released_body.sleeping = false

	if alt_collision:
		alt_collision.visible = false
		alt_collision.disabled = true

	_picked = null
	_mode = GrabMode.NONE
	released.emit(released_body)
#endregion


#region Hold & Push Logic
## Places the held block in front of the player's face every physics frame (canGrab base logic).
func _follow_face() -> void:
	_picked.global_basis = Basis(Vector3.UP, _get_face_yaw() + _relative_yaw)

	var target_position := _get_target_position()
	_move_picked_with_collisions(target_position)

	if alt_collision:
		alt_collision.global_transform = _picked.global_transform

	_constrain_player(target_position)

	if _picked.global_position.distance_to(_get_target_position()) > break_distance:
		release_object()


## Built on top of the draggable block (_follow_face) base logic:
## - Forward/backward moves BOTH player and block rigidly together (keeps fixed _hold_distance),
##   so pulling backward drags the block along with the player.
## - Left/right orbits the player around the block and rotates the block on itself in the same sense.
func _get_push_input_vector() -> Vector2:
	var forward := 0.0
	if InputMap.has_action(push_forward_action) and Input.is_action_pressed(push_forward_action):
		forward += 1.0
	if InputMap.has_action(push_backward_action) and Input.is_action_pressed(push_backward_action):
		forward -= 1.0

	var turn := 0.0
	if InputMap.has_action(push_right_action) and Input.is_action_pressed(push_right_action):
		turn += 1.0
	if InputMap.has_action(push_left_action) and Input.is_action_pressed(push_left_action):
		turn -= 1.0

	var vec := Vector2(turn, forward)
	if vec.length_squared() > 1.0:
		vec = vec.normalized()
	return vec


func _process_push_mode(delta: float) -> void:
	var push_input := _get_push_input_vector()
	var forward_input := push_input.y # push_forward = +1, push_backward = -1
	var turn_input := push_input.x     # push_right = +1, push_left = -1

	# 1. Left/right: orbit around the block and rotate the block in the same direction.
	#    D (+1) -> turn right, A (-1) -> turn left when facing the block.
	if absf(turn_input) > 0.01:
		var yaw_delta := turn_input * orbit_speed * delta
		_push_yaw += yaw_delta

		# Keep the player attached to the face center at fixed _hold_distance on the orbit circle.
		var face_dir := Vector3(sin(_push_yaw), 0.0, cos(_push_yaw))
		var desired_player_pos := _picked.global_position - face_dir * _hold_distance
		desired_player_pos.y = player.global_position.y
		var orbit_motion := desired_player_pos - player.global_position
		player.velocity.x = orbit_motion.x / maxf(delta, 0.0001)
		player.velocity.z = orbit_motion.z / maxf(delta, 0.0001)
		player.move_and_slide()
		player.snap_visuals_to(face_dir)

	# 2. Forward/backward: move player strictly along the face normal (no lateral strafing).
	var forward_dir := Vector3(sin(_push_yaw), 0.0, cos(_push_yaw))
	if absf(forward_input) > 0.01:
		var active_push_speed := push_move_speed if push_move_speed > 0.0 else player.walk_speed
		player.velocity.x = forward_dir.x * (forward_input * active_push_speed)
		player.velocity.z = forward_dir.z * (forward_input * active_push_speed)
		player.move_and_slide()
	else:
		player.velocity.x = 0.0
		player.velocity.z = 0.0

	# 3. Same draggable block core: keep the block rigidly locked in front of the player's face
	#    (so pushing moves it forward AND pulling backward drags it back with the player).
	player.snap_visuals_to(forward_dir)
	_picked.global_basis = Basis(Vector3.UP, _push_yaw + _relative_yaw)

	var target_position := player.global_position + forward_dir * _hold_distance + Vector3.UP * _hold_height
	if grab_pos:
		grab_pos.global_position = target_position

	_move_picked_with_collisions(target_position)

	if alt_collision:
		alt_collision.global_transform = _picked.global_transform

	_constrain_player(target_position)

	if _picked.global_position.distance_to(target_position) > break_distance:
		release_object()


## Sweeps the picked RigidBody3D toward target_position using move_and_collide with wall sliding.
func _move_picked_with_collisions(target_position: Vector3) -> void:
	var motion := target_position - _picked.global_position
	var push_dir := Vector3(motion.x, 0.0, motion.z)
	if push_dir.length_squared() > 0.0:
		push_dir = push_dir.normalized()
	var head_on_threshold := cos(deg_to_rad(head_on_stop_angle_deg))

	for i in MAX_SLIDES:
		var collision := _picked.move_and_collide(motion)
		if collision == null:
			break

		var normal := collision.get_normal()
		var remainder := collision.get_remainder()

		if absf(normal.y) < WALL_NORMAL_MAX_Y:
			var wall_normal := Vector3(normal.x, 0.0, normal.z).normalized()
			var head_on := absf(push_dir.dot(wall_normal))
			if head_on >= head_on_threshold:
				motion = Vector3.ZERO
			else:
				motion = remainder.slide(normal) * wall_slide_factor
		else:
			motion = remainder.slide(normal)

		if motion.length_squared() < 0.000001:
			break


## Holds the player back horizontally when the held block is blocked by a wall.
func _constrain_player(target_position: Vector3) -> void:
	var shortfall := target_position - _picked.global_position
	shortfall.y = 0.0

	if shortfall.length_squared() > 0.000001:
		player.move_and_collide(-shortfall)


## Computes the target world position in front of the player's face.
func _get_target_position() -> Vector3:
	if grab_pos:
		grab_pos.global_position = player.global_position 				+ _get_face_direction() * _hold_distance 				+ Vector3.UP * _hold_height
		return grab_pos.global_position
	return player.global_position 			+ _get_face_direction() * _hold_distance 			+ Vector3.UP * _hold_height
#endregion


#region Helpers
func _is_supported_body(body: RigidBody3D) -> bool:
	return body.is_in_group(grabbable_group) or body.is_in_group(pushable_group) or body.is_in_group(&"canGrabGlass") or body.is_in_group(&"canPushGlass")


func _sync_raycast_and_grab_pos() -> void:
	global_basis = Basis(Vector3.UP, _get_face_yaw())


func _can_player_hold() -> bool:
	if player == null:
		return false
	if player.comp_shadow and player.comp_shadow.is_shadow:
		return false
	return true


func _get_face_yaw() -> float:
	if player.visuals:
		return player.visuals.global_rotation.y - player.visuals_rotation_offset
	return player.global_rotation.y


func _get_face_direction() -> Vector3:
	var yaw := _get_face_yaw()
	return Vector3(sin(yaw), 0.0, cos(yaw))


func _apply_highlight(body: RigidBody3D, enabled: bool) -> void:
	if enabled:
		_apply_highlight(body, false)
		for child in body.get_children():
			if child is MeshInstance3D:
				var mesh := child as MeshInstance3D
				var mat := mesh.get_active_material(0)
				if mat is StandardMaterial3D:
					_picked_mesh = mesh
					_original_material_override = mesh.material_override
					_picked_material = (mat as StandardMaterial3D).duplicate()
					_original_emission_energy = _picked_material.emission_energy_multiplier
					_picked_material.emission = _picked_material.albedo_color
					_picked_material.emission_enabled = true
					_picked_material.emission_energy_multiplier = grabbed_emission_energy
					mesh.material_override = _picked_material
				break
	else:
		if _picked_mesh and is_instance_valid(_picked_mesh):
			_picked_mesh.material_override = _original_material_override
		_picked_mesh = null
		_original_material_override = null
		_picked_material = null
#endregion

var _locked_push_bodies: Dictionary = {}

func _lock_other_push_blocks(active_body: RigidBody3D, lock: bool) -> void:
	if not lock:
		for body_id in _locked_push_bodies.keys():
			var b := instance_from_id(body_id) as RigidBody3D
			if is_instance_valid(b):
				var prev: Dictionary = _locked_push_bodies[body_id]
				b.freeze_mode = prev.get("freeze_mode", RigidBody3D.FREEZE_MODE_STATIC)
				b.freeze = prev.get("freeze", false)
		_locked_push_bodies.clear()
		return
	var tree := get_tree()
	if tree == null:
		return
	var push_bodies: Array[Node] = []
	push_bodies.append_array(tree.get_nodes_in_group(pushable_group))
	push_bodies.append_array(tree.get_nodes_in_group(&"canPushGlass"))
	for n in push_bodies:
		if n is RigidBody3D:
			var rb := n as RigidBody3D
			if rb == active_body or _locked_push_bodies.has(rb.get_instance_id()):
				continue
			_locked_push_bodies[rb.get_instance_id()] = {
				"freeze_mode": rb.freeze_mode,
				"freeze": rb.freeze
			}
			rb.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			rb.freeze = true
