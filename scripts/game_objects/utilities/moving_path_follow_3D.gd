class_name MovingPathFollow3D
extends PathFollow3D

@export_range(0.0,100.0,0.01,"suffix:m/s") var speed := 2.0

@export var moving := true

@export var direction := +1

## the pathfollow will wait for this node
@export var pulled_node : Node3D
@export_range(0,1000,0.1,"suffix:m") var max_distance_from_pulled_node: float = 20

func set_move(value:bool) -> void:
	moving = value

func stop() -> void:
	moving = false

func start() -> void:
	moving = true

func _process(delta: float) -> void:
	if(moving):
		if pulled_node != null:
			var out_of_range := global_position.distance_to(pulled_node.global_position) > max_distance_from_pulled_node
			if out_of_range:
				return
		progress += speed * delta * sign(direction)
		
