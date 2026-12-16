class_name LevelSpecifier
extends Node

@export var level_container : Node3D
@export var shadows_container : Node3D

func _ready() -> void:
	LevelHandler.bind(self)
