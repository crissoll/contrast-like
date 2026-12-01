@tool
class_name MoveBodyTowardTarget
extends Node

@onready var parent :  AnimatableBody3D = get_parent()
@export var target : Node3D
@export var mass := 10.0

@export_tool_button("synch") var s := synch

func synch() -> void:
	var desired_velocity := (target.global_position - parent.global_position)
	var collision := parent.move_and_collide(desired_velocity)
	if collision:
		var collider := collision.get_collider()
		if collider is RigidBody3D:
			var state := PhysicsServer3D.body_get_direct_state(parent.get_rid())
			if(state != null):
				collider.apply_central_impulse(-collision.get_normal() * mass * state.linear_velocity)

func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		
func _physics_process(_delta: float) -> void:
	synch()
