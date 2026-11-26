extends Node

@export var player : Player
@export var mass := 3.0

func _physics_process(delta: float) -> void:
		for collision_index in player.get_slide_collision_count():
			var collision := player.get_slide_collision(collision_index)
			var collider := collision.get_collider()
			if collider is RigidBody3D:
				var push_dir := -collision.get_normal()
				var contact_offset : Vector3= collision.get_position() - collider.global_position
				collider.apply_force(push_dir * mass * 1000*delta, contact_offset)
