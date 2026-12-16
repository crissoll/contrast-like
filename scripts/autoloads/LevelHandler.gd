extends Node

signal setted_up

var level_container : Node3D
var shadows_container : Node3D

func reset() -> void:
	level_container = null
	shadows_container = null

func bind(spec:LevelSpecifier) -> void:
	level_container = spec.level_container
	shadows_container = spec.shadows_container
	setted_up.emit()
