class_name MovingPathFollow3D
extends PathFollow3D

@export_range(0.0,100.0,0.01,"suffix:m") var speed := 2.0

@export var moving := true

@export var direction := +1

func set_move(value:bool) -> void:
	moving = value

func stop() -> void:
	moving = false

func start() -> void:
	moving = true

func _process(delta: float) -> void:
	if(moving):
		progress += speed * delta * sign(direction)
