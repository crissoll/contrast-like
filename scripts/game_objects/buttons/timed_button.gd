class_name TimedInteractableButton
extends InteractableButton

@onready var time_labels: Node3D = $TimeLabels

@export var duration := 1.0
@onready
var timer : Timer = (func():
	var result := Timer.new()
	result.wait_time = duration
	result.one_shot = true
	add_child(result)
	return result
	).call()


func _ready() -> void:
	activated.connect(timer.start)
	deactivated.connect(timer.stop)
	timer.timeout.connect(func():deactivate())
	super()
	
func _physics_process(delta: float) -> void:
	super(delta)
