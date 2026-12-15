class_name CompCameraHandler
extends Node3D

@export
var horizontal_sensitivity := 1.0
@export
var vertical_sensitivity := 1.0

@export_range(0.0001,0.01,0.0001)
var mouse_sensitivity := 0.001
@export_group("View Limits")
@export_range(0, 90, 0.001, "radians_as_degrees")
var max_pitch : float = PI * 1/4
@export_range(-90,0, 0.001, "radians_as_degrees")
var min_pitch : float = - PI * 1/4
@export_subgroup("Shadow Mode")
@export_range(0, 90, 0.001, "radians_as_degrees")
var max_angle_from_wall_normal := PI * 1/4

@export_group("Camera Aligment")
@export 
var camera_allignment_target_node : Node3D

@export_range(0, 10*PI, 0.001, "suffix:rad/s")
var aligment_rotation_speed := PI/2
var aligning_camera := false
@onready
var player: CharacterBody3D = $".."

@export_group("Camera Padding")
@export
var max_camera_distance := 1.0:
	set(value):
		max_camera_distance = value
		camera_container.max_distance = max_camera_distance

@export_group("Nodes")
@export
var shadow_comp : CompShadow
@onready
var pitch_pivot: Node3D = $PitchPivot
@export 
var camera_container_scene : PackedScene


@onready
var camera_container : CameraContainer = (func()->CameraContainer:
	var cam_con : CameraContainer = camera_container_scene.instantiate()
	cam_con.target = pitch_pivot
	player.add_sibling.call_deferred(cam_con)
	cam_con.max_distance = max_camera_distance
	return cam_con
	).call()


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func handle_camera_allignement(delta:float) -> void:
	if Input.is_action_just_pressed(&"camera_align"):
		aligning_camera = true
	elif aligning_camera == false:
		return
	var target_angle : float
	
	if not shadow_comp.is_shadow:
		target_angle = camera_allignment_target_node.global_rotation.y
	else:
		target_angle = shadow_comp.get_wall_normal_y_rotation()
	
	if is_equal_approx(global_rotation.y,target_angle):
		aligning_camera = false
		return
	
	global_rotation.y = rotate_toward(
		global_rotation.y,
		target_angle,
		delta * aligment_rotation_speed
	)
	
func handle_camera_wall_limits(delta) -> void:
	if not shadow_comp.is_shadow:
		return
	var target_angle := shadow_comp.get_wall_normal_y_rotation()
	if abs(target_angle - global_rotation.y) > max_angle_from_wall_normal:
		global_rotation.y = rotate_toward(
			global_rotation.y,
			target_angle,
			delta * aligment_rotation_speed
		)
	
func _physics_process(delta: float) -> void:
	handle_camera_allignement(delta)
	handle_camera_wall_limits(delta)
	
	if Input.is_action_just_pressed(&"ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	var buttons_input_vector := Input.get_vector(
		&"camera_left",&"camera_right",
		&"camera_up",&"camera_down")
	
	if buttons_input_vector.length() > 0.05:
		aligning_camera = false
		rotate_view(buttons_input_vector * 10)
	

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion && Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_view(event.relative * mouse_sensitivity)


func rotate_view(rotation_vector:Vector2) -> void:
	var prev_y_angle := global_rotation.y
	rotate_y(-rotation_vector.x * horizontal_sensitivity)
	if shadow_comp.is_shadow:
		var target_angle := shadow_comp.get_wall_normal_y_rotation()
		if abs(target_angle - global_rotation.y) > max_angle_from_wall_normal:
			global_rotation.y = prev_y_angle
		
	pitch_pivot.rotation.x -= rotation_vector.y * vertical_sensitivity
	pitch_pivot.rotation.x = clampf(
		pitch_pivot.rotation.x, 
		min_pitch, 
		max_pitch)
	

func get_planar_basis() -> Basis:
	return global_basis
