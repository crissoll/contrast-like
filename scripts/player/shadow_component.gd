class_name CompShadow
extends Node

@export_range(0,10,0.1,"how strong the player shadow is") var player_shadow_strength : float

@export_group("Transition")
@export var transition_time := 0.6
@export var trans_type: Tween.TransitionType = Tween.TRANS_SINE
@export var ease_type: Tween.EaseType = Tween.EASE_IN_OUT

@export_group("Wall")
@export_flags_3d_physics var wall_mask: int = Utils.CollisionLayers.WALLS
@export var wall_offset := 0.5
@export var wall_check_distance := 2.0
@export var corner_margin := 0.1

@export_group("Nodes")
@export var wall_raycast : RayCast3D
@export var light_detection : Area3D
@export var sensor: LightSensor3D 
@export var collision : CollisionShape3D


var shadow_light : SpotLight3D
var shadow_light_neg : SpotLight3D

var is_shadow := false
var last_player_pos: Vector3
var _tween: Tween

var _wall_normal := Vector3.ZERO
var _last_valid_pos: Vector3
var _shadow_height := 0.0

const PLAYER_MESH_LAYER := 2
const PLAYER_BIT := 1 << (PLAYER_MESH_LAYER - 1)

@onready var player : Player = get_parent()

func _ready() -> void:
	
	last_player_pos = player.global_position
	process_physics_priority = player.process_physics_priority + 1
	
	var orth_light : SpotLight3D = SpotLight3D.new()
	var neg := orth_light.duplicate() as SpotLight3D
	
	player.add_child.call_deferred(orth_light)
	shadow_light = orth_light
	shadow_light_neg = neg
	set_negative_light()
	
	set_shadow_strength(player_shadow_strength)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("shadow_form") and wall_raycast.is_colliding():
		if _tween and _tween.is_running():
			return

		if is_shadow:
			_exit_shadow_form()
		else:
			_enter_shadow_form()


func _physics_process(_delta: float) -> void:
	if is_shadow and not (_tween and _tween.is_running()):
		_stick_to_wall()
		
	if not light_detection.has_overlapping_areas():
		if is_shadow:
			_exit_shadow_form()


#region Transition
func _enter_shadow_form() -> void:
	var wall := _find_wall(
		wall_raycast.global_position,
		wall_raycast.to_global(wall_raycast.target_position)
	)
	if wall.is_empty():
		print("no wall found")
		return

	is_shadow = true
	player.set_collision_mask_value(6,true)
	last_player_pos = player.global_position
	_wall_normal = wall.normal
	var target: Vector3 = wall.position + _wall_normal * wall_offset
	_shadow_height = target.y
	_last_valid_pos = target

	_set_shadows_only(true)
	_set_player_control(false)
	_set_orthogonal_light(true)


	_tween = _new_tween()
	_tween.tween_property(player, "global_position", target, transition_time)
	_tween.tween_callback(_set_player_control.bind(true))


func _exit_shadow_form() -> void:
	is_shadow = false
	player.set_collision_mask_value(6,false)
	_set_player_control(false)
	_set_orthogonal_light(false)

	_tween = _new_tween()
	_tween.tween_property(player, "global_position", player.global_position+_wall_normal*0.5, transition_time)
	_tween.tween_callback(_set_shadows_only.bind(false))
	_tween.tween_callback(_set_player_control.bind(true))


func _new_tween() -> Tween:
	return create_tween() \
		.set_trans(trans_type) \
		.set_ease(ease_type) \
		.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
#endregion


#region Wall

## sticks player to wall using the normal
func _stick_to_wall() -> void:
	_check_inner_corner()
	var wall := _find_wall(player.global_position, -_wall_normal)

	if wall.is_empty():
		player.global_position = _last_valid_pos
		player.velocity = Vector3.ZERO
		return

	_wall_normal = wall.normal

	var pos: Vector3 = wall.position + _wall_normal * wall_offset
	player.global_position = pos
	player.velocity -= _wall_normal * player.velocity.dot(_wall_normal)
	_last_valid_pos = pos
	
func _check_inner_corner() -> void:
	var input_x := Input.get_axis("move_left", "move_right")
	if is_zero_approx(input_x):
		return

	var wall_right := Vector3.UP.cross(_wall_normal)
	var dir := wall_right * signf(input_x)
	
	_update_wall_normal(dir)
		
## finds the wall where the player will be sticked to
func _find_wall(from: Vector3, dir: Vector3, length := wall_check_distance) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		from, from + dir.normalized() * length, wall_mask)
	return player.get_world_3d().direct_space_state.intersect_ray(query)
	
func _get_normal() -> Vector3:
	_check_inner_corner()
	return _wall_normal

func _update_wall_normal(dir : Vector3) -> void:
	var hit := _find_wall(player.global_position, dir, wall_offset + corner_margin)
	if not hit.is_empty():
		_wall_normal = hit.normal
	_set_orthogonal_light(true)
	
#endregion

## player mesh is not visibile, but his shadows are casted
func _set_shadows_only(shadows_only: bool) -> void:
	for i in player.visuals.get_children():
		if i is GeometryInstance3D:
			i.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadows_only else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			i.layers = PLAYER_BIT

##Separate light instanciated behind the player: it allows to still have the animation of the player visible (decal doesn't) 
func _set_orthogonal_light(active : bool):
	shadow_light.visible = active

	shadow_light.spot_range = _wall_normal.length() * 100
	shadow_light.shadow_enabled = true
	shadow_light.light_cull_mask = 0xFFFFF
	shadow_light.shadow_caster_mask = PLAYER_BIT #the light casts only the shadows belonging to the player meshes
	shadow_light.global_position = player.global_position + _wall_normal * 5 #distance of the light from the player
	shadow_light.look_at(player.global_position, Vector3.UP)

	_sync_negative_light()

## Negative copy of the orthogonal light, without shadows.
## It cancels the light produced by the orthogonal light everywhere,
## except inside the player's shadow, where only the negative light
## reaches: the result is a visible shadow with no visible light.
## NOTE: must keep the same parameters as shadow_light
## (range, angle, attenuation, energy...), see _sync_negative_light().
func set_negative_light():
	shadow_light_neg.light_negative = true
	shadow_light_neg.shadow_enabled = false
	shadow_light_neg.transform = Transform3D.IDENTITY
	shadow_light.add_child(shadow_light_neg)

func _sync_negative_light() -> void:
	var n := shadow_light_neg
	n.spot_range = shadow_light.spot_range
	n.spot_angle = shadow_light.spot_angle
	n.spot_attenuation = shadow_light.spot_attenuation
	n.spot_angle_attenuation = shadow_light.spot_angle_attenuation
	n.light_energy = shadow_light.light_energy
	n.light_specular = shadow_light.light_specular
	n.light_color = shadow_light.light_color
	n.light_cull_mask = shadow_light.light_cull_mask
	n.transform = Transform3D.IDENTITY
	


func set_shadow_strength(e: float) -> void:
	shadow_light.light_energy = e
	shadow_light_neg.light_energy = e
	_sync_negative_light()

## blocks player during transition
func _set_player_control(enabled: bool) -> void:
	player.velocity = Vector3.ZERO
	player.set_physics_process(enabled)

func get_wall_normal_y_rotation() -> float:
	var normal_xz := _wall_normal * Vector3(1,0,1)
	return Vector3.FORWARD.signed_angle_to(-normal_xz, Vector3.UP)


#func _on_light_sensor_3d_light_level_updated(luminance: float) -> void:
	#print(luminance)
	#shadow_light.light_energy = luminance * 10
	#shadow_light_neg.light_energy = luminance * 10
	#_sync_negative_light()
