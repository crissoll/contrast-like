class_name InteractableButtonTimer
extends Node3D

signal timeout

@export var wait_time := 1.0
var time_left := wait_time

@export var labels: Array[Label3D]

func show_all_labels() -> void:
	set_process(true)
	for label in labels:
		label.show()

func hide_all_labels() -> void:
	set_process(false)
	for label in labels:
		label.hide()

func _process(delta: float) -> void:
	time_left -= delta
	if time_left < 0:
		time_left = wait_time
		hide_all_labels()
		timeout.emit()
		return
	for label in labels:
		label.text = str(snappedf(time_left,0.01))

func _ready() -> void:
	hide_all_labels()
