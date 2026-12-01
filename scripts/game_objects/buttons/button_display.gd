class_name InteractableButtonDisplay
extends Node3D

@export var button: InteractableButton
@onready
var labels: Array[Label3D] = (func():
	var result : Array[Label3D]
	result.assign($Labels.get_children())
	return result
	).call()

func _ready() -> void:
	button.activated.connect(set_on)
	button.deactivated.connect(set_off)

func set_on() -> void:
	for button_label in labels:
		button_label.text = "ON"
		button_label.modulate = Color.GREEN
func set_off() -> void:
	for button_label in labels:
		button_label.text = "OFF"
		button_label.modulate = Color.RED
