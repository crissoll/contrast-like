class_name DraggableBlock
extends RigidBody3D

## Emitted when the player starts holding the block.
signal grabbed
## Emitted when the player lets go of the block.
signal released

#region Settings
@export_group("Drag")
## Input action that must be held to hold the block (right mouse button by default).
@export var drag_action: StringName = &"drag_object"
## If a wall keeps the block farther than this from its place in front of the
## player's face, the block is dropped automatically.
@export var break_distance := 1.5
## Minimum distance between the player's center and the held block's center.
@export var min_hold_distance := 1.4

@export_group("Wall contact")
## Speed multiplier used when the held block slides along a wall or another
## block (0.15 = it slides at 15% of the normal speed: very slowly).
@export_range(0.0, 1.0) var wall_slide_factor := 0.15
## If the movement direction is within this angle from the wall's
## perpendicular (head-on push), the block and the player stop completely.
@export_range(0.0, 89.0) var head_on_stop_angle_deg := 15.0

## Maximum number of "hit a surface, slide along it" steps per physics frame.
const MAX_SLIDES := 4
## A contact whose normal has a Y component below this is a wall / side of
## another block; above it, it is floor (or ceiling) and is slid normally.
const WALL_NORMAL_MAX_Y := 0.7

@export_group("Visuals")
## Base colour of the block (purple).
@export var base_color := Color(0.55, 0.15, 0.85)
## Emission strength used to highlight the block while it is being held.
@export var grabbed_emission_energy := 0.6
#endregion

static var player_is_grabbing_something : bool = false

#region References
## Area that detects whether the player is close enough to grab the block.
@onready var grab_area: Area3D = $GrabArea
## Visible mesh of the block, used to change its look while grabbed.
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
#endregion


#region Runtime state
## The player currently holding the block (null when nobody is holding it).
var _player: Player = null
## Horizontal distance between the player and the block 
var _hold_distance := 0.0
## Height of the block relative to the player at the moment of the grab
var _hold_height := 0.0
## Block yaw relative to the player's face at the moment of the grab
var _relative_yaw := 0.0
## Material instance used to show the highlight
var _material: StandardMaterial3D
#endregion


#region Lifecycle
func _ready() -> void:
	# Create a unique material for this block so that highlighting one block
	_material = StandardMaterial3D.new()
	_material.albedo_color = base_color
	_material.emission = base_color
	_material.emission_enabled = true
	_material.emission_energy_multiplier = 0.0
	mesh_instance.material_override = _material

	# When frozen, the body behaves as a kinematic body: it is moved only by
	# this script and ignores gravity and forces.
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

	# Run after the player's physics (higher priority value = later), so the
	# block is placed using the player's position/facing of THIS frame and doesn't lag one frame behind.
	process_physics_priority = 100


func _physics_process(_delta: float) -> void:
	if is_held():
		# The player released the right mouse button: drop the block immediately.
		if not Input.is_action_pressed(drag_action) or not _can_player_hold(_player):
			release()
			return
		_follow_face()
	else:
		# Start holding when the button is held and a player is in range.
		if Input.is_action_just_pressed(drag_action) and not player_is_grabbing_something:
			var player := _find_player_in_range()
			if player:
				grab(player)
#endregion


#region Grab / Release
## True while a player is holding the block.
func is_held() -> bool:
	return _player != null


## Starts holding: turns the player toward the block, remembers the offsets and
## removes the block's physics.
func grab(player: Player) -> void:
	player_is_grabbing_something = true
	_player = player

	# Horizontal vector from the player to the block.
	var to_block := global_position - player.global_position
	to_block.y = 0.0
	if to_block.length_squared() < 0.0001:
		# Player is exactly above/below the block: use the current face direction.
		to_block = _get_face_direction(player)

	# Turn the player's face toward the block right away, so the block does
	# not jump when it gets attached to the face.
	player.snap_visuals_to(to_block)

	# Remember distance, height and orientation relative to the face.
	# (never closer than min_hold_distance, so the block does not touch the player)
	_hold_distance = maxf(to_block.length(), min_hold_distance)
	_hold_height = global_position.y - player.global_position.y
	_relative_yaw = angle_difference(_get_face_yaw(player), global_rotation.y)

	# Remove the physics: no gravity, no forces, velocity cleared.
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true

	# NOTE: player and block keep colliding with each other on purpose, as a
	# safety net. Normally they never touch: the block stays at a fixed
	# distance in front of the face, and when a wall stops the block the
	# player is held back by _constrain_player() instead of bumping into it.

	_set_highlight(true)
	grabbed.emit()


## Stops holding: the block gets its physics back (gravity included).
func release() -> void:
	if not is_held():
		return
	player_is_grabbing_something = false
	_player = null

	# Give the physics back and start from a still state, so the block simply
	# drops where it is instead of being thrown.
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false

	_set_highlight(false)
	released.emit()
#endregion


#region Hold logic
## Places the block in front of the player's face every physics frame.
func _follow_face() -> void:
	# Orientation: turns together with the face (upright, no tilt).
	global_basis = Basis(Vector3.UP, _get_face_yaw(_player) + _relative_yaw)

	# Where the block should be this frame.
	var target_position := _get_target_position()

	# Move toward the target WITHOUT going through walls: move_and_collide
	# sweeps the block's shape along the motion and stops at the first contact.
	var motion := target_position - global_position

	# Horizontal direction the block is trying to go (= where the player is
	# pushing it). Used to decide between "slide slowly" and "stop".
	var push_dir := Vector3(motion.x, 0.0, motion.z)
	if push_dir.length_squared() > 0.0:
		push_dir = push_dir.normalized()
	# cos of the head-on angle: a dot product above this means "head-on".
	var head_on_threshold := cos(deg_to_rad(head_on_stop_angle_deg))

	for i in MAX_SLIDES:
		var collision := move_and_collide(motion)
		if collision == null:
			break # reached the target, nothing in the way

		var normal := collision.get_normal()
		var remainder := collision.get_remainder()

		if absf(normal.y) < WALL_NORMAL_MAX_Y:
			# Hit a WALL or the side of ANOTHER BLOCK.
			var wall_normal := Vector3(normal.x, 0.0, normal.z).normalized()
			# 1 = pushing straight into the wall, 0 = moving parallel to it.
			var head_on := absf(push_dir.dot(wall_normal))
			if head_on >= head_on_threshold:
				# Pushing (almost) perpendicular to the wall: stop completely.
				motion = Vector3.ZERO
			else:
				# Pushing at an angle: slide along the wall, but very slowly.
				motion = remainder.slide(normal) * wall_slide_factor
		else:
			# Hit the FLOOR (or a ceiling): slide normally, so the block can
			# be carried over the ground without getting stuck on it.
			motion = remainder.slide(normal)

		if motion.length_squared() < 0.000001:
			break # nothing left to move

	# The player and the block move as one unit: if the block could not
	# reach its place, the player is held back by the same amount.
	_constrain_player(target_position)

	# The block is stuck too far from the player's face even after holding
	# the player back (e.g. the player could not be moved): drop it.
	if global_position.distance_to(_get_target_position()) > break_distance:
		release()


## Holds the player back when the block was stopped or slowed down by a wall,
## so the player never walks into the block and never gets launched by it.
func _constrain_player(target_position: Vector3) -> void:
	# How much the block fell short of its target (horizontal only:
	# the height is free, so the player can still jump).
	var shortfall := target_position - global_position
	shortfall.y = 0.0

	if shortfall.length_squared() > 0.000001:
		# Move the player back by the same amount. move_and_collide is used
		# so the player cannot be pushed through a wall behind them.
		# The player's own velocity is NOT touched: it stays the normal
		# walking speed, so when the wall ends the unit simply goes on walking
		# (no launch), and while the wall is there this correction cancels
		# everything the block could not do (full stop / slow slide).
		_player.move_and_collide(-shortfall)


## Position in front of the player's face, at the distance and height the
## block had when it was grabbed.
func _get_target_position() -> Vector3:
	return _player.global_position \
			+ _get_face_direction(_player) * _hold_distance \
			+ Vector3.UP * _hold_height
#endregion


#region Helpers
## Returns the first player inside the grab area that is allowed to hold.
func _find_player_in_range() -> Player:
	for body in grab_area.get_overlapping_bodies():
		if body is Player and _can_player_hold(body):
			return body
	return null


## A player in shadow form cannot hold physical objects.
func _can_player_hold(player: Player) -> bool:
	if player == null:
		return false
	if player.comp_shadow and player.comp_shadow.is_shadow:
		return false
	return true


## Yaw (rotation around Y) of the player's face. The player turns its
## "Visuals" node toward the movement direction, so that is the face.
## visuals_rotation_offset is removed to get the real looking direction.
func _get_face_yaw(player: Player) -> float:
	if player.visuals:
		return player.visuals.global_rotation.y - player.visuals_rotation_offset
	return player.global_rotation.y


## Horizontal unit vector the player's face is pointing to.
## (Same convention as Player.snap_visuals_to: yaw = atan2(x, z).)
func _get_face_direction(player: Player) -> Vector3:
	var yaw := _get_face_yaw(player)
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Turns the glow on/off to show that the block is being held.
func _set_highlight(enabled: bool) -> void:
	if _material:
		_material.emission_energy_multiplier = grabbed_emission_energy if enabled else 0.0
#endregion
