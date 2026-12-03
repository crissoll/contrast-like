class_name InteractableButtonDisplay
extends Node3D

@export var labels: Array[Label3D]

func set_on() -> void:
	for button_label in labels:
		button_label.text = "ON"
		button_label.modulate = Color.GREEN

func set_off() -> void:
	for button_label in labels:
		button_label.text = "OFF"
		button_label.modulate = Color.RED
